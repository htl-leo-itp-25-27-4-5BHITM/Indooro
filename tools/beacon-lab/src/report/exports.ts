import { isMeasuredEvidence, isNotMeasurement, originLabel, runOriginLabel } from "../core/origin";
import type { EvaluationResult, MeasurementRun } from "../core/types";
import type { ReportInput } from "./reportModel";

/**
 * Machine-readable results: metadata, configuration and metrics of every evaluation.
 * Per-epoch estimates are omitted by default (can be large); pass `includeEstimates` to add them.
 */
/** Label that travels with every aisle figure (EP-87: the figure is a Lab approximation, never a measurement). */
const AISLE_LAB_LABEL = "Lab-Näherung";

/** Origin text of a result; the dataset of external data comes from its run. */
function resultOriginLabel(r: EvaluationResult, runs: readonly MeasurementRun[]): string {
  const run = runs.find((x) => x.id === r.runId);
  return run && run.origin === r.origin ? runOriginLabel(run) : originLabel(r.origin);
}

export function buildResultsJson(input: ReportInput, opts: { includeEstimates?: boolean; originLabels?: boolean } = {}): string {
  const { campaign, runs, results } = input;
  const payload = {
    format: "indooro-positioning-lab-results/1",
    tool: { name: "Indooro Positioning Lab", version: input.toolVersion, gitCommit: input.gitCommit ?? null },
    generatedAt: input.generatedAt,
    hasSyntheticData: runs.some((r) => isNotMeasurement(r.origin)) || results.some((r) => isNotMeasurement(r.origin)),
    campaign: {
      id: campaign.id,
      name: campaign.name,
      date: campaign.date,
      market: campaign.market,
      device: campaign.device,
      scale: campaign.floorPlan.scale,
      pathLoss: campaign.pathLoss,
      beacons: campaign.beacons.map((b) => ({ id: b.id, position: b.position, txPowerDbm: b.txPowerDbm ?? null, enabled: b.enabled })),
    },
    runs: runs.map((r) => ({
      id: r.id,
      name: r.name,
      kind: r.kind,
      role: r.role,
      origin: r.origin,
      ...(opts.originLabels ? { originLabel: runOriginLabel(r) } : {}),
      samples: r.samples.length,
      references: r.references.length,
      fileName: r.provenance.fileName,
      sha256: r.provenance.sha256,
      synthetic: r.provenance.synthetic ?? null,
      recordingOrigin: r.provenance.recordingOrigin ?? null,
      recordingSource: r.provenance.recordingSource ?? null,
      measuredEvidence: isMeasuredEvidence(r),
    })),
    results: results.map((r) => ({
      runId: r.runId,
      runName: r.runName,
      origin: r.origin,
      ...(opts.originLabels ? { originLabel: resultOriginLabel(r, runs) } : {}),
      configHash: r.configHash,
      config: r.config,
      options: r.options,
      metrics: r.metrics,
      dynamic: r.dynamic,
      warnings: r.warnings,
      ...(r.reference ? { reference: r.reference } : {}),
      ...(r.aisle ? { aisle: r.aisle } : {}),
      computedAt: r.computedAt,
      ...(opts.includeEstimates ? { estimates: r.estimates } : {}),
    })),
  };
  return JSON.stringify(payload, null, 2);
}

function csvCell(v: unknown): string {
  if (v === null || v === undefined) return "";
  const s = String(v);
  return /[",;\n\r]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
}

/** One row per evaluation with all error and dynamic metrics (RFC 4180, comma separated, '.' decimals). */
export function resultsToCsv(results: EvaluationResult[], runs?: readonly MeasurementRun[]): string {
  // `runs` given: add the column `origin_label` (origin text incl. dataset of external data); without it the format is unchanged (CLI)
  const withAisle = results.some((r) => r.aisle);
  const header = [
    "run", "origin", "algorithm", "unit", "epochs_with_truth", "valid", "failed", "failure_rate",
    "mean", "median", "rmse", "p90", "p95", "max", "within2", "within3", "within5",
    "pairs", "jumps", "jump_rate", "mean_step", "lag_sec", "stationary_precision", "stationary_bias", "config_hash",
    ...(runs ? ["origin_label"] : []),
    ...(withAisle ? ["aisle_correct_share", "aisle_epochs", "aisle_walking_correct_share", "aisle_label"] : []),
  ];
  const lines = [header.join(",")];
  // aisle columns exist only when at least one result has an aisle figure (no empty columns otherwise)
  for (const r of results) {
    const m = r.metrics;
    const d = r.dynamic;
    lines.push(
      [
        r.runName, r.origin, r.config.algorithm, m.unit, m.epochsWithTruth, m.validEstimates, m.failedEstimates, m.failureRate,
        m.mean, m.median, m.rmse, m.p90, m.p95, m.max, m.within2, m.within3, m.within5,
        d.pairs, d.jumps, d.jumpRate, d.meanStepDistance, d.lagSec, d.stationaryPrecision, d.stationaryBias, r.configHash, ...(runs ? [resultOriginLabel(r, runs)] : []),
        ...(withAisle ? [r.aisle?.all.correctShare ?? null, r.aisle?.all.epochs ?? null, r.aisle?.walking.correctShare ?? null, r.aisle ? `${runs ? resultOriginLabel(r, runs) : originLabel(r.origin)} \u00b7 ${AISLE_LAB_LABEL}` : null] : []),
      ]
        .map(csvCell)
        .join(","),
    );
  }
  return lines.join("\n") + "\n";
}
