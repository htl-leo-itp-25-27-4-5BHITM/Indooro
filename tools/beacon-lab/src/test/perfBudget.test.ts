import { describe, expect, it } from "vitest";
import { REFERENCE_MS, MAX_FACTOR, budgetNote, loadFactor, perfBudgetMs } from "./perfBudget";

// The calibration function is injected, so these tests need no real timing and are load independent.
const at = (times: number) => () => REFERENCE_MS * times;

describe("loadFactor", () => {
  it("is 1 on an idle machine", () => {
    expect(loadFactor(at(1))).toBe(1);
  });
  it("is 1 when the calibration is faster than the reference", () => {
    expect(loadFactor(at(0.4))).toBe(1);
  });
  it("scales with the calibration time", () => {
    expect(loadFactor(at(3))).toBeCloseTo(3, 10);
  });
  it("clamps at 5", () => {
    expect(MAX_FACTOR).toBe(5);
    expect(loadFactor(at(20))).toBe(5);
    expect(loadFactor(at(100))).toBe(5);
  });
  it("takes the median of five calibrations (one lucky or one spiked sample does not decide)", () => {
    const seq = [REFERENCE_MS * 9, REFERENCE_MS * 1, REFERENCE_MS * 4, REFERENCE_MS * 3, REFERENCE_MS * 20];
    let i = 0;
    expect(loadFactor(() => seq[i++])).toBeCloseTo(4, 10);
    expect(i).toBe(5);
  });
});

describe("perfBudgetMs", () => {
  it("returns the base on an idle machine", () => {
    expect(perfBudgetMs(3000, at(1))).toBe(3000);
    expect(perfBudgetMs(3000, at(0.5))).toBe(3000);
  });
  it("returns 3 times the base at factor 3", () => {
    expect(perfBudgetMs(2000, at(3))).toBeCloseTo(6000, 6);
  });
  it("is clamped at 5 times the base for factor 20 and 100", () => {
    expect(perfBudgetMs(2000, at(20))).toBe(10000);
    expect(perfBudgetMs(2000, at(100))).toBe(10000);
  });
  it("never exceeds 5 * base and never goes below base", () => {
    for (const f of [0, 0.1, 1, 1.5, 4.9, 5, 5.1, 50, 1e6]) {
      const b = perfBudgetMs(700, at(f));
      expect(b).toBeGreaterThanOrEqual(700);
      expect(b).toBeLessThanOrEqual(3500);
    }
  });
  it("still fails a real regression: ten times the alone duration of the 200k CSV import (19 000 ms)", () => {
    const regressed = 19_000;
    expect(regressed < perfBudgetMs(3000, at(1))).toBe(false);
    expect(regressed < perfBudgetMs(3000, at(5))).toBe(false); // 15 000 at the maximum factor
  });
  it("passes the alone duration of that import at every factor", () => {
    for (const f of [1, 3, 5]) expect(1918 < perfBudgetMs(3000, at(f))).toBe(true);
  });
});

describe("budgetNote", () => {
  it("prints factor and budget for the assertion message", () => {
    expect(budgetNote(2000, at(3))).toBe("load factor 3.00, budget 6000 ms (base 2000 ms)");
  });
});

describe("real calibration", () => {
  it("returns a factor within [1, 5] without injection", () => {
    const f = loadFactor();
    expect(f).toBeGreaterThanOrEqual(1);
    expect(f).toBeLessThanOrEqual(5);
  });
});
