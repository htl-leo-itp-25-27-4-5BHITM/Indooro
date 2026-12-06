import type { EpochRecord } from "./benchmarkMetrics";

/**
 * Aisle view of one run: the confusion table of truth aisle by estimated aisle and the epochs with a wrong aisle.
 * The aisle labels of the epochs come from `benchmarkMetrics.ts`, which uses the aisle segmentation of
 * `src/spatial/spatialModel.ts` (the port of the shared spatial reference). This module has NO segmentation of its own.
 */
export const COLUMN_NONE = "__none__";
export const COLUMN_FAILED = "__failed__";

export interface ConfusionTable {
  /** truth aisle ids (rows), in order of first appearance */
  rows: string[];
  /** estimated aisle ids, then `COLUMN_NONE` (estimate outside every aisle = undecided) and `COLUMN_FAILED` (no estimate) */
  columns: string[];
  /** counts[row][column] */
  counts: Record<string, Record<string, number>>;
  /** epochs counted (epochs whose truth is in an aisle) */
  total: number;
}

export function buildConfusion(epochs: readonly EpochRecord[]): ConfusionTable {
  const rows: string[] = [];
  const estimated: string[] = [];
  const counts: Record<string, Record<string, number>> = {};
  let total = 0;
  for (const e of epochs) {
    if (e.outcome === null || e.truthAisle === null) continue;
    if (!rows.includes(e.truthAisle)) rows.push(e.truthAisle);
    const col = e.outcome === "failed" ? COLUMN_FAILED : (e.estAisle ?? COLUMN_NONE);
    if (col !== COLUMN_FAILED && col !== COLUMN_NONE && !estimated.includes(col)) estimated.push(col);
    counts[e.truthAisle] ??= {};
    counts[e.truthAisle][col] = (counts[e.truthAisle][col] ?? 0) + 1;
    total++;
  }
  const columns = [...estimated.sort(), COLUMN_NONE, COLUMN_FAILED];
  return { rows, columns, counts, total };
}

/** Epochs whose estimate lies in another aisle than the truth (outcome `wrong`), with both positions for a map. */
export function wrongAisleEpochs(epochs: readonly EpochRecord[]): EpochRecord[] {
  return epochs.filter((e) => e.outcome === "wrong");
}

export interface AisleShares {
  correct: number | null;
  wrong: number | null;
  undecided: number | null;
  failed: number | null;
  epochs: number;
}

/** The four partition shares of the aisle epochs, always together (they sum to 1). */
export function aisleShares(epochs: readonly EpochRecord[]): AisleShares {
  const eps = epochs.filter((e) => e.outcome !== null);
  const share = (c: string) => (eps.length ? eps.filter((e) => e.outcome === c).length / eps.length : null);
  return { correct: share("correct"), wrong: share("wrong"), undecided: share("undecided"), failed: share("failed"), epochs: eps.length };
}
