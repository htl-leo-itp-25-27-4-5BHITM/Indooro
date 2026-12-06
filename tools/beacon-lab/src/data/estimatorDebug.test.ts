import { readFileSync } from "node:fs";
import { createHash } from "node:crypto";
import { describe, expect, it } from "vitest";
import { beliefAt, parseEstimatorDebug } from "./estimatorDebug";

const sample = (n: string) => readFileSync(new URL(`../../samples/${n}`, import.meta.url), "utf8");
const header = (over: Record<string, unknown> = {}) => JSON.stringify({ type: "header", schema: "indooro-estimator-debug/1", strategy: "gridBayes", cellSizeM: 1, recordingSha256: "a".repeat(64), ...over });
const belief = (t: number, cells: unknown[], aisles: unknown[] = [["V1", 0.5]]) => JSON.stringify({ type: "belief", t, cells, aisles, offsetDb: -3 });

describe("estimator debug stream", () => {
  it("reads the shipped sample: header plus 5 belief epochs of the v2 sample run", () => {
    const r = parseEstimatorDebug(sample("estimator-debug-sample.jsonl"));
    expect(r.ok).toBe(true);
    expect(r.stream!.epochs).toHaveLength(5);
    expect(r.stream!.strategy).toBe("gridBayes");
    const sha = createHash("sha256").update(readFileSync(new URL("../../samples/position-comparison-v2-sample.jsonl", import.meta.url))).digest("hex");
    expect(r.stream!.recordingSha256).toBe(sha);
    for (const e of r.stream!.epochs) {
      expect(e.cells.reduce((s, c) => s + c[2], 0)).toBeGreaterThanOrEqual(0.95);
      expect(e.aisles.reduce((s, a) => s + a[1], 0)).toBeLessThanOrEqual(1);
    }
    expect(r.issues).toEqual([]);
  });

  it("rejects a wrong or missing header", () => {
    expect(parseEstimatorDebug("").issues[0].code).toBe("debug-empty");
    expect(parseEstimatorDebug("{nope").issues[0].code).toBe("debug-header");
    expect(parseEstimatorDebug(header({ schema: "other/1" })).issues[0].code).toBe("debug-schema");
    expect(parseEstimatorDebug(header({ recordingSha256: "xyz" })).issues[0].code).toBe("debug-header");
    expect(parseEstimatorDebug(header({ cellSizeM: 0 })).issues[0].code).toBe("debug-header");
  });

  it("drops malformed lines with a warning and keeps the valid ones", () => {
    const text = [header(), belief(1, [[0.5, 0.5, 1]]), "{broken", belief(2, [[0.5, 0.5, 1]]), JSON.stringify({ type: "belief", t: 3 })].join("\n");
    const r = parseEstimatorDebug(text);
    expect(r.ok).toBe(true);
    expect(r.stream!.epochs).toHaveLength(2);
    const issue = r.issues.find((i) => i.code === "debug-line-invalid")!;
    expect(issue.count).toBe(2);
  });

  it("checks the probability mass: more than 1 is dropped, less than 95 percent is warned", () => {
    const text = [header(), belief(1, [[0, 0, 0.7], [1, 0, 0.7]]), belief(2, [[0, 0, 0.5]]), belief(3, [[0, 0, 1]], [["A", 0.8], ["B", 0.5]]), belief(4, [[0, 0, 1]])].join("\n");
    const r = parseEstimatorDebug(text);
    expect(r.stream!.epochs.map((e) => e.t)).toEqual([2, 4]);
    expect(r.issues.map((i) => i.code).sort()).toEqual(["debug-line-invalid", "debug-mass-low"]);
  });

  it("fails without any valid epoch", () => {
    expect(parseEstimatorDebug(header()).issues[0].code).toBe("debug-no-epochs");
  });

  it("holds the latest epoch at or before the replay time", () => {
    const stream = parseEstimatorDebug([header(), belief(10, [[0, 0, 1]]), belief(20, [[1, 1, 1]])].join("\n")).stream!;
    expect(beliefAt(stream, 5)).toBeNull();
    expect(beliefAt(stream, 10)!.cells[0][0]).toBe(0);
    expect(beliefAt(stream, 15)!.t).toBe(10);
    expect(beliefAt(stream, 25)!.t).toBe(20);
  });
});
