import { readFileSync, readdirSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { isMeasuredEvidence, isNotMeasurement, aggregateOrigin } from "../core/origin";
import { runImport, resolveRecordingOrigin } from "./import";

/** Shared conformance samples of the recording format (recording/schema/samples), see recording/README.md. */
const ROOT = new URL("../../../../recording/schema/samples/", import.meta.url);
const SCHEMA_DIR = new URL("../../../../recording/schema/", import.meta.url);
const KNOWN = ["Indooro1", "Indooro2", "Indooro3", "Indooro4"];

interface LabValid { origin: string | null; role: string | null; samples: number; references: number; markers: number; issues: string[] }
interface Expectation { valid: boolean; summary?: { schema: string | null; origin: string }; readers: { lab: LabValid | string } }
const expectations = JSON.parse(readFileSync(new URL("expectations.json", ROOT), "utf8")) as Record<string, Expectation>;

const load = (key: string) => readFileSync(new URL(`${key}.jsonl`, ROOT), "utf8");
const importSample = (key: string) => runImport({ fileName: `${key.split("/")[1]}.jsonl`, text: load(key), knownBeaconIds: KNOWN });

describe("recording conformance samples (Lab importer)", () => {
  it("expectations cover exactly the sample files", () => {
    const files = ["valid", "invalid"].flatMap((d) => readdirSync(new URL(`${d}/`, ROOT)).map((f) => `${d}/${f.replace(/\.jsonl$/, "")}`));
    expect(Object.keys(expectations).sort()).toEqual(files.sort());
  });

  for (const [key, exp] of Object.entries(expectations).filter(([, e]) => e.valid)) {
    it(`valid sample ${key}`, async () => {
      const out = await importSample(key);
      const lab = exp.readers.lab as LabValid;
      expect(out.ok).toBe(true);
      expect({
        origin: out.suggested?.origin ?? null,
        role: out.suggested?.role ?? null,
        samples: out.samples.length,
        references: out.references.length,
        markers: out.references.filter((r) => r.label !== undefined).length,
        issues: [...new Set(out.provenance.issues.map((i) => i.code))].sort(),
      }).toEqual(lab);
      expect(out.provenance.issues.map((i) => i.code)).not.toContain("unknown-line-type");
    });
  }

  it("a marker with a combining scalar drops the label but keeps the position", async () => {
    const out = await importSample("invalid/v3-truth-marker-combining-scalar");
    expect(out.ok).toBe(true);
    expect(out.provenance.issues.map((i) => i.code)).toContain("invalid-marker");
    expect(out.references).toHaveLength(1);
    expect(out.references[0].position.x).toBe(1.5);
    expect(out.references[0].position.y).toBe(2.0);
    expect(out.references[0].label).toBeUndefined();
  });

  it("scenario Marker count: 60 continuous + 2 marker truth lines give 2 references", async () => {
    const lines = [
      '{"type":"session","t":1,"schema":"indooro-recording/3","origin":"simulated","receiver":"profile-ios-default","source":{"kind":"simulator","generator":"g","version":"1","seed":1,"scenarioId":"s","parameterHash":"' + "0".repeat(64) + '"}}',
      '{"type":"measurement","t":1,"source":"ranging","beacon":"Indooro1","rssi":-60,"accuracy":2,"proximity":"near"}',
      ...Array.from({ length: 60 }, (_, i) => `{"type":"truth","t":${i},"x":${i / 10},"y":1,"kind":"continuous"}`),
      '{"type":"truth","t":10,"x":1,"y":1,"marker":"M1","kind":"marker"}',
      '{"type":"truth","t":20,"x":2,"y":1,"kind":"marker"}',
    ];
    const out = await runImport({ fileName: "walk.jsonl", text: lines.join("\n"), knownBeaconIds: KNOWN });
    expect(out.references).toHaveLength(2);
    expect(out.provenance.issues.map((i) => i.code)).toContain("continuous-truth");
  });

  for (const [key, exp] of Object.entries(expectations).filter(([, e]) => !e.valid)) {
    it(`invalid sample ${key}: reader behaviour`, async () => {
      const out = await importSample(key);
      if (exp.readers.lab === "accepts") expect(out.ok).toBe(true);
      else {
        expect(out.ok).toBe(false);
        expect(out.provenance.issues.filter((i) => i.severity === "error").map((i) => i.code)).toContain(exp.readers.lab);
        expect(out.suggested?.origin).toBeUndefined();
      }
    });
  }

  it("an unrecognized declared origin is an error and never guessed as real", async () => {
    const out = await importSample("invalid/v3-unknown-origin");
    expect(out.ok).toBe(false);
    expect(out.provenance.recordingOrigin).toBeUndefined();
  });

  it("shadow lines are counted, produce an info issue and no unknown-type warning", async () => {
    const lines = load("valid/v3-measured-shadow").split("\n").filter(Boolean);
    const many = [...lines, ...Array.from({ length: 117 }, (_, i) => JSON.stringify({ type: "shadow", t: 1795000010 + i, legacy: { status: "none" }, engine: { status: "none" } }))];
    const out = await runImport({ fileName: "x.jsonl", text: many.join("\n") + "\n", knownBeaconIds: KNOWN });
    const shadow = out.provenance.issues.find((i) => i.code === "shadow-lines");
    expect(shadow?.severity).toBe("info");
    expect(shadow?.count).toBe(120);
    expect(out.provenance.issues.map((i) => i.code)).not.toContain("unknown-line-type");
    expect(out.suggested?.role).toBe("exploration");
    expect(out.samples).toHaveLength(2);
  });

  it("an unknown schema version keeps the warning and is read like version 3", async () => {
    const out = await importSample("invalid/v3-schema-version-4");
    expect(out.provenance.issues.find((i) => i.code === "unknown-recording-schema")?.message).toContain("Unbekannte Aufnahme-Version");
    expect(out.suggested?.origin).toBe("real");
  });

  it("the source of a /3 file is shown in the summary and kept in the provenance", async () => {
    const sim = await importSample("valid/v3-simulated");
    expect(sim.provenance.issues.find((i) => i.code === "recording-source")?.message).toContain("indooro-sim-lab");
    expect(sim.provenance.issues.find((i) => i.code === "recording-source")?.message).toContain("Seed 7");
    const ext = await importSample("valid/v3-external");
    expect(ext.provenance.issues.find((i) => i.code === "recording-source")?.message).toContain("CC-BY-4.0");
    expect(ext.provenance.recordingSource?.datasetId).toBe("conformance-sample");
    expect(ext.suggested?.origin).toBe("external");
  });
});

describe("origin resolution (shared table)", () => {
  const table = JSON.parse(readFileSync(new URL("origin-resolution.json", SCHEMA_DIR), "utf8")) as {
    cases: { id: string; schema: string | null; origin?: string | null; fileName: string | null; expected: string }[];
  };
  for (const c of table.cases) {
    it(c.id, () => {
      const session = c.schema === null ? undefined : { schema: c.schema, ...(c.origin !== undefined && c.origin !== null ? { origin: c.origin } : {}) };
      expect(resolveRecordingOrigin(session, c.fileName)).toBe(c.expected);
    });
  }
});

describe("measured evidence", () => {
  const run = (origin: string, format: string, recordingOrigin?: string) =>
    ({ origin, provenance: { format, recordingOrigin } }) as unknown as Parameters<typeof isMeasuredEvidence>[0];
  it("only an explicitly measured recording imported as real qualifies", () => {
    expect(isMeasuredEvidence(run("real", "indooro-jsonl", "measured"))).toBe(true);
    expect(isMeasuredEvidence(run("real", "indooro-jsonl", "unknown"))).toBe(false);
    expect(isMeasuredEvidence(run("real", "indooro-jsonl"))).toBe(false);
    expect(isMeasuredEvidence(run("unknown", "indooro-jsonl", "measured"))).toBe(false);
    for (const o of ["simulated", "external", "synthetic", "unknown"]) expect(isMeasuredEvidence(run(o, "csv"))).toBe(false);
    expect(isMeasuredEvidence(run("real", "csv"))).toBe(true);
  });
  it("aggregation and notice helpers keep unknown visible", () => {
    expect(aggregateOrigin(["real", "unknown"])).toBe("unknown");
    expect(aggregateOrigin(["real", "simulated", "unknown"])).toBe("simulated");
    expect(aggregateOrigin(["real"])).toBe("real");
    expect(isNotMeasurement("external")).toBe(true);
    expect(isNotMeasurement("unknown")).toBe(false);
  });
});
