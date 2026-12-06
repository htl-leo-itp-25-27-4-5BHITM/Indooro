import { originLabel } from "../../../core/origin";
import { computeRunMetrics, type RunMetrics, type Tick } from "../../../positioning/benchmarkMetrics";
import { deriveAisleModel, type SpatialAisleModel } from "../../../spatial/spatialModel";
import type { RecordingForRun } from "../../../data/recordingTruth";
import type { PositionComparison } from "../../../data/positionComparison";
import type { LinePoint, LineSeries } from "../../charts";

/** Pure data builders of the run page (design D10: charts are tested through these). */

/** Epoch times relative to the first epoch. */
function t0(c: PositionComparison): number {
  return c.epochTimes[0] ?? 0;
}

/**
 * Error over time per strategy in metres. A failure (no position) or an epoch without truth is a gap (`y: null`),
 * never a zero. Epochs are the file's epochs; nothing is resampled.
 */
export function buildErrorSeries(c: PositionComparison): LineSeries[] {
  const start = t0(c);
  return c.methods.map((m) => ({
    id: m.id,
    label: m.label,
    points: m.estimates.map((e): LinePoint => ({ x: e.t - start, y: e.errorUnits !== null && e.position && e.truth ? e.errorUnits : null })),
  }));
}

/** Number of epochs per strategy in which the strategy displayed nothing although truth exists (the gaps of the chart). */
export function countFailures(c: PositionComparison): Record<string, number> {
  const out: Record<string, number> = {};
  for (const m of c.methods) out[m.id] = m.estimates.filter((e) => e.truth !== null && e.position === null).length;
  return out;
}

/** Speed of the truth in m/s between consecutive epochs with truth (the "band" under the chart); null without two truths. */
export function buildTruthSpeed(c: PositionComparison): LinePoint[] {
  const start = t0(c);
  const ref = c.methods[0]?.estimates ?? [];
  const points: LinePoint[] = [];
  let prev: { t: number; x: number; y: number } | null = null;
  for (const e of ref) {
    if (!e.truth) {
      points.push({ x: e.t - start, y: null });
      prev = null;
      continue;
    }
    const speed = prev && e.t > prev.t ? Math.hypot(e.truth.x - prev.x, e.truth.y - prev.y) / (e.t - prev.t) : null;
    points.push({ x: e.t - start, y: speed });
    prev = { t: e.t, x: e.truth.x, y: e.truth.y };
  }
  return points;
}

export interface RunSummaryRow {
  id: string;
  label: string;
  epochsWithTruth: number;
  valid: number;
  failed: number;
  failureRate: number | null;
  median: number | null;
  p90: number | null;
  p95: number | null;
  jumpRate: number | null;
}

export function summarizeRun(c: PositionComparison): RunSummaryRow[] {
  return c.methods.map((m) => ({
    id: m.id,
    label: m.label,
    epochsWithTruth: m.metrics.epochsWithTruth,
    valid: m.metrics.validEstimates,
    failed: m.metrics.failedEstimates,
    failureRate: m.metrics.epochsWithTruth === 0 ? null : m.metrics.failureRate,
    median: m.metrics.median,
    p90: m.metrics.p90,
    p95: m.metrics.p95,
    jumpRate: m.dynamic.jumpRate,
  }));
}

/** Description of a recording's `source` block: scenario and seed (simulator) or dataset id, licence and citation. */
export function describeSource(source: Record<string, string | number> | null): { label: string; value: string }[] {
  if (!source) return [];
  const rows: { label: string; value: string }[] = [];
  const add = (label: string, key: string) => {
    if (source[key] !== undefined) rows.push({ label, value: String(source[key]) });
  };
  if (source.kind === "dataset") {
    add("Datensatz", "datasetId");
    add("Lizenz", "licence");
    add("Zitat", "citation");
    add("Konverter", "converter");
    add("DOI", "doi");
    add("URL", "url");
  } else {
    add("Quelle", "kind");
    add("Generator", "generator");
    add("Version", "version");
    add("Szenario", "scenarioId");
    add("Seed", "seed");
    add("Parameter-Hash", "parameterHash");
  }
  return rows;
}

export interface RunExportInput {
  fileName: string;
  comparison: PositionComparison;
  source: Record<string, string | number> | null;
  recordingName: string | null;
  recordingSha256: string | null;
}

/** JSON export of one inspected run: origin text, source, and the Lab's figures. All numbers carry the origin. */
export function buildRunJson(input: RunExportInput): string {
  const { comparison: c } = input;
  const dataset = c.dataOrigin === "external" && input.source && typeof input.source.datasetId === "string" ? input.source.datasetId : null;
  return JSON.stringify(
    {
      format: "indooro-lab-run-inspection/1",
      file: input.fileName,
      origin: c.dataOrigin,
      originLabel: originLabel(c.dataOrigin, dataset),
      source: input.source,
      recording: { name: input.recordingName ?? c.recordingName, sha256: input.recordingSha256 ?? c.recordingSha256 },
      summaryMismatches: c.summaryMismatches,
      strategies: summarizeRun(c).map((r) => ({ ...r, origin: c.dataOrigin })),
      warnings: c.warnings,
    },
    null,
    2,
  );
}

export function buildRunCsv(input: RunExportInput): string {
  const { comparison: c } = input;
  const dataset = c.dataOrigin === "external" && input.source && typeof input.source.datasetId === "string" ? input.source.datasetId : null;
  const head = ["strategy", "origin", "epochs_with_truth", "valid", "failed", "failure_rate", "median_m", "p90_m", "p95_m", "jump_rate", "source"];
  const cell = (v: unknown) => {
    const s = v === null || v === undefined ? "" : String(v);
    return /[",;\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
  };
  const source = describeSource(input.source)
    .map((r) => `${r.label}: ${r.value}`)
    .join(" | ");
  const rows = summarizeRun(c).map((r) =>
    [r.id, originLabel(c.dataOrigin, dataset), r.epochsWithTruth, r.valid, r.failed, r.failureRate, r.median, r.p90, r.p95, r.jumpRate, source].map(cell).join(","),
  );
  return [head.join(","), ...rows].join("\n") + "\n";
}

/* ---------------------------------------------------------------- aisle view */


export interface StrategyAisleRun {
  id: string;
  label: string;
  run: RunMetrics;
}

export interface AisleRunView {
  model: SpatialAisleModel;
  strategies: StrategyAisleRun[];
}

/**
 * The benchmark metrics of every strategy of a run, recomputed in the Lab from the comparison epochs (ticks), the truth and
 * heard times of the recording and the aisle model of the layout. Null without layout or continuous truth.
 */
export function buildAisleRunView(comparison: PositionComparison, recording: RecordingForRun | null, layout: unknown | null): AisleRunView | null {
  if (!layout || !recording) return null;
  const truth = recording.truth.filter((p) => p.continuous).map((p) => [p.t, p.x, p.y] as [number, number, number]);
  if (truth.length === 0) return null;
  const model = deriveAisleModel(layout);
  const strategies = comparison.methods.map((m) => {
    const ticks: Tick[] = m.details.map((d) => ({ t: d.t, x: d.position?.x ?? null, y: d.position?.y ?? null, valid: d.position !== null, spreadM: d.spreadM, aisleId: d.aisleId, aisleProb: d.aisleProbability }));
    return { id: m.id, label: m.label, run: computeRunMetrics({ model, truth, ticks, heard: recording.heard.length ? recording.heard : null, tStart: recording.heard[0] ?? null }) };
  });
  return { model, strategies };
}
