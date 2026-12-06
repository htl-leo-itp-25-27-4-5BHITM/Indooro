import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { parsePositionComparison, POSITION_COMPARISON_SCHEMA_V2 } from "./positionComparison";
import { pairRun } from "./runPairing";
import { parseRecordingForRun, runBaseName, truthAtTime } from "./recordingTruth";

const sample = (name: string) => readFileSync(new URL(`../../samples/${name}`, import.meta.url), "utf8");
const B = "position-comparison-v2-sample";

function mini(over: Record<string, unknown> = {}, epochExtra: Record<string, unknown> = {}): string {
  const est = (x: number, extra: Record<string, unknown> = {}) => ({ position: { x, y: 0 }, raw: { x, y: 0 }, confidence: 0.9, beacons: 3, trusted: true, ...extra });
  return JSON.stringify({
    schema: POSITION_COMPARISON_SCHEMA_V2,
    origin: "simulated",
    unit: "m",
    recording: { name: "r.jsonl", sha256: "a".repeat(64) },
    strategies: [
      { id: "a", label: "A" },
      { id: "b", label: "B" },
      { id: "c", label: "C" },
    ],
    epochs: [
      { t: 0, truth: { x: 0, y: 0 }, estimates: { a: est(1), b: est(2, { spreadMeters: 2.5, aisleID: "V2_0", aisleProbability: 0.8 }), c: { position: null, trusted: false } }, ...epochExtra },
      { t: 1, truth: { x: 1, y: 0 }, estimates: { a: est(1), b: est(3), c: est(1) } },
    ],
    ...over,
  });
}

describe("indooro-position-comparison/2", () => {
  it("reads N strategies with the optional fields and the file's truth", () => {
    const r = parsePositionComparison(mini());
    expect(r.ok).toBe(true);
    const c = r.comparison!;
    expect(c.schemaVersion).toBe(2);
    expect(c.methods.map((m) => m.id)).toEqual(["a", "b", "c"]);
    expect(c.dataOrigin).toBe("simulated");
    expect(c.hasTruth).toBe(true);
    const b = c.methods[1].details[0];
    expect(b).toMatchObject({ spreadM: 2.5, aisleId: "V2_0", aisleProbability: 0.8, trusted: true });
    expect(c.methods[0].details[0]).toMatchObject({ spreadM: null, aisleId: null, aisleProbability: null });
    expect(c.methods[2].estimates[0].position).toBeNull();
    expect(c.methods[2].details[0].trusted).toBe(false);
    expect(c.methods[0].metrics.epochsWithTruth).toBe(2);
  });

  it("a strategy without an entry in an epoch displayed nothing", () => {
    const doc = JSON.parse(mini());
    delete doc.epochs[1].estimates.c;
    const c = parsePositionComparison(JSON.stringify(doc)).comparison!;
    expect(c.methods[2].estimates[1].position).toBeNull();
  });

  it("maps origins; unknown and undeclared never count as measured", () => {
    expect(parsePositionComparison(mini({ origin: "measured" })).comparison!.dataOrigin).toBe("real");
    expect(parsePositionComparison(mini({ origin: "external" })).comparison!.dataOrigin).toBe("external");
    expect(parsePositionComparison(mini({ origin: "unknown" })).comparison!.dataOrigin).toBe("unknown");
    const undeclared = parsePositionComparison(mini({ origin: "banana" }));
    expect(undeclared.comparison!.dataOrigin).toBe("unknown");
    expect(undeclared.issues.map((i) => i.code)).toContain("origin-undeclared");
  });

  it("keeps importing /1 files: two methods, field origin counts as unknown", () => {
    const v1 = parsePositionComparison(sample("synthetic-position-comparison.json")).comparison!;
    expect(v1.schemaVersion).toBe(1);
    expect(v1.methods).toHaveLength(2);
    expect(v1.dataOrigin).toBe("synthetic");
    const field = JSON.parse(sample("synthetic-position-comparison.json"));
    field.origin = "field";
    expect(parsePositionComparison(JSON.stringify(field)).comparison!.dataOrigin).toBe("unknown");
  });

  it("reads the shipped replay output (one strategy, origin unknown)", () => {
    const c = parsePositionComparison(sample("synthetic-position-comparison-2.json")).comparison!;
    expect(c.schemaVersion).toBe(2);
    expect(c.methods.map((m) => m.id)).toEqual(["trilateration"]);
    expect(c.dataOrigin).toBe("unknown");
    expect(c.summaryMismatches).toEqual([]);
  });
});

describe("recording pairing", () => {
  const recordingText = sample(`${B}.jsonl`);
  const recording = parseRecordingForRun(recordingText, `${B}.jsonl`).recording!;

  it("reads session, truth and the hash of the recording", () => {
    expect(recording.origin).toBe("simulated");
    expect(recording.source).toMatchObject({ kind: "simulator", scenarioId: "straight", seed: 1 });
    expect(recording.truth.length).toBeGreaterThan(5);
    expect(recording.sha256).toMatch(/^[0-9a-f]{64}$/);
  });

  it("takes truth from the paired recording and recomputes the metrics (3 strategies)", () => {
    const text = sample(`${B}.comparison.json`);
    expect(parsePositionComparison(text).comparison!.hasTruth).toBe(false);
    const r = pairRun(text, recording);
    expect(r.ok).toBe(true);
    const c = r.comparison!;
    expect(c.methods).toHaveLength(3);
    expect(c.hasTruth).toBe(true);
    expect(c.dataOrigin).toBe("simulated");
    expect(c.methods[0].metrics.epochsWithTruth).toBeGreaterThan(10);
    // the third strategy is the first one shifted 3 m east
    const [a, , biased] = c.methods;
    const i = a.estimates.findIndex((e) => e.position !== null);
    expect(biased.estimates[i].position!.x - a.estimates[i].position!.x).toBeCloseTo(3, 6);
  });

  it("refuses a recording with another hash and names both hashes", () => {
    const other = { ...recording, sha256: "b".repeat(64) };
    const r = pairRun(sample(`${B}.comparison.json`), other);
    expect(r.ok).toBe(false);
    const issue = r.issues.find((i) => i.code === "recording-hash-mismatch")!;
    expect(issue.message).toContain(recording.sha256);
    expect(issue.message).toContain("b".repeat(64));
  });

  it("does not replace truth the file carries", () => {
    const r = pairRun(mini(), { ...recording, sha256: "a".repeat(64), truth: [{ t: 0, x: 50, y: 50 }, { t: 1, x: 50, y: 50 }] });
    expect(r.ok).toBe(true);
    expect(r.comparison!.methods[0].estimates[0].truth).toEqual({ x: 0, y: 0 });
  });

  it("interpolates truth linearly and holds at equal marks", () => {
    const truth = [{ t: 0, x: 0, y: 0 }, { t: 10, x: 10, y: 0 }, { t: 20, x: 10, y: 0 }];
    expect(truthAtTime(truth, 5)).toEqual({ x: 5, y: 0 });
    expect(truthAtTime(truth, 15)).toEqual({ x: 10, y: 0 });
    expect(truthAtTime(truth, 21)).toBeNull();
    expect(truthAtTime(truth, -1)).toBeNull();
  });

  it("finds the base name of run files", () => {
    expect(runBaseName("s__x__1.comparison.json")).toBe("s__x__1");
    expect(runBaseName("s__x__1.jsonl")).toBe("s__x__1");
    expect(runBaseName("s__x__1.layout.json")).toBe("s__x__1");
    expect(runBaseName("other.json")).toBeNull();
  });
});
