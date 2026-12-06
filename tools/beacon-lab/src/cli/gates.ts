/** Quality gates of the headless CLI. Pure. A missing value never passes. */
import type { ErrorMetrics } from "../core/types";

export type GateMetric = "median" | "p90" | "failureRate" | "within3" | "epochsWithTruth";

export interface GateSpec {
  metric: GateMetric;
  op: "<=" | ">=";
  limit: number;
}

export interface GateResult extends GateSpec {
  /** unit of limit and value: metrics.unit (LE or m) for distances, "fraction" for shares, "epochs" for counts */
  unit: string;
  /** observed value; null when missing */
  value: number | null;
  passed: boolean;
}

export interface GateOutcome {
  evaluated: GateResult[];
  passed: boolean;
}

function unitOf(metric: GateMetric, metrics: ErrorMetrics): string {
  if (metric === "median" || metric === "p90") return metrics.unit;
  if (metric === "epochsWithTruth") return "epochs";
  return "fraction";
}

/** Evaluates every spec (no short-circuit). Does not touch the metrics. */
export function evaluateGates(metrics: ErrorMetrics, specs: GateSpec[]): GateOutcome {
  const evaluated = specs.map((spec): GateResult => {
    const raw = (metrics as unknown as Record<string, unknown>)[spec.metric];
    // Without any epoch that has a reference there is no meaningful rate: a share of 0 / 0 must not pass.
    const rateWithoutBase = (spec.metric === "failureRate" || spec.metric === "within3") && metrics.epochsWithTruth === 0;
    const value = typeof raw === "number" && Number.isFinite(raw) && !rateWithoutBase ? raw : null;
    const passed = value !== null && (spec.op === "<=" ? value <= spec.limit : value >= spec.limit);
    return { ...spec, unit: unitOf(spec.metric, metrics), value, passed };
  });
  return { evaluated, passed: evaluated.every((g) => g.passed) };
}
