import type { AisleCorrectness, AisleShares4, Campaign, DataOrigin, PositionEstimate } from "../core/types";
import { ORIGIN_PRESENTATION } from "../core/origin";
import { DEFAULT_AISLE_PARAMS, aisleLabelAt, deriveAisleModel, type SpatialAisleModel } from "../spatial/spatialModel";
import type { Hold } from "./reference";
import { wilsonInterval } from "./uncertainty";
import { unwrapLayoutDocument } from "../data/layout";

/**
 * Aisle correctness of one evaluation ("Gang korrekt"), a function of two positions only: the aisle of the truth
 * position and the aisle of the estimated position, both looked up in the shared spatial model.
 *
 * The partition is the one of `benchmarkMetrics.ts` / `tools/sim-lab/indooro_sim/bench/metrics.py`: for an epoch
 * whose truth lies in an aisle, `correct` = estimate in the same aisle, `wrong` = estimate in another aisle,
 * `undecided` = estimate outside every aisle, `failed` = no estimate. This module contains NO aisle segmentation.
 * It reads no published uncertainty figure of an estimator and sets no threshold.
 */

/** Fewer epochs in aisles than this are flagged exploratory (same constant as `MIN_EPOCHS_FOR_CONFIDENCE` of pipeline.ts). */
export const DEFAULT_MIN_AISLE_EPOCHS = 100;

export interface AisleCorrectnessOptions {
  /** marker holds of the run; epochs inside them are excluded from the `walking` figure */
  holds?: readonly Hold[];
  minEpochs?: number;
  origin?: DataOrigin;
}

interface Counts {
  correct: number;
  wrong: number;
  undecided: number;
  failed: number;
}

const emptyCounts = (): Counts => ({ correct: 0, wrong: 0, undecided: 0, failed: 0 });

function toShares(c: Counts): AisleShares4 {
  const epochs = c.correct + c.wrong + c.undecided + c.failed;
  const share = (n: number) => (epochs > 0 ? n / epochs : null);
  const ci = wilsonInterval(c.correct, epochs);
  return {
    epochs,
    ...c,
    correctShare: share(c.correct),
    wrongShare: share(c.wrong),
    undecidedShare: share(c.undecided),
    failedShare: share(c.failed),
    correctCI: ci ? { low: ci.lo, high: ci.hi } : null,
  };
}

/** Aisle label of a point; a non-finite coordinate is in no aisle (0). */
function labelOf(model: SpatialAisleModel, x: number, y: number): number {
  if (!Number.isFinite(x) || !Number.isFinite(y)) return 0;
  return aisleLabelAt(model, x, y);
}

export function computeAisleCorrectness(
  estimates: readonly PositionEstimate[],
  model: SpatialAisleModel,
  options: AisleCorrectnessOptions = {},
): AisleCorrectness {
  const holds = options.holds ?? [];
  const all = emptyCounts();
  const walking = emptyCounts();
  let epochsWithTruth = 0;
  let truthOutsideAisle = 0;

  for (const e of estimates) {
    if (!e.truth) continue;
    epochsWithTruth++;
    const truthLabel = labelOf(model, e.truth.x, e.truth.y);
    if (truthLabel === 0) {
      truthOutsideAisle++;
      continue;
    }
    let outcome: keyof Counts;
    if (!e.position) outcome = "failed";
    else {
      // aisleLabelAt does NOT return 0 for NaN (the grid bounds test is false, the index is undefined), so guard here
      const estLabel = labelOf(model, e.position.x, e.position.y);
      outcome = estLabel === truthLabel ? "correct" : estLabel === 0 ? "undecided" : "wrong";
    }
    all[outcome]++;
    if (!holds.some((h) => e.t >= h.start && e.t <= h.end)) walking[outcome]++;
  }

  const allShares = toShares(all);
  const minEpochs = options.minEpochs ?? DEFAULT_MIN_AISLE_EPOCHS;
  const originText = options.origin ? ORIGIN_PRESENTATION[options.origin].label : "unbekannt";
  const parts = [
    `Lab-Näherung: Gang-Auswertung auf der Zellen-Gitter-Segmentierung des Layouts (Einheit: Zellen), Wahrheit: ${originText}.`,
    "Nur Positionen (Wahrheit und Schätzung), keine Streuung, keine Gangwahrscheinlichkeit; keine Schwelle, kein Urteil.",
  ];
  if (model.aisles.length === 0) parts.unshift("Layout enthält keine Gänge.");
  return {
    model: { aisleCount: model.aisles.length, cols: model.grid.cols, rows: model.grid.rows, aisleReach: DEFAULT_AISLE_PARAMS.aisleReach },
    unit: "cells",
    epochsWithTruth,
    truthOutsideAisle,
    all: allShares,
    walking: toShares(walking),
    exploratory: allShares.epochs < minEpochs,
    note: parts.join(" "),
  };
}

/** Aisle model of a campaign's layout document (also the `{layout: ...}` wrapper); null when it has no document. */
export function aisleModelFromLayoutDocument(doc: unknown): SpatialAisleModel | null {
  if (doc === undefined || doc === null) return null;
  return deriveAisleModel(unwrapLayoutDocument(doc));
}

const modelCache = new WeakMap<object, SpatialAisleModel>();

/** Aisle model of a campaign (cached per layout document object); null when the campaign has no layout document. */
export function aisleModelForCampaign(campaign: Pick<Campaign, "layoutDocument">): SpatialAisleModel | null {
  const doc = campaign.layoutDocument;
  if (doc === undefined || doc === null) return null;
  if (typeof doc !== "object") return aisleModelFromLayoutDocument(doc);
  let m = modelCache.get(doc);
  if (!m) {
    m = aisleModelFromLayoutDocument(doc)!;
    modelCache.set(doc, m);
  }
  return m;
}
