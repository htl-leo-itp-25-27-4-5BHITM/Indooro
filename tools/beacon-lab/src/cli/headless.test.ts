import { describe, expect, it } from "vitest";
import { DEFAULT_EVALUATION_OPTIONS, DEFAULT_POSITIONING_CONFIG } from "../core/defaults";
import { aisleModelForCampaign } from "../positioning/aisleCorrectness";
import { runPositioning } from "../positioning/pipeline";
import { CliUsageError } from "./args";
import { CliDataError, LeakageError, evaluateHeadless, type HeadlessInput } from "./headless";
import { LAYOUT, RECORDING, sample } from "./testutil";

const now = new Date("2026-01-01T00:00:00.000Z");
const input = (over: Partial<HeadlessInput> = {}): HeadlessInput => ({
  recording: { fileName: `some/dir/${RECORDING}`, text: sample(RECORDING) },
  layout: { fileName: LAYOUT, json: JSON.parse(sample(LAYOUT)) },
  options: { ...DEFAULT_EVALUATION_OPTIONS },
  now,
  ...over,
});

describe("evaluateHeadless", () => {
  it("is deterministic with a fixed clock (ids, timestamps, result)", async () => {
    const a = await evaluateHeadless(input());
    const b = await evaluateHeadless(input());
    const strip = (o: typeof a) => ({ ...o, campaign: { ...o.campaign, floorPlan: { ...o.campaign.floorPlan, id: "-" } } });
    expect(strip(a)).toEqual(strip(b));
    const run = a.runs[0];
    expect(run.id).toBe(`run-${run.provenance.sha256.slice(0, 12)}`);
    expect(run.role).toBe("evaluation");
    expect(run.createdAt).toBe(now.toISOString());
    expect(run.provenance.importedAt).toBe(now.toISOString());
    expect(a.result.computedAt).toBe(now.toISOString());
    expect(a.campaign.id).toBe("cli-campaign");
    expect(a.campaign.date).toBe("2026-01-01");
    expect(run.provenance.fileName).toBe(RECORDING); // base name only
  });

  it("equals a direct runPositioning call", async () => {
    const out = await evaluateHeadless(input());
    const direct = runPositioning({
      run: out.runs[0],
      campaign: out.campaign,
      config: DEFAULT_POSITIONING_CONFIG,
      options: DEFAULT_EVALUATION_OPTIONS,
      aisleModel: aisleModelForCampaign(out.campaign), // EP-87: the layout file now supplies the aisle model
    });
    expect(out.result.metrics).toEqual(direct.metrics);
    expect(out.result.dynamic).toEqual(direct.dynamic);
    expect(out.result.configHash).toBe(direct.configHash);
    expect(out.result.metrics.epochsWithTruth).toBeGreaterThan(0);
  });

  it("resolves the origin: flag, file, filename, default", async () => {
    const csv = "t;beaconId;rssi\n0;Indooro1;-70\n1;Indooro1;-71\n";
    const flag = await evaluateHeadless(input({ origin: "real" }));
    expect([flag.resolved.origin, flag.resolved.originSource]).toEqual(["real", "flag"]);

    const json = JSON.stringify({ format: "indooro-lab-json", origin: "synthetic", samples: [{ t: 0, beaconId: "Indooro1", rssi: -70 }] });
    const file = await evaluateHeadless(input({ recording: { fileName: "run.json", text: json } }));
    expect([file.resolved.origin, file.resolved.originSource]).toEqual(["synthetic", "file"]);

    const name = await evaluateHeadless(input({ recording: { fileName: "synthetic-x.csv", text: csv } }));
    expect([name.resolved.origin, name.resolved.originSource]).toEqual(["synthetic", "filename"]);

    const def = await evaluateHeadless(input({ recording: { fileName: "field.csv", text: csv } }));
    // EP-03: an undeclared origin is `unknown`, never `real`
    expect([def.resolved.origin, def.resolved.originSource]).toEqual(["unknown", "default"]);
  });

  it("uses the session-line origin of an Indooro recording as file suggestion and never presents non-measured data as real", async () => {
    const rec = (origin?: string): { fileName: string; text: string } => ({
      fileName: "synthetic-looking.jsonl",
      text:
        JSON.stringify({ type: "session", schema: "indooro-recording/3", ...(origin ? { origin } : {}) }) + "\n" +
        JSON.stringify({ type: "measurement", t: 0, beacon: "Indooro1", rssi: -70, source: "ranging" }) + "\n" +
        JSON.stringify({ type: "measurement", t: 1, beacon: "Indooro1", rssi: -71, source: "ranging" }) + "\n",
    });
    const cases: [string | undefined, string][] = [["measured", "real"], ["simulated", "simulated"], ["external", "external"], [undefined, "unknown"]];
    for (const [declared, expected] of cases) {
      const out = await evaluateHeadless(input({ recording: rec(declared) }));
      expect([declared, out.resolved.origin, out.resolved.originSource]).toEqual([declared, expected, "file"]);
    }
    for (const origin of ["simulated", "external", "unknown"] as const) {
      const out = await evaluateHeadless(input({ origin }));
      expect([out.resolved.origin, out.resolved.originSource, out.result.origin]).toEqual([origin, "flag", origin]);
    }
  });

  it("resolves the kind: flag, file, default", async () => {
    const csv = "t;beaconId;rssi\n0;Indooro1;-70\n";
    expect((await evaluateHeadless(input({ recording: { fileName: "a.csv", text: csv } }))).resolved).toMatchObject({ kind: "walk", kindSource: "default" });
    expect((await evaluateHeadless(input({ recording: { fileName: "a.csv", text: csv }, kind: "stationary" }))).resolved).toMatchObject({ kind: "stationary", kindSource: "flag" });
  });

  it("keeps the scale unconfirmed without a note and reports layout units", async () => {
    const a = await evaluateHeadless(input({ scale: { metersPerUnit: 0.5 } }));
    expect(a.campaign.floorPlan.scale).toMatchObject({ metersPerUnit: 0.5, confirmed: false });
    expect(a.resolved).toMatchObject({ scaleConfirmed: false, unit: "LE" });
    expect(a.result.warnings.some((w) => w.startsWith("Maßstab nicht bestätigt"))).toBe(true);
    const blank = await evaluateHeadless(input({ scale: { confirmNote: "  " } }));
    expect(blank.resolved.scaleConfirmed).toBe(false);
    const c = await evaluateHeadless(input({ scale: { metersPerUnit: 0.5, confirmNote: "Laser 12 m" } }));
    expect(c.resolved).toMatchObject({ scaleConfirmed: true, unit: "m" });
    expect(c.campaign.floorPlan.scale.note).toBe("Laser 12 m");
  });

  it("uses a manual path-loss model only as a pair", async () => {
    expect((await evaluateHeadless(input())).resolved.pathLossSource).toBe("default");
    const m = await evaluateHeadless(input({ algorithm: "trilateration", pathLoss: { rssiAt1m: -65, pathLossExponent: 2.2 } }));
    expect(m.campaign.pathLoss).toMatchObject({ rssiAt1m: -65, pathLossExponent: 2.2, source: "manual" });
    expect(m.result.warnings.some((w) => w.includes("manuell"))).toBe(true);
  });

  it("uses the built-in demo plan without a layout", async () => {
    const out = await evaluateHeadless(input({ layout: undefined, recording: { fileName: "synthetic-example.json", text: sample("synthetic-example.json") } }));
    expect(out.campaign.floorPlan.origin).toBe("synthetic");
    expect(out.result.metrics.epochsWithTruth).toBeGreaterThan(0);
  });

  it("applies config overrides and an explicit algorithm", async () => {
    const base = await evaluateHeadless(input());
    const over = await evaluateHeadless(input({ configOverride: { rssiFilter: { kind: "ema" } } }));
    expect(over.result.config.rssiFilter.kind).toBe("ema");
    expect(over.result.configHash).not.toBe(base.result.configHash);
    const algo = await evaluateHeadless(input({ configOverride: { algorithm: "strongest-beacon" }, algorithm: "trilateration" }));
    expect(algo.result.config.algorithm).toBe("trilateration");
    await expect(evaluateHeadless(input({ configOverride: { nope: 1 } }))).rejects.toBeInstanceOf(CliUsageError);
  });

  it("raises CliDataError for an invalid layout", async () => {
    const err = await evaluateHeadless(input({ layout: { fileName: "bad.json", json: { nothing: true } } })).catch((e: unknown) => e);
    expect(err).toBeInstanceOf(CliDataError);
    expect((err as CliDataError).issues.map((i) => i.code)).toContain("layout-invalid");
  });

  it("raises CliDataError for a blocking import issue", async () => {
    const csv = "t;beaconId;rssi\n1700000000;Indooro1;-70\n2023-11-14T22:13:20Z;Indooro1;-71\n";
    const err = await evaluateHeadless(input({ recording: { fileName: "mixed.csv", text: csv } })).catch((e: unknown) => e);
    expect(err).toBeInstanceOf(CliDataError);
    expect((err as CliDataError).issues.map((i) => i.code)).toContain("mixed-time-formats");
  });

  it("raises CliDataError when no sample survives the import", async () => {
    await expect(evaluateHeadless(input({ recording: { fileName: "empty.csv", text: "t;beaconId;rssi\n" } }))).rejects.toBeInstanceOf(CliDataError);
  });

  it("keeps unknown beacon ids as a warning", async () => {
    const csv = "t;beaconId;rssi\n0;ZZZ-unknown;-70\n1;Indooro1;-70\n";
    const out = await evaluateHeadless(input({ recording: { fileName: "u.csv", text: csv } }));
    expect(out.result.warnings.some((w) => w.includes("unbekannt") && w.includes("ZZZ-unknown"))).toBe(true);
  });

  it("knn-fingerprint without calibration raises CliDataError", async () => {
    await expect(evaluateHeadless(input({ algorithm: "knn-fingerprint" }))).rejects.toBeInstanceOf(CliDataError);
  });

  it("overlapping calibration raises LeakageError", async () => {
    const rec = { fileName: RECORDING, text: sample(RECORDING) };
    await expect(evaluateHeadless(input({ algorithm: "knn-fingerprint", calibration: [rec] }))).rejects.toBeInstanceOf(LeakageError);
  });

  it("accepts a distinct calibration file for knn-fingerprint", async () => {
    const cal = sample(RECORDING).replace(/-77/g, "-78");
    const out = await evaluateHeadless(input({ algorithm: "knn-fingerprint", calibration: [{ fileName: "cal.jsonl", text: cal }] }));
    expect(out.runs.map((r) => r.role)).toEqual(["evaluation", "calibration"]);
    expect(out.runs[1].id).toMatch(/^cal-1-[0-9a-f]{12}$/);
  });
});

describe("evaluateHeadless – aisle correctness (EP-87; all figures are simulated)", () => {
  const SIM = "simulated-straight-seed1.jsonl";
  const SIM_LAYOUT = "simulated-straight-seed1.layout.json";
  const simLayout = JSON.parse(sample(SIM_LAYOUT)) as { elements: { type: string }[]; gridSize: { width: number; height: number } };
  const simInput = (layoutJson: unknown = simLayout, over: Partial<HeadlessInput> = {}): HeadlessInput =>
    input({ recording: { fileName: SIM, text: sample(SIM) }, layout: { fileName: SIM_LAYOUT, json: layoutJson }, ...over });
  /** the beacons of the simulated layout, but only two aisles (three full-height shelf blocks) */
  const twoAisleLayout = {
    ...simLayout,
    elements: [
      ...simLayout.elements.filter((e) => e.type === "beacon"),
      ...[0, 15, 30].map((x, i) => ({ type: "shelf", id: 9100 + i, x, y: 0, width: 10, height: 60 })),
    ],
  };

  it("--layout with a two-aisle layout gives results[0].aisle.model.aisleCount 2", async () => {
    const out = await evaluateHeadless(simInput(twoAisleLayout));
    expect(out.result.aisle?.model.aisleCount).toBe(2);
    expect(out.result.aisle!.epochsWithTruth).toBe(out.result.metrics.epochsWithTruth);
    expect(out.campaign.layoutDocument).toBe(twoAisleLayout);
    expect(out.result.aisle!.note).toContain("SIMULIERT");
  });

  it("the model is derived from a wrapped layout document too", async () => {
    const out = await evaluateHeadless(simInput({ layout: twoAisleLayout }));
    expect(out.result.aisle?.model.aisleCount).toBe(2);
  });

  it("the real simulated layout has its aisles counted by the spatial model", async () => {
    const out = await evaluateHeadless(simInput());
    expect(out.result.aisle!.model.aisleCount).toBeGreaterThan(2);
    expect(out.result.aisle!.all.epochs + out.result.aisle!.truthOutsideAisle).toBe(out.result.aisle!.epochsWithTruth);
  });

  it("without a layout file (demo plan) there is no aisle key and no layout document", async () => {
    const out = await evaluateHeadless({ ...input(), layout: undefined });
    expect("aisle" in out.result).toBe(false);
    expect(out.campaign.layoutDocument).toBeUndefined();
    expect("layoutDocument" in out.campaign).toBe(false);
  });
});
