import { describe, expect, it } from "vitest";
import type { PositionEstimate } from "../core/types";
import { deriveAisleModel, aisleLabelAt } from "../spatial/spatialModel";
import { aisleShares } from "./aisleMetrics";
import { aisleModelFromLayoutDocument, computeAisleCorrectness } from "./aisleCorrectness";
import type { EpochRecord, Outcome } from "./benchmarkMetrics";

/** Two vertical aisles: A1 = x 2..4, A2 = x 7..9 (shelf columns at x 0-1, 5-6, 10-11 on a 12 x 10 grid). */
const shelf = (x: number) => ({ type: "shelf", x, y: 0, width: 2, height: 10 });
export const TWO_AISLES = { gridSize: { width: 12, height: 10 }, elements: [shelf(0), shelf(5), shelf(10)] };
const model = deriveAisleModel(TWO_AISLES);

const A1 = { x: 3.5, y: 5.5 };
const A2 = { x: 8.5, y: 5.5 };
const SHELF = { x: 5.5, y: 5.5 }; // inside a shelf: no aisle

const est = (t: number, position: { x: number; y: number } | null, truth: { x: number; y: number } | null = A1): PositionEstimate => ({
  t,
  position,
  rawPosition: position,
  inputs: [],
  truth,
  errorUnits: null,
});

describe("computeAisleCorrectness", () => {
  it("the fixture has exactly two aisles and the probe points lie where the tests say", () => {
    expect(model.aisles).toHaveLength(2);
    expect(aisleLabelAt(model, A1.x, A1.y)).not.toBe(0);
    expect(aisleLabelAt(model, A2.x, A2.y)).not.toBe(0);
    expect(aisleLabelAt(model, A1.x, A1.y)).not.toBe(aisleLabelAt(model, A2.x, A2.y));
    expect(aisleLabelAt(model, SHELF.x, SHELF.y)).toBe(0);
  });

  it("8 correct, 1 wrong, 1 undecided of 10 epochs", () => {
    const e = [
      ...Array.from({ length: 8 }, (_, i) => est(i, A1)),
      est(8, A2),
      est(9, SHELF),
    ];
    const r = computeAisleCorrectness(e, model, { origin: "simulated" });
    expect(r.all).toMatchObject({ epochs: 10, correct: 8, wrong: 1, undecided: 1, failed: 0, correctShare: 0.8 });
    const s = r.all;
    expect(s.correctShare! + s.wrongShare! + s.undecidedShare! + s.failedShare!).toBeCloseTo(1, 12);
    expect(r.model.aisleCount).toBe(2);
    expect(r.unit).toBe("cells");
    expect(r.all.correctCI!.low).toBeCloseTo(0.49, 2);
    expect(r.all.correctCI!.high).toBeCloseTo(0.943, 3);
  });

  it("a failed estimate counts in the denominator", () => {
    const e = [...Array.from({ length: 8 }, (_, i) => est(i, A1)), est(8, null), est(9, null)];
    const r = computeAisleCorrectness(e, model, {});
    expect(r.all).toMatchObject({ epochs: 10, correct: 8, failed: 2, correctShare: 0.8 });
    expect(r.all.correctShare).not.toBe(1);
  });

  it("truth outside every aisle is reported but not counted", () => {
    const e = [
      ...Array.from({ length: 10 }, (_, i) => est(i, A1)),
      est(10, A1, SHELF),
      est(11, A2, { x: -3, y: 4 }),
    ];
    const r = computeAisleCorrectness(e, model, {});
    expect(r.epochsWithTruth).toBe(12);
    expect(r.truthOutsideAisle).toBe(2);
    expect(r.all.epochs).toBe(10);
  });

  it("epochs without truth are ignored entirely", () => {
    const r = computeAisleCorrectness([est(0, A1, null), est(1, A1)], model, {});
    expect(r.epochsWithTruth).toBe(1);
    expect(r.all.epochs).toBe(1);
  });

  it("a non-finite estimate counts as undecided and does not throw", () => {
    const r = computeAisleCorrectness([est(0, { x: NaN, y: 5 }), est(1, { x: Infinity, y: -Infinity })], model, {});
    expect(r.all).toMatchObject({ epochs: 2, undecided: 2, correct: 0 });
  });

  it("no truth gives zero epochs and null shares", () => {
    const r = computeAisleCorrectness([est(0, A1, null)], model, {});
    expect(r.epochsWithTruth).toBe(0);
    expect(r.all).toMatchObject({ epochs: 0, correctShare: null, wrongShare: null, undecidedShare: null, failedShare: null, correctCI: null });
  });

  it("a layout without aisles gives zero epochs, null shares and the note", () => {
    const full = deriveAisleModel({ gridSize: { width: 4, height: 4 }, elements: [{ type: "shelf", x: 0, y: 0, width: 4, height: 4 }] });
    expect(full.aisles).toHaveLength(0);
    const r = computeAisleCorrectness([est(0, A1)], full, {});
    expect(r.all.epochs).toBe(0);
    expect(r.all.correctShare).toBeNull();
    expect(r.note).toContain("Layout enthält keine Gänge");
  });

  it("walking epochs are reported separately from holds", () => {
    // hold [0, 4]: 5 epochs, all wrong aisle; walking: 10 epochs, all correct
    const hold = Array.from({ length: 5 }, (_, i) => est(i, A2));
    const walk = Array.from({ length: 10 }, (_, i) => est(10 + i, A1));
    const r = computeAisleCorrectness([...hold, ...walk], model, { holds: [{ start: 0, end: 4, position: A1 }] });
    expect(r.walking.correctShare).toBe(1);
    expect(r.walking.epochs).toBe(10);
    expect(r.all.correctShare).toBeCloseTo(10 / 15, 12);
    expect(r.all.epochs).toBe(15);
  });

  it("without holds both figures are equal", () => {
    const e = [est(0, A1), est(1, A2), est(2, null)];
    const r = computeAisleCorrectness(e, model, {});
    expect(r.walking).toEqual(r.all);
  });

  it("30 epochs are exploratory, 100 are not", () => {
    const mk = (n: number) => Array.from({ length: n }, (_, i) => est(i, A1));
    expect(computeAisleCorrectness(mk(30), model, {}).exploratory).toBe(true);
    expect(computeAisleCorrectness(mk(99), model, {}).exploratory).toBe(true);
    expect(computeAisleCorrectness(mk(100), model, {}).exploratory).toBe(false);
    expect(computeAisleCorrectness(mk(30), model, { minEpochs: 20 }).exploratory).toBe(false);
  });

  it("the note names the origin of the truth and the Lab approximation, and no verdict", () => {
    const r = computeAisleCorrectness([est(0, A1)], model, { origin: "simulated" });
    expect(r.note).toContain("Lab-Näherung");
    expect(r.note).toContain("SIMULIERT");
    expect(r.note).not.toMatch(/bestanden|gut|schlecht|ok\b/i);
  });

  it("agrees with aisleShares of aisleMetrics.ts on the same labels (same partition definition)", () => {
    const cases: [typeof A1 | null, typeof A1][] = [
      [A1, A1], [A1, A2], [A1, SHELF], [A1, A1], [null, A1], [A2, A2], [A2, A1], [A2, SHELF], [A1, A1], [A2, A2], [A1, A1],
    ];
    const e = cases.map(([pos, truth], i) => est(i, pos, truth));
    // epochs for aisleShares built from the same labels
    const epochs: EpochRecord[] = e.map((x) => {
      const tl = aisleLabelAt(model, x.truth!.x, x.truth!.y);
      const el = x.position ? aisleLabelAt(model, x.position.x, x.position.y) : 0;
      const outcome: Outcome | null = tl === 0 ? null : !x.position ? "failed" : el === tl ? "correct" : el === 0 ? "undecided" : "wrong";
      return { t: x.t, truthCell: [0, 0], truthAisle: tl ? String(tl) : null, estAisle: el ? String(el) : null, outcome, error: null, truth: [x.truth!.x, x.truth!.y], estimate: null };
    });
    const ref = aisleShares(epochs);
    const r = computeAisleCorrectness(e, model, {}).all;
    expect(r.epochs).toBe(ref.epochs);
    expect(r.correctShare).toBeCloseTo(ref.correct!, 12);
    expect(r.wrongShare).toBeCloseTo(ref.wrong!, 12);
    expect(r.undecidedShare).toBeCloseTo(ref.undecided!, 12);
    expect(r.failedShare).toBeCloseTo(ref.failed!, 12);
  });

  it("does not read spread, confidence or aisle probability (positions only)", () => {
    const e = { ...est(0, A1), spread: 99, confidence: 0, aisleProb: 0 } as PositionEstimate;
    expect(computeAisleCorrectness([e], model, {}).all.correct).toBe(1);
  });
});

describe("aisleModelFromLayoutDocument", () => {
  it("accepts wrapped layout documents and gives the model of the unwrapped one", () => {
    const wrapped = aisleModelFromLayoutDocument({ layout: TWO_AISLES });
    const plain = aisleModelFromLayoutDocument(TWO_AISLES)!;
    expect(wrapped).not.toBeNull();
    expect(wrapped!.aisles).toEqual(plain.aisles);
    expect(Array.from(wrapped!.aisleIndex)).toEqual(Array.from(plain.aisleIndex));
    expect(wrapped!.aisles).toHaveLength(2);
  });
  it("returns null without a document and an empty model for an invalid one", () => {
    expect(aisleModelFromLayoutDocument(undefined)).toBeNull();
    expect(aisleModelFromLayoutDocument({ nonsense: 1 })!.aisles).toHaveLength(0);
  });
});
