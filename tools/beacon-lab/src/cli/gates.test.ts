import { describe, expect, it } from "vitest";
import type { ErrorMetrics } from "../core/types";
import { evaluateGates } from "./gates";

const metrics = (over: Partial<ErrorMetrics> = {}): ErrorMetrics => ({
  unit: "LE", epochsWithTruth: 50, validEstimates: 45, failedEstimates: 5, failureRate: 0.1,
  mean: 3, median: 2.9, rmse: 3.5, p90: 5, p95: 6, max: 9, within2: 0.3, within3: 0.6, within5: 0.9, ...over,
});

describe("evaluateGates", () => {
  it("passes and records value and unit (LE)", () => {
    const g = evaluateGates(metrics(), [{ metric: "median", op: "<=", limit: 3.5 }]);
    expect(g.passed).toBe(true);
    expect(g.evaluated).toEqual([{ metric: "median", op: "<=", limit: 3.5, unit: "LE", value: 2.9, passed: true }]);
  });

  it("fails when the limit is violated and keeps the unit m", () => {
    const g = evaluateGates(metrics({ unit: "m", median: 4.2 }), [{ metric: "median", op: "<=", limit: 3.5 }]);
    expect(g.passed).toBe(false);
    expect(g.evaluated[0]).toMatchObject({ unit: "m", value: 4.2, passed: false });
  });

  it("a missing value fails", () => {
    for (const bad of [null, Number.NaN, undefined]) {
      const g = evaluateGates(metrics({ median: bad as unknown as number | null }), [{ metric: "median", op: "<=", limit: 3.5 }]);
      expect(g.passed).toBe(false);
      expect(g.evaluated[0]).toMatchObject({ value: null, passed: false });
    }
  });

  it("no epoch with reference: rates and distances never pass", () => {
    const empty = metrics({ epochsWithTruth: 0, validEstimates: 0, failedEstimates: 0, failureRate: 0, within3: 0, median: null, p90: null });
    const g = evaluateGates(empty, [
      { metric: "median", op: "<=", limit: 3.5 },
      { metric: "failureRate", op: "<=", limit: 1 },
      { metric: "within3", op: ">=", limit: 0 },
      { metric: "epochsWithTruth", op: ">=", limit: 1 },
    ]);
    expect(g.evaluated.map((x) => x.passed)).toEqual([false, false, false, false]);
    expect(g.evaluated.slice(0, 3).every((x) => x.value === null)).toBe(true);
  });

  it("evaluates every gate, not only the first failing one", () => {
    const g = evaluateGates(metrics(), [
      { metric: "median", op: "<=", limit: 0.1 },
      { metric: "p90", op: "<=", limit: 0.1 },
      { metric: "min-ignored" as never, op: ">=", limit: 1 },
      { metric: "epochsWithTruth", op: ">=", limit: 10 },
    ]);
    expect(g.evaluated).toHaveLength(4);
    expect(g.evaluated.map((x) => x.passed)).toEqual([false, false, false, true]);
    expect(g.passed).toBe(false);
  });

  it("uses fraction and epochs units for shares and counts, and >= comparisons", () => {
    const g = evaluateGates(metrics(), [
      { metric: "within3", op: ">=", limit: 0.6 },
      { metric: "failureRate", op: "<=", limit: 0.05 },
      { metric: "epochsWithTruth", op: ">=", limit: 51 },
    ]);
    expect(g.evaluated.map((x) => [x.unit, x.passed])).toEqual([["fraction", true], ["fraction", false], ["epochs", false]]);
  });

  it("does not mutate the metrics and passes with no gates", () => {
    const m = metrics();
    const copy = structuredClone(m);
    expect(evaluateGates(m, [])).toEqual({ evaluated: [], passed: true });
    expect(m).toEqual(copy);
  });
});
