import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { describe, expect, it } from "vitest";
import type { PositionEstimate } from "../core/types";
import { deriveAisleModel } from "../spatial/spatialModel";
import { aisleModelFromLayoutDocument, computeAisleCorrectness } from "./aisleCorrectness";

/**
 * Parity of the Lab figure with the Python field metric (`scripts/field/field_stats.py`, "Gehzeit im richtigen Gang")
 * on one hand-computed fixture whose two 2 m aisles are the same in both definitions (all data is invented test data, simulated).
 * The test does not run Python; the Python counts below were obtained with
 *   python3 -I scripts/field/field_stats.py --ticks tools/beacon-lab/src/positioning/fixtures/aisle-parity.ticks.csv \
 *     --layout tools/beacon-lab/src/positioning/fixtures/aisle-parity.python-layout.json
 * on 2026-12-07 (table "Gehzeit im richtigen Gang": 16 evaluated, 12 correct, 2 excluded).
 */
const PYTHON = { evaluated: 16, correct: 12, excluded: 2 } as const;

const dir = resolve(__dirname, "fixtures");
const fixture = JSON.parse(readFileSync(resolve(dir, "aisle-parity.json"), "utf8")) as {
  layout: unknown;
  ticks: { t: number; truth: [number, number]; est: [number, number] | null }[];
  expectedLab: Record<string, number>;
};
const pyLayout = JSON.parse(readFileSync(resolve(dir, "aisle-parity.python-layout.json"), "utf8")) as { elements: { x: number; y: number; width: number; height: number }[] };

const estimates: PositionEstimate[] = fixture.ticks.map((k) => ({
  t: k.t,
  position: k.est ? { x: k.est[0], y: k.est[1] } : null,
  rawPosition: null,
  inputs: [],
  truth: { x: k.truth[0], y: k.truth[1] },
  errorUnits: null,
}));

describe("aisle correctness parity with field_stats.py (simulated fixture)", () => {
  const model = aisleModelFromLayoutDocument(fixture.layout)!;
  const r = computeAisleCorrectness(estimates, model, { origin: "simulated" });

  it("the two aisles of the spatial model are the rectangles of the Python layout", () => {
    expect(model.aisles).toHaveLength(2);
    expect(pyLayout.elements).toHaveLength(2);
    for (const rect of pyLayout.elements) {
      const cells = new Set<number>();
      model.aisleIndex.forEach((label, i) => {
        const x = i % model.grid.cols;
        const y = Math.floor(i / model.grid.cols);
        if (label && x >= rect.x && x < rect.x + rect.width && y >= rect.y && y < rect.y + rect.height) cells.add(label);
      });
      expect(cells.size).toBe(1); // the rectangle lies completely inside one aisle segment
      const label = [...cells][0];
      const area = model.aisleIndex.reduce((n, l) => n + (l === label ? 1 : 0), 0);
      expect(area).toBe(rect.width * rect.height); // and the segment has no further cell
    }
  });

  it("the Lab gives the hand-computed counts", () => {
    expect(r.epochsWithTruth).toBe(fixture.expectedLab.epochsWithTruth);
    expect(r.truthOutsideAisle).toBe(fixture.expectedLab.truthOutsideAisle);
    expect(r.all).toMatchObject({ epochs: 18, correct: 12, wrong: 2, undecided: 2, failed: 2 });
    expect(r.all.correctShare).toBeCloseTo(12 / 18, 12);
    expect(r.walking).toEqual(r.all); // no marker holds
  });

  it("agrees with the Python counts where the definitions agree and differs exactly by the failed epochs", () => {
    // same correct count and same excluded (truth in no aisle) count
    expect(r.all.correct).toBe(PYTHON.correct);
    expect(r.truthOutsideAisle).toBe(PYTHON.excluded);
    // Python does not evaluate ticks without estimate; the Lab counts them as `failed` in the denominator
    expect(r.all.epochs - r.all.failed).toBe(PYTHON.evaluated);
    // Python: "correct" over evaluated = 0.75; Lab: over all epochs in aisles = 0.667 (failed counts, undecided is its own class)
    expect(PYTHON.correct / PYTHON.evaluated).toBe(0.75);
    expect(r.all.correctShare!).toBeLessThan(PYTHON.correct / PYTHON.evaluated);
  });

  it("the CSV and the JSON of the fixture hold the same ticks", () => {
    const rows = readFileSync(resolve(dir, "aisle-parity.ticks.csv"), "utf8").trim().split("\n").slice(1);
    expect(rows).toHaveLength(fixture.ticks.length);
    rows.forEach((row, i) => {
      const c = row.split(",");
      const k = fixture.ticks[i];
      expect([Number(c[0]), Number(c[1]), Number(c[2])]).toEqual([k.t, k.truth[0], k.truth[1]]);
      expect(c[3] === "" ? null : [Number(c[3]), Number(c[4])]).toEqual(k.est);
    });
  });

  it("the layout is derived by the shared model (nothing hand-written in the Lab)", () => {
    expect(deriveAisleModel(fixture.layout).aisles.map((a) => a.cellCount)).toEqual([20, 20]);
  });
});
