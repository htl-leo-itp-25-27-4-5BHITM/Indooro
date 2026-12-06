import { describe, expect, it } from "vitest";
import { formatSigned, formatStat, formatValue, ROLE_CALLOUT, strategyDisplay, worseStat } from "./metrics";

describe("benchmark metric formatting", () => {
  it("labels benchmark strategies as the Swift core and prefixed ones as Lab approximations", () => {
    expect(strategyDisplay("trilateration")).toBe("iOS-Kern (Swift): trilateration");
    expect(strategyDisplay("lab:weighted-centroid")).toBe("Lab-Näherung: weighted-centroid");
  });

  it("shows the file's numbers with interval and n, nothing recomputed", () => {
    expect(formatStat({ value: 0.5, ci95: [0.25, 0.75], n: 10 }, "share")).toBe("50,0 % [25,0 – 75,0 %] · n = 10");
    expect(formatStat({ value: 2.345, ci95: [1, 3], n: 4 }, "m")).toBe("2,35 m [1,00 – 3,00 m] · n = 4");
    expect(formatStat({ value: null, ci95: [null, null], n: 0 }, "s")).toBe("– · n = 0");
    expect(formatStat(undefined, "m")).toBe("–");
    expect(formatValue(null, "m")).toBe("–");
  });

  it("signs paired differences", () => {
    expect(formatSigned({ value: -0.4, ci95: [-0.5, -0.1], n: 3 }, "m")).toBe("-0,40 m [-0,50 – -0,10] · n = 3");
    expect(formatSigned({ value: 0.02, ci95: [0, 0.04], n: 3 }, "share")).toBe("+2,0 Prozentpunkte [0,0 – 4,0] · n = 3");
  });

  it("picks the worse of two families by the direction of the metric", () => {
    const a = { value: 1, ci95: [0, 2] as [number, number], n: 1 };
    const b = { value: 3, ci95: [2, 4] as [number, number], n: 1 };
    expect(worseStat(a, b, true)).toBe(b);
    expect(worseStat(a, b, false)).toBe(a);
    expect(worseStat(undefined, b, true)).toBe(b);
  });

  it("has the role sentence of the spec", () => {
    expect(ROLE_CALLOUT).toBe("Lab-Algorithmen sind Näherungen und nicht Grundlage von Entscheidungen; Entscheidungen beruhen auf dem Benchmark.");
  });
});
