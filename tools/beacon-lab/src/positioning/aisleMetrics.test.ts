import { readdirSync, readFileSync, statSync } from "node:fs";
import { join, resolve } from "node:path";
import { describe, expect, it } from "vitest";
import { aisleShares, buildConfusion, COLUMN_FAILED, COLUMN_NONE, wrongAisleEpochs } from "./aisleMetrics";
import type { EpochRecord, Outcome } from "./benchmarkMetrics";

function epoch(t: number, truthAisle: string | null, estAisle: string | null, outcome: Outcome | null): EpochRecord {
  return { t, truthCell: [0, 0], truthAisle, estAisle, outcome, error: outcome === "failed" ? null : 1, truth: [1, t], estimate: outcome === "failed" ? null : [2, t] };
}

describe("aisle confusion", () => {
  it("10 epochs in aisle 3 of which 2 are estimated in aisle 4 give 2 in (3, 4) and two map markers", () => {
    const eps: EpochRecord[] = [];
    for (let i = 0; i < 8; i++) eps.push(epoch(i, "V3_0", "V3_0", "correct"));
    eps.push(epoch(8, "V3_0", "V4_0", "wrong"), epoch(9, "V3_0", "V4_0", "wrong"));
    const table = buildConfusion(eps);
    expect(table.counts["V3_0"]["V4_0"]).toBe(2);
    expect(table.counts["V3_0"]["V3_0"]).toBe(8);
    expect(table.total).toBe(10);
    expect(wrongAisleEpochs(eps).map((e) => e.t)).toEqual([8, 9]);
  });

  it("counts undecided and failed epochs in their own columns and ignores epochs outside every aisle", () => {
    const table = buildConfusion([epoch(0, "A", null, "undecided"), epoch(1, "A", null, "failed"), epoch(2, null, "A", null)]);
    expect(table.counts["A"][COLUMN_NONE]).toBe(1);
    expect(table.counts["A"][COLUMN_FAILED]).toBe(1);
    expect(table.total).toBe(2);
    expect(table.columns.slice(-2)).toEqual([COLUMN_NONE, COLUMN_FAILED]);
  });

  it("the four shares come together and sum to 1", () => {
    const s = aisleShares([epoch(0, "A", "A", "correct"), epoch(1, "A", "B", "wrong"), epoch(2, "A", null, "undecided"), epoch(3, "A", null, "failed")]);
    expect([s.correct, s.wrong, s.undecided, s.failed]).toEqual([0.25, 0.25, 0.25, 0.25]);
    expect(aisleShares([]).correct).toBeNull();
  });
});

describe("no second aisle algorithm", () => {
  /** The function that derives aisle segments; it may be defined only in src/spatial and imported elsewhere. */
  const NAME = "deriveAisleModel";
  function walk(dir: string): string[] {
    return readdirSync(dir).flatMap((f) => {
      const p = join(dir, f);
      return statSync(p).isDirectory() ? walk(p) : /\.(ts|tsx)$/.test(f) ? [p] : [];
    });
  }
  it("is defined only in the spatial module", () => {
    const src = resolve(__dirname, "..");
    const definers = walk(src).filter((f) => !/\.test\.tsx?$/.test(f) && new RegExp(`function\\s+${NAME}\\b|const\\s+${NAME}\\s*=`).test(readFileSync(f, "utf8")));
    expect(definers.map((f) => f.slice(src.length + 1))).toEqual(["spatial/spatialModel.ts"]);
  });

  it("the aisle metrics modules import the model and contain no ray or run walking of their own", () => {
    for (const f of ["positioning/aisleMetrics.ts", "positioning/benchmarkMetrics.ts"]) {
      const text = readFileSync(resolve(__dirname, "..", f), "utf8");
      expect(text, f).not.toMatch(/aisleReach|const ray\b|blockedByElement/);
    }
    expect(readFileSync(resolve(__dirname, "benchmarkMetrics.ts"), "utf8")).toContain('from "../spatial/spatialModel"');
  });
});
