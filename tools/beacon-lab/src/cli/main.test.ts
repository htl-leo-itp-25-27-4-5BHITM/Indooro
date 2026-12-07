import { describe, expect, it } from "vitest";
import { resultsToCsv } from "../report/exports";
import { EXIT, runCli } from "./main";
import { BASE_ARGS, LAYOUT, NOW, RECORDING, memIo, sample, sampleIo } from "./testutil";

const run = async (argv: string[], io = sampleIo()) => ({ code: await runCli(argv, io), io, json: () => JSON.parse(io.out.join("")) as Record<string, any> });

describe("runCli", () => {
  it("exit 0: stdout holds exactly the JSON", async () => {
    const r = await run(BASE_ARGS);
    expect(r.code).toBe(EXIT.ok);
    expect(r.io.out).toHaveLength(1);
    const doc = r.json();
    expect(doc.format).toBe("indooro-positioning-lab-results/1");
    expect(doc.results).toHaveLength(1);
    expect(doc.results[0].metrics.epochsWithTruth).toBeGreaterThan(0);
    expect(doc.cli.engine).toBe("lab-approximation");
    expect(doc.cli.engineNote).toMatch(/Näherungen/);
    expect(Array.isArray(doc.limitations)).toBe(true);
    expect(r.io.out[0].endsWith("}\n")).toBe(true);
    expect(r.io.err.join("")).toMatch(/Warnung:/); // diagnostics on stderr only
  });

  it("an undeclared recording is unknown, not real, whatever its file name says (EP-03)", async () => {
    const doc = (await run(BASE_ARGS)).json();
    expect(doc.cli.resolved).toMatchObject({ origin: "unknown", simulated: false });
    expect(doc.results[0].origin).toBe("unknown");
    expect(doc.runs[0].measuredEvidence).toBe(false);
  });

  it("labels synthetic input", async () => {
    const doc = (await run([...BASE_ARGS, "--origin", "synthetic"])).json();
    expect(doc.cli.resolved).toMatchObject({ origin: "synthetic", originSource: "flag", simulated: true, unit: "LE", scaleConfirmed: false });
    expect(doc.hasSyntheticData).toBe(true);
    expect(doc.limitations.join("\n")).toMatch(/synthetische \(simulierte\) Daten/);
    expect(doc.results[0].origin).toBe("synthetic");
    expect(doc.results[0].metrics.unit).toBe("LE");
    expect(doc.results[0].warnings.some((w: string) => w.startsWith("Maßstab nicht bestätigt"))).toBe(true);
  });

  it("sets simulated for synthetic and simulated only; no non-measured origin reads as real", async () => {
    const expectedSim = { real: false, synthetic: true, simulated: true, external: false, unknown: false } as const;
    for (const origin of Object.keys(expectedSim) as (keyof typeof expectedSim)[]) {
      const doc = (await run([...BASE_ARGS, "--origin", origin])).json();
      expect([origin, doc.cli.resolved.origin, doc.cli.resolved.simulated]).toEqual([origin, origin, expectedSim[origin]]);
      expect(doc.results[0].origin).toBe(origin);
      expect(doc.hasSyntheticData).toBe(origin === "synthetic" || origin === "simulated" || origin === "external");
    }
  });

  it("inputs list base names and hashes only", async () => {
    const io = memIo({ "/home/someone/data/rec.jsonl": sample(RECORDING), "/home/someone/data/l.json": sample(LAYOUT) });
    const r = await run(["evaluate", "--recording", "/home/someone/data/rec.jsonl", "--layout", "/home/someone/data/l.json", "--now", NOW], io);
    expect(r.code).toBe(0);
    expect(r.json().cli.inputs).toEqual([{ role: "evaluation", fileName: "rec.jsonl", sha256: expect.stringMatching(/^[0-9a-f]{64}$/) }]);
    expect(r.io.out.join("")).not.toContain("someone");
  });

  it("two runs with the same --now are byte-identical; without --now only timestamps differ", async () => {
    const a = await run(BASE_ARGS);
    const b = await run(BASE_ARGS);
    expect(a.io.out.join("")).toBe(b.io.out.join(""));
    const c = await run(BASE_ARGS.slice(0, -2));
    expect(c.json().generatedAt).toBe("2030-05-05T05:05:05.000Z");
    expect(c.json().results[0].metrics).toEqual(a.json().results[0].metrics);
  });

  it("--out writes the file and leaves stdout empty", async () => {
    const r = await run([...BASE_ARGS, "--out", "res.json"]);
    expect(r.code).toBe(0);
    expect(r.io.out).toEqual([]);
    const written = r.io.files.get("res.json")!;
    expect(JSON.parse(written).cli.engine).toBe("lab-approximation");
    expect(written).toBe((await run(BASE_ARGS)).io.out.join(""));
  });

  it("--format csv equals resultsToCsv", async () => {
    const json = (await run(BASE_ARGS)).json();
    const csv = await run([...BASE_ARGS, "--format", "csv"]);
    expect(csv.code).toBe(0);
    const header = csv.io.out.join("").split("\n")[0];
    expect(header.startsWith("run,origin,algorithm,unit")).toBe(true);
    expect(csv.io.out.join("").split("\n")[1]).toContain(json.results[0].configHash);
    expect(csv.io.out.join("").endsWith("\n")).toBe(true);
    // identical to the Lab export of the same result
    const direct = resultsToCsv([{ ...json.results[0], estimates: [] }]);
    expect(csv.io.out.join("")).toBe(direct);
  });

  it("--include-estimates adds estimates", async () => {
    expect((await run(BASE_ARGS)).json().results[0].estimates).toBeUndefined();
    const est = (await run([...BASE_ARGS, "--include-estimates"])).json().results[0].estimates;
    expect(est.length).toBeGreaterThan(0);
  });

  it("--help prints usage to stdout and exits 0", async () => {
    const r = await run(["--help"]);
    expect(r.code).toBe(0);
    expect(r.io.out.join("")).toContain("--recording");
  });

  it("exit 1: usage errors write only to stderr", async () => {
    for (const argv of [["evaluate", "--no-such-flag"], ["evaluate"], [...BASE_ARGS, "--confirm-scale", ""], [...BASE_ARGS, "--rssi-at-1m", "-70"]]) {
      const r = await run(argv);
      expect(r.code).toBe(EXIT.usage);
      expect(r.io.out).toEqual([]);
      expect(r.io.err.join("")).toContain("Aufruf:");
    }
    const flag = await run(["evaluate", "--no-such-flag"]);
    expect(flag.io.err.join("")).toContain("no-such-flag");
  });

  it("exit 2: unreadable and invalid inputs, nothing on stdout", async () => {
    const missing = await run(["evaluate", "--recording", "nope.jsonl", "--layout", LAYOUT, "--now", NOW]);
    expect(missing.code).toBe(EXIT.data);
    expect(missing.io.out).toEqual([]);
    expect(missing.io.err.join("")).toContain("nope.jsonl");

    const badLayout = await run(BASE_ARGS, sampleIo({ [LAYOUT]: "{not json" }));
    expect(badLayout.code).toBe(2);
    expect(badLayout.io.err.join("")).toContain("layout-json");

    const invalid = await run(BASE_ARGS, sampleIo({ [LAYOUT]: "{}" }));
    expect(invalid.code).toBe(2);
    expect(invalid.io.err.join("")).toContain("layout-invalid");

    const csvArgs = ["evaluate", "--recording", "rec.csv", "--layout", LAYOUT, "--now", NOW];
    const mixed = await run(csvArgs, sampleIo({ "rec.csv": "t;beaconId;rssi\n1700000000;Indooro1;-70\n2023-11-14T22:13:20Z;Indooro1;-71\n" }));
    expect(mixed.code).toBe(2);
    expect(mixed.io.out).toEqual([]);
    expect(mixed.io.err.join("")).toContain("mixed-time-formats");
  });

  it("exit 2: knn-fingerprint without calibration, no result", async () => {
    const r = await run([...BASE_ARGS, "--algorithm", "knn-fingerprint"]);
    expect(r.code).toBe(2);
    expect(r.io.out).toEqual([]);
    expect(r.io.err.join("")).toContain("--calibration");
  });

  it("exit 2: output file not writable", async () => {
    const io = sampleIo();
    io.writeFile = async () => {
      throw new Error("EACCES");
    };
    expect((await run([...BASE_ARGS, "--out", "x.json"], io)).code).toBe(2);
  });

  it("exit 3: calibration overlapping the evaluation file", async () => {
    const r = await run([...BASE_ARGS, "--algorithm", "knn-fingerprint", "--calibration", RECORDING]);
    expect(r.code).toBe(EXIT.leakage);
    expect(r.io.out).toEqual([]);
    expect(r.io.err.join("")).toContain("Datenleck");
  });

  it("exit 4: failed gate still writes the result and records every gate", async () => {
    const r = await run([...BASE_ARGS, "--max-median", "0.0001", "--max-p90", "0.0001", "--min-epochs", "1"]);
    expect(r.code).toBe(EXIT.gate);
    const doc = r.json();
    expect(doc.cli.gates.passed).toBe(false);
    expect(doc.cli.gates.evaluated.map((g: any) => [g.metric, g.passed])).toEqual([["median", false], ["p90", false], ["epochsWithTruth", true]]);
    expect(doc.cli.gates.evaluated[0]).toMatchObject({ op: "<=", limit: 0.0001, unit: "LE" });
    expect(r.io.err.join("")).toContain("Gate nicht erfüllt");
  });

  it("exit 0: passing gates are recorded", async () => {
    const r = await run([...BASE_ARGS, "--max-median", "100", "--max-failure-rate", "1", "--min-epochs", "1"]);
    expect(r.code).toBe(0);
    const g = r.json().cli.gates;
    expect(g.passed).toBe(true);
    expect(g.evaluated[0]).toMatchObject({ metric: "median", unit: "LE", passed: true });
    expect(typeof g.evaluated[0].value).toBe("number");
  });

  it("exit 4: a recording without reference points fails the gate with value null", async () => {
    const csv = "t;beaconId;rssi\n0;Indooro1;-70\n1;Indooro2;-72\n2;Indooro1;-70\n";
    const csvArgs = ["evaluate", "--recording", "rec.csv", "--layout", LAYOUT, "--now", NOW];
    const r = await run([...csvArgs, "--max-median", "3.5"], sampleIo({ "rec.csv": csv }));
    expect(r.code).toBe(4);
    const doc = r.json();
    expect(doc.cli.gates.evaluated[0]).toMatchObject({ value: null, passed: false });
    expect(doc.results[0].warnings.join("\n")).toContain("Keine Referenzpunkte");
    // without a gate the same input is exit 0
    expect((await run(csvArgs, sampleIo({ "rec.csv": csv }))).code).toBe(0);
  });

  it("--config: override applied and visible; strict errors exit 1", async () => {
    const base = (await run(BASE_ARGS)).json();
    const ok = await run([...BASE_ARGS, "--config", "c.json"], sampleIo({ "c.json": '{"rssiFilter": {"kind": "ema"}}' }));
    expect(ok.code).toBe(0);
    const doc = ok.json();
    expect(doc.results[0].config.rssiFilter.kind).toBe("ema");
    expect(doc.results[0].configHash).not.toBe(base.results[0].configHash);

    const unknown = await run([...BASE_ARGS, "--config", "c.json"], sampleIo({ "c.json": '{"params": {"weightExponnt": 2}}' }));
    expect(unknown.code).toBe(1);
    expect(unknown.io.out).toEqual([]);
    expect(unknown.io.err.join("")).toContain("params.weightExponnt");

    const notJson = await run([...BASE_ARGS, "--config", "c.json"], sampleIo({ "c.json": "nope" }));
    expect(notJson.code).toBe(1);
  });

  it("--algorithm and manual path loss show up in the result", async () => {
    const r = await run([...BASE_ARGS, "--algorithm", "trilateration", "--rssi-at-1m", "-65", "--exponent", "2.2"]);
    expect(r.code).toBe(0);
    const doc = r.json();
    expect(doc.results[0].config.algorithm).toBe("trilateration");
    expect(doc.campaign.pathLoss.source).toBe("manual");
    expect(doc.cli.resolved.pathLossSource).toBe("manual");
  });

  it("--confirm-scale switches the unit to metres", async () => {
    const doc = (await run([...BASE_ARGS, "--confirm-scale", "Laser 12 m"])).json();
    expect(doc.cli.resolved).toMatchObject({ scaleConfirmed: true, unit: "m" });
    expect(doc.results[0].metrics.unit).toBe("m");
  });

  it("--demo-plan with the synthetic lab example", async () => {
    const io = memIo({ "synthetic-example.json": sample("synthetic-example.json") });
    const r = await run(["evaluate", "--demo-plan", "--recording", "synthetic-example.json", "--now", NOW], io);
    expect(r.code).toBe(0);
    expect(r.json().cli.engine).toBe("lab-approximation");
    expect(r.json().results[0].metrics.unit).toBe("LE");
  });
});

describe("runCli: simulated recording with continuous truth (EP-101; all figures are simulated, not benchmark figures)", () => {
  const SIM = "simulated-straight-seed1.jsonl";
  const SIM_LAYOUT = "simulated-straight-seed1.layout.json";
  const SIM_ARGS = ["evaluate", "--recording", SIM, "--layout", SIM_LAYOUT, "--now", "2026-12-06T00:00:00.000Z"];
  const simIo = () => memIo({ [SIM]: sample(SIM), [SIM_LAYOUT]: sample(SIM_LAYOUT) });

  it("default run: error metrics exist, origin simulated, reference continuous-track", async () => {
    const r = await run(SIM_ARGS, simIo());
    expect(r.code).toBe(EXIT.ok);
    const doc = r.json();
    expect(doc.results[0].metrics.epochsWithTruth).toBeGreaterThan(0);
    expect(Number.isFinite(doc.results[0].metrics.median)).toBe(true);
    expect(doc.cli.resolved).toMatchObject({ origin: "simulated", simulated: true, reference: "continuous-track" });
    expect(doc.results[0].origin).toBe("simulated");
    expect(doc.results[0].reference).toMatchObject({ source: "continuous-track", trackPoints: 21, markerPoints: 0, interpolation: "linear", originOfTruth: "simulated" });
    expect(doc.results[0].warnings.some((w: string) => /keine Benchmark-Kennzahlen/.test(w))).toBe(true);
  });

  it("--max-median 100: gate evaluated with the computed median, exit 0", async () => {
    const r = await run([...SIM_ARGS, "--max-median", "100"], simIo());
    expect(r.code).toBe(EXIT.ok);
    const g = r.json().cli.gates.evaluated[0];
    expect(g.metric).toBe("median");
    expect(Number.isFinite(g.value)).toBe(true);
    expect(g.passed).toBe(true);
  });

  it("--origin real: the track is not used, epochsWithTruth 0, warning, origin real", async () => {
    const r = await run([...SIM_ARGS, "--origin", "real"], simIo());
    expect(r.code).toBe(EXIT.ok);
    const doc = r.json();
    expect(doc.results[0].metrics.epochsWithTruth).toBe(0);
    expect(doc.results[0].origin).toBe("real");
    expect(doc.results[0].reference).toBeUndefined();
    expect(doc.cli.resolved.reference).toBeUndefined();
    expect(doc.results[0].warnings.some((w: string) => w.includes("continuous-truth-unused-origin"))).toBe(true);
  });

  it("output without a track has no reference key anywhere (golden stays byte-identical)", async () => {
    const doc = (await run(BASE_ARGS)).json();
    expect("reference" in doc.results[0]).toBe(false);
    expect("reference" in doc.cli.resolved).toBe(false);
  });
});

describe("runCli: aisle figure (EP-87; all figures are simulated or synthetic Lab approximations)", () => {
  const SIM = "simulated-straight-seed1.jsonl";
  const SIM_LAYOUT = "simulated-straight-seed1.layout.json";
  const simIo = () => memIo({ [SIM]: sample(SIM), [SIM_LAYOUT]: sample(SIM_LAYOUT) });
  const ARGS = ["evaluate", "--recording", SIM, "--layout", SIM_LAYOUT, "--now", "2026-12-06T00:00:00.000Z"];

  it("--layout: results[0].aisle with the model of the layout file, labelled simulated, no gate", async () => {
    const r = await run(ARGS, simIo());
    expect(r.code).toBe(EXIT.ok);
    const a = r.json().results[0].aisle;
    expect(a.model.aisleCount).toBeGreaterThan(0);
    expect(a.note).toContain("SIMULIERT");
    expect(a.note).toContain("Lab-Näherung");
    expect(r.json().cli.gates.evaluated).toEqual([]);
  });

  it("--demo-plan: no aisle key and one info line on stderr", async () => {
    const r = await run(["evaluate", "--recording", RECORDING, "--demo-plan", "--now", NOW]);
    expect(r.code).toBe(EXIT.ok);
    expect("aisle" in r.json().results[0]).toBe(false);
    expect(r.io.err.join("")).toContain("Gang-Auswertung: kein Layout mit Regalen");
  });

  it("--format csv gets the aisle columns only with a layout", async () => {
    const withLayout = await run([...ARGS, "--format", "csv"], simIo());
    const lines = withLayout.io.out.join("").split("\n");
    expect(lines[0]).toContain("aisle_correct_share");
    expect(lines[0].endsWith("aisle_label")).toBe(true);
    expect(lines[1].endsWith(",SIMULIERT \u00b7 Lab-N\u00e4herung")).toBe(true);
    const demo = await run(["evaluate", "--recording", RECORDING, "--demo-plan", "--now", NOW, "--format", "csv"]);
    expect(demo.io.out.join("").split("\n")[0]).not.toContain("aisle");
    expect(demo.io.out.join("")).not.toContain("Lab-N\u00e4herung");
  });
});
