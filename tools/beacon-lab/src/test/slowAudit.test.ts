import { describe, expect, it } from "vitest";
import { aloneEstimateMs, hasExplicitTimeout, isSlowAlone } from "./slowAudit";

describe("aloneEstimateMs / isSlowAlone (audit is load-aware, EP-103 3.4 / 5.3)", () => {
  it("divides the measured duration by the load factor", () => {
    expect(aloneEstimateMs(3000, 3)).toBe(1000);
    expect(aloneEstimateMs(500, 1)).toBe(500);
  });
  it("a 2600 ms test measured at factor 5 is about 520 ms alone: not slow", () => {
    expect(isSlowAlone(2600, 5, 1000)).toBe(false);
  });
  it("a 2600 ms test at factor 1 (idle machine) is slow", () => {
    expect(isSlowAlone(2600, 1, 1000)).toBe(true);
  });
  it("the threshold itself is not slow (strictly above)", () => {
    expect(isSlowAlone(1000, 1, 1000)).toBe(false);
  });
  it("the factor never lowers the measurement below the clamp: factor below 1 counts as 1", () => {
    expect(aloneEstimateMs(1500, 0.2)).toBe(1500);
  });
});

describe("hasExplicitTimeout", () => {
  const src = `
    it("has numeric", () => {}, 15_000);
    it("has option", { timeout: 9000 }, () => {});
    it("has none", () => {});
    it("has none either", async () => { await x(1000); });
  `;
  it("sees a numeric last argument", () => expect(hasExplicitTimeout(src, "has numeric")).toBe(true));
  it("sees a timeout option", () => expect(hasExplicitTimeout(src, "has option")).toBe(true));
  it("reports a missing timeout", () => {
    expect(hasExplicitTimeout(src, "has none")).toBe(false);
    expect(hasExplicitTimeout(src, "has none either")).toBe(false);
  });
  it("returns null for a test it cannot locate", () => expect(hasExplicitTimeout(src, "nope")).toBeNull());
});
