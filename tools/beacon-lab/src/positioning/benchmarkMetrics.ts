import { aisleLabelAt, type SpatialAisleModel } from "../spatial/spatialModel";

/**
 * Benchmark metrics of one run (one recording, one strategy), ported from the authoritative definition
 * `tools/sim-lab/indooro_sim/bench/metrics.py` (design D4 of the benchmark harness) and checked against
 * `tools/sim-lab/benchmark/vectors/metrics/*.json` (`benchmarkMetrics.test.ts`). The Lab uses it to recompute the
 * figures of a kept run; it is not a second source of truth: when the definitions change, the vectors change first.
 *
 * Epoch grid: `t_k = tStart + k * period` for every integer k with `k * period >= warmupS`, up to the last truth time.
 * The estimate of an epoch is the latest tick at or before it (zero-order hold, causal). Truth is interpolated linearly.
 */
export interface MetricConfig {
  warmupS: number;
  epochPeriodS: number;
  freshnessSeconds: number;
  jumpSpeedMps: number;
  recoveryEpochs: number;
  recoveryRadiusM: number;
  jitterMinWindowS: number;
  jitterDropS: number;
  jitterMinEstimates: number;
  standingMoveM: number;
}

export const DEFAULT_METRIC_CONFIG: MetricConfig = {
  warmupS: 5,
  epochPeriodS: 1,
  freshnessSeconds: 2,
  jumpSpeedMps: 2,
  recoveryEpochs: 5,
  recoveryRadiusM: 3,
  jitterMinWindowS: 8,
  jitterDropS: 3,
  jitterMinEstimates: 5,
  standingMoveM: 0.01,
};

export interface Tick {
  t: number;
  x?: number | null;
  y?: number | null;
  valid?: boolean;
  spreadM?: number | null;
  confidence?: number | null;
  aisleId?: string | null;
  aisleProb?: number | null;
}

export type TruthPoint = [t: number, x: number, y: number];
export type Outcome = "correct" | "wrong" | "undecided" | "failed";

export interface EpochRecord {
  t: number;
  truthCell: [number, number];
  truthAisle: string | null;
  estAisle: string | null;
  outcome: Outcome | null;
  error: number | null;
  /** truth and estimate positions (metres) for the maps of wrong-aisle epochs */
  truth: [number, number];
  estimate: [number, number] | null;
}

export interface AisleBin {
  bin: number;
  low: number;
  n: number;
  observed: number;
  meanProbability: number;
}
export interface Calibration {
  aisleBins: AisleBin[];
  aisleN: number;
  aisleMissing: number;
  ece: number | null;
  coverage: { n: number; covered: number; observed: number | null; nominal: number | null; missing: number; byRadiusBin: { radiusLowM: number; n: number; covered: number }[] };
}

export interface RunMetricValues {
  epochs: number;
  failedEpochs: number;
  failureRate: number | null;
  errorMean: number | null;
  p50: number | null;
  p75: number | null;
  p90: number | null;
  p95: number | null;
  alongMean: number | null;
  alongP90: number | null;
  crossMean: number | null;
  crossP90: number | null;
  aisleEpochs: number;
  aisleCorrect: number | null;
  wrongAisle: number | null;
  aisleUndecided: number | null;
  aisleFailed: number | null;
  jumpPairs: number;
  jumpRate: number | null;
  jitterWindows: number;
  standingJitter: number | null;
  timeToFirstFix: number | null;
  noFix: boolean;
  recoveryTime: number | null;
  recovered: boolean | null;
  calibration: Calibration;
}

export interface RunMetrics {
  metrics: RunMetricValues;
  epochs: EpochRecord[];
  /** errors of the non-failed epochs (metres), for pooled percentiles */
  errors: number[];
}

/** Type 7 percentile (linear interpolation, the numpy default); null for no values. */
export function percentile7(values: readonly number[], q: number): number | null {
  if (values.length === 0) return null;
  const s = [...values].sort((a, b) => a - b);
  const pos = ((s.length - 1) * q) / 100;
  const lo = Math.floor(pos);
  const hi = Math.min(lo + 1, s.length - 1);
  return s[lo] + (s[hi] - s[lo]) * (pos - lo);
}

const mean = (v: readonly number[]): number | null => (v.length ? v.reduce((a, b) => a + b, 0) / v.length : null);

/** `numpy.interp` for increasing `xs`; values outside the range are clamped to the end points. */
function interp(t: number, xs: readonly number[], ys: readonly number[]): number {
  if (t <= xs[0]) return ys[0];
  if (t >= xs[xs.length - 1]) return ys[ys.length - 1];
  let lo = 0;
  let hi = xs.length - 1;
  while (hi - lo > 1) {
    const mid = (lo + hi) >> 1;
    if (xs[mid] <= t) lo = mid;
    else hi = mid;
  }
  if (xs[hi] === xs[lo]) return ys[hi];
  return ys[lo] + ((ys[hi] - ys[lo]) * (t - xs[lo])) / (xs[hi] - xs[lo]);
}

/** Index of the last element `<= v` (`bisect_right - 1`), -1 when none. */
function lastAtOrBefore(sorted: readonly number[], v: number): number {
  let lo = 0;
  let hi = sorted.length;
  while (lo < hi) {
    const mid = (lo + hi) >> 1;
    if (sorted[mid] <= v) lo = mid + 1;
    else hi = mid;
  }
  return lo - 1;
}

function heardFresh(heard: readonly number[] | null, t: number, freshness: number): boolean {
  if (heard === null) return true;
  const i = lastAtOrBefore(heard, t + 1e-9);
  return i >= 0 && t - heard[i] <= freshness + 1e-9;
}

function calibration(rows: [number, boolean][], coverage: [number, boolean][], missingAisle: number, missingSpread: number, nominal: number | null): Calibration {
  const bins: AisleBin[] = [];
  const nTotal = rows.length;
  let ece: number | null = null;
  if (nTotal) {
    ece = 0;
    for (let b = 0; b < 10; b++) {
      const sel = rows.filter(([p]) => Math.min(Math.floor(p * 10 + 1e-9), 9) === b);
      if (!sel.length) continue;
      const observed = sel.filter(([, ok]) => ok).length / sel.length;
      const meanP = sel.reduce((a, [p]) => a + p, 0) / sel.length;
      ece += (sel.length / nTotal) * Math.abs(observed - meanP);
      bins.push({ bin: b, low: b / 10, n: sel.length, observed, meanProbability: meanP });
    }
  }
  const byRadius = new Map<number, boolean[]>();
  for (const [radius, ok] of coverage) {
    const k = Math.floor(radius);
    byRadius.set(k, [...(byRadius.get(k) ?? []), ok]);
  }
  const covered = coverage.filter(([, ok]) => ok).length;
  return {
    aisleBins: bins,
    aisleN: nTotal,
    aisleMissing: missingAisle,
    ece,
    coverage: {
      n: coverage.length,
      covered,
      observed: coverage.length ? covered / coverage.length : null,
      nominal,
      missing: missingSpread,
      byRadiusBin: [...byRadius.entries()].sort((a, b) => a[0] - b[0]).map(([radiusLowM, v]) => ({ radiusLowM, n: v.length, covered: v.filter(Boolean).length })),
    },
  };
}

const hasPosition = (k: Tick): boolean => k.valid !== false && k.x !== null && k.x !== undefined && k.y !== null && k.y !== undefined;

export interface RunInput {
  model: SpatialAisleModel;
  truth: readonly TruthPoint[];
  ticks: readonly Tick[];
  /** sorted times of measurement lines; null: a beacon is always considered heard */
  heard: readonly number[] | null;
  config?: Partial<MetricConfig>;
  tStart?: number | null;
  /** absolute end of the scenario's outage window */
  eventEndS?: number | null;
  nominalCoverage?: number | null;
}

export function computeRunMetrics(input: RunInput): RunMetrics {
  const c: MetricConfig = { ...DEFAULT_METRIC_CONFIG, ...input.config };
  const { model } = input;
  const ticks = [...input.ticks].sort((a, b) => a.t - b.t);
  const heard = input.heard ? [...input.heard].sort((a, b) => a - b) : null;
  const tt = input.truth.map((p) => p[0]);
  const tx = input.truth.map((p) => p[1]);
  const ty = input.truth.map((p) => p[2]);
  const tStart = input.tStart ?? (heard && heard.length ? heard[0] : tt.length ? tt[0] : 0);
  const tickTimes = ticks.map((k) => k.t);
  const period = c.epochPeriodS;
  const aisleId = (label: number): string | null => (label ? model.aisles[label - 1].id : null);

  let ttff: number | null = null;
  for (const k of ticks) {
    if (hasPosition(k) && heardFresh(heard, k.t, c.freshnessSeconds)) {
      ttff = Math.max(0, k.t - tStart);
      break;
    }
  }

  const epochs: EpochRecord[] = [];
  const errors: number[] = [];
  const ests: ([number, number] | null)[] = [];
  const calRows: [number, boolean][] = [];
  const covRows: [number, boolean][] = [];
  let missingAisle = 0;
  let missingSpread = 0;
  const along: number[] = [];
  const cross: number[] = [];
  if (tt.length) {
    let k = Math.ceil(c.warmupS / period - 1e-9);
    for (;;) {
      const t = tStart + k * period;
      if (t > tt[tt.length - 1] + 1e-9) break;
      k++;
      if (t < tt[0] - 1e-9) continue;
      const gx = interp(t, tt, tx);
      const gy = interp(t, tt, ty);
      const idx = lastAtOrBefore(tickTimes, t + 1e-9);
      const tick = idx >= 0 ? ticks[idx] : null;
      const failed = tick === null || !hasPosition(tick) || !heardFresh(heard, t, c.freshnessSeconds);
      const tLabel = aisleLabelAt(model, gx, gy);
      const rec: EpochRecord = { t, truthCell: [Math.floor(gx), Math.floor(gy)], truthAisle: aisleId(tLabel), estAisle: null, outcome: null, error: null, truth: [gx, gy], estimate: null };
      if (failed) {
        ests.push(null);
        if (tLabel) rec.outcome = "failed";
      } else {
        const ex = Number(tick!.x);
        const ey = Number(tick!.y);
        ests.push([ex, ey]);
        const err = Math.hypot(ex - gx, ey - gy);
        errors.push(err);
        rec.error = err;
        rec.estimate = [ex, ey];
        const eLabel = aisleLabelAt(model, ex, ey);
        rec.estAisle = aisleId(eLabel);
        if (tLabel) {
          rec.outcome = eLabel === tLabel ? "correct" : eLabel ? "wrong" : "undecided";
          const axisY = model.aisles[tLabel - 1].orientation === "vertical"; // vertical aisle: along = y
          const dx = Math.abs(ex - gx);
          const dy = Math.abs(ey - gy);
          along.push(axisY ? dy : dx);
          cross.push(axisY ? dx : dy);
          if (tick!.aisleId !== null && tick!.aisleId !== undefined && tick!.aisleProb !== null && tick!.aisleProb !== undefined) {
            calRows.push([Number(tick!.aisleProb), tick!.aisleId === aisleId(tLabel)]);
          } else missingAisle++;
        }
        if (tick!.spreadM !== null && tick!.spreadM !== undefined) covRows.push([Number(tick!.spreadM), err <= Number(tick!.spreadM) + 1e-12]);
        else missingSpread++;
      }
      epochs.push(rec);
    }
  }

  const n = epochs.length;
  const failedN = epochs.filter((e) => e.error === null).length;
  const aisleEps = epochs.filter((e) => e.outcome !== null);
  const share = (cls: Outcome): number | null => (aisleEps.length ? aisleEps.filter((e) => e.outcome === cls).length / aisleEps.length : null);

  const valid = epochs.map((e, i) => ({ t: e.t, p: ests[i] })).filter((v): v is { t: number; p: [number, number] } => v.p !== null);
  const pairs = Math.max(0, valid.length - 1);
  let jumps = 0;
  for (let i = 1; i < valid.length; i++) {
    const a = valid[i - 1];
    const b = valid[i];
    if (Math.hypot(b.p[0] - a.p[0], b.p[1] - a.p[1]) > c.jumpSpeedMps * (b.t - a.t) + 1e-9) jumps++;
  }

  const windows: [number, number][] = [];
  let start = 0;
  for (let i = 1; i <= tt.length; i++) {
    if (i === tt.length || Math.hypot(tx[i] - tx[i - 1], ty[i] - ty[i - 1]) > c.standingMoveM) {
      if (i - 1 > start && tt[i - 1] - tt[start] >= c.jitterMinWindowS - 1e-9) windows.push([tt[start], tt[i - 1]]);
      start = i;
    }
  }
  const jitters: number[] = [];
  for (const [w0, w1] of windows) {
    const pts = epochs.map((e, i) => ({ e, p: ests[i] })).filter((v): v is { e: EpochRecord; p: [number, number] } => v.p !== null && w0 + c.jitterDropS - 1e-9 <= v.e.t && v.e.t <= w1 + 1e-9).map((v) => v.p);
    if (pts.length >= c.jitterMinEstimates) {
      const mx = pts.reduce((a, p) => a + p[0], 0) / pts.length;
      const my = pts.reduce((a, p) => a + p[1], 0) / pts.length;
      jitters.push(Math.sqrt(pts.reduce((a, p) => a + (p[0] - mx) ** 2 + (p[1] - my) ** 2, 0) / pts.length));
    }
  }

  let recoveryTime: number | null = null;
  let recovered: boolean | null = null;
  if (input.eventEndS !== null && input.eventEndS !== undefined) {
    const end = input.eventEndS;
    const ok: { t: number; good: boolean }[] = [];
    for (const e of epochs) {
      if (e.t < end - 1e-9) continue;
      let good: boolean;
      if (e.error === null) good = false;
      else if (e.truthAisle !== null) good = e.outcome === "correct";
      else good = e.error <= c.recoveryRadiusM;
      ok.push({ t: e.t, good });
    }
    const need = Math.trunc(c.recoveryEpochs);
    recovered = false;
    for (let i = 0; i + need <= ok.length; i++) {
      if (ok.slice(i, i + need).every((x) => x.good)) {
        recoveryTime = ok[i].t - end;
        recovered = true;
        break;
      }
    }
  }

  const metrics: RunMetricValues = {
    epochs: n,
    failedEpochs: failedN,
    failureRate: n ? failedN / n : null,
    errorMean: mean(errors),
    p50: percentile7(errors, 50),
    p75: percentile7(errors, 75),
    p90: percentile7(errors, 90),
    p95: percentile7(errors, 95),
    alongMean: mean(along),
    alongP90: percentile7(along, 90),
    crossMean: mean(cross),
    crossP90: percentile7(cross, 90),
    aisleEpochs: aisleEps.length,
    aisleCorrect: share("correct"),
    wrongAisle: share("wrong"),
    aisleUndecided: share("undecided"),
    aisleFailed: share("failed"),
    jumpPairs: pairs,
    jumpRate: pairs ? jumps / pairs : null,
    jitterWindows: jitters.length,
    standingJitter: mean(jitters),
    timeToFirstFix: ttff,
    noFix: ttff === null,
    recoveryTime,
    recovered,
    calibration: calibration(calRows, covRows, missingAisle, missingSpread, input.nominalCoverage ?? null),
  };
  return { metrics, epochs, errors };
}
