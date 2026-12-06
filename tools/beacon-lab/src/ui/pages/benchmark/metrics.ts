import type { BenchmarkCell, BenchmarkStat, BenchmarkStatMap } from "../../../data/benchmarkResult";

/** Metrics of the benchmark result that the comparison shows (the gated ones first; all four aisle shares together). */
export interface MetricDef {
  key: string;
  label: string;
  /** share (0..1, shown as percent), metres or seconds */
  unit: "share" | "m" | "s";
  /** true: a smaller value is better; false: a larger one */
  lowerIsBetter: boolean;
  /** part of the regression gate of the benchmark */
  gated: boolean;
}

export const AISLE_SHARES: MetricDef[] = [
  { key: "aisleCorrect", label: "Gang korrekt", unit: "share", lowerIsBetter: false, gated: true },
  { key: "wrongAisle", label: "Falscher Gang", unit: "share", lowerIsBetter: true, gated: true },
  { key: "aisleUndecided", label: "Unentschieden", unit: "share", lowerIsBetter: true, gated: false },
  { key: "aisleFailed", label: "Ausgefallen", unit: "share", lowerIsBetter: true, gated: false },
];

export const OTHER_METRICS: MetricDef[] = [
  { key: "failureRate", label: "Ausfallrate", unit: "share", lowerIsBetter: true, gated: true },
  { key: "jumpRate", label: "Sprungrate", unit: "share", lowerIsBetter: true, gated: true },
  { key: "p50", label: "P50", unit: "m", lowerIsBetter: true, gated: false },
  { key: "p90", label: "P90", unit: "m", lowerIsBetter: true, gated: true },
  { key: "p95", label: "P95", unit: "m", lowerIsBetter: true, gated: true },
  { key: "standingJitter", label: "Stillstands-Jitter", unit: "m", lowerIsBetter: true, gated: true },
  { key: "timeToFirstFix", label: "Zeit bis zur ersten Position", unit: "s", lowerIsBetter: true, gated: true },
  { key: "recoveryTime", label: "Erholzeit", unit: "s", lowerIsBetter: true, gated: true },
];

export const GATED_METRICS: MetricDef[] = [...AISLE_SHARES, ...OTHER_METRICS].filter((m) => m.gated);
export const ALL_METRICS: MetricDef[] = [...AISLE_SHARES, ...OTHER_METRICS];

const nf = (digits: number) => new Intl.NumberFormat("de-DE", { minimumFractionDigits: digits, maximumFractionDigits: digits });
const SHARE = nf(1);
const METRES = nf(2);

export function formatValue(value: number | null | undefined, unit: MetricDef["unit"]): string {
  if (value === null || value === undefined) return "–";
  if (unit === "share") return `${SHARE.format(value * 100)} %`;
  return `${METRES.format(value)} ${unit}`;
}

/** "63,0 % [50,0 – 80,0 %] n = 10"; "–" for a statistic without a value. The numbers are the file's. */
export function formatStat(stat: BenchmarkStat | undefined, unit: MetricDef["unit"]): string {
  if (!stat) return "–";
  const [lo, hi] = stat.ci95;
  const interval = lo === null || hi === null ? "" : ` [${formatValue(lo, unit).replace(/ (%|m|s)$/, "")} – ${formatValue(hi, unit)}]`;
  return `${formatValue(stat.value, unit)}${interval} · n = ${stat.n}`;
}

/** Signed difference text for paired comparisons ("+0,40 m"). */
export function formatSigned(stat: BenchmarkStat | undefined, unit: MetricDef["unit"]): string {
  if (!stat || stat.value === null) return "–";
  const sign = stat.value > 0 ? "+" : "";
  const [lo, hi] = stat.ci95;
  const base = unit === "share" ? `${sign}${SHARE.format(stat.value * 100)} Prozentpunkte` : `${sign}${METRES.format(stat.value)} ${unit}`;
  const interval = lo === null || hi === null ? "" : ` [${unit === "share" ? SHARE.format(lo * 100) : METRES.format(lo)} – ${unit === "share" ? SHARE.format(hi * 100) : METRES.format(hi)}]`;
  return `${base}${interval} · n = ${stat.n}`;
}

/**
 * Every strategy of a benchmark result runs in the real Swift pipeline (`indooro-replay`): "iOS-Kern (Swift)". Ids of
 * the Lab's own algorithms collide by name ("trilateration"), so a Lab approximation is never recognised by its id; a
 * result that wants one must mark it with the prefix `lab:`.
 */
export function strategyDisplay(id: string): string {
  return id.startsWith("lab:") ? `Lab-Näherung: ${id.slice(4)}` : `iOS-Kern (Swift): ${id}`;
}

export const ROLE_CALLOUT = "Lab-Algorithmen sind Näherungen und nicht Grundlage von Entscheidungen; Entscheidungen beruhen auf dem Benchmark.";

/** The worse of two statistics of one metric (by the metric's direction); null when neither has a value. */
export function worseStat(a: BenchmarkStat | undefined, b: BenchmarkStat | undefined, lowerIsBetter: boolean): BenchmarkStat | undefined {
  if (!a || a.value === null) return b && b.value !== null ? b : a ?? b;
  if (!b || b.value === null) return a;
  return lowerIsBetter ? (b.value > a.value ? b : a) : b.value < a.value ? b : a;
}

export function statOf(map: BenchmarkStatMap | undefined, key: string): BenchmarkStat | undefined {
  return map?.[key];
}

/** Summed calibration counts of the runs of one cell (counts only; ratios come from the file's statistics). */
export interface CalibrationCounts {
  aisleN: number;
  aisleMissing: number;
  coverageN: number;
  coverageCovered: number;
  coverageMissing: number;
  nominal: number | null;
  reliability: { bin: number; low: number; n: number; observed: number; meanProbability: number }[];
}

export function calibrationOf(cell: BenchmarkCell): CalibrationCounts {
  const out: CalibrationCounts = { aisleN: 0, aisleMissing: 0, coverageN: 0, coverageCovered: 0, coverageMissing: 0, nominal: null, reliability: [] };
  const bins = new Map<number, { n: number; hits: number; psum: number }>();
  for (const run of cell.runs) {
    const cal = run.metrics.calibration as Record<string, unknown> | undefined;
    if (!cal || typeof cal !== "object") continue;
    out.aisleN += typeof cal.aisleN === "number" ? cal.aisleN : 0;
    out.aisleMissing += typeof cal.aisleMissing === "number" ? cal.aisleMissing : 0;
    const cov = cal.coverage as Record<string, unknown> | undefined;
    if (cov) {
      out.coverageN += typeof cov.n === "number" ? cov.n : 0;
      out.coverageCovered += typeof cov.covered === "number" ? cov.covered : 0;
      out.coverageMissing += typeof cov.missing === "number" ? cov.missing : 0;
      if (typeof cov.nominal === "number") out.nominal = cov.nominal;
    }
    if (Array.isArray(cal.aisleBins)) {
      for (const b of cal.aisleBins as Record<string, unknown>[]) {
        if (typeof b.bin !== "number" || typeof b.n !== "number" || typeof b.observed !== "number" || typeof b.meanProbability !== "number") continue;
        const acc = bins.get(b.bin) ?? { n: 0, hits: 0, psum: 0 };
        acc.n += b.n;
        acc.hits += b.observed * b.n;
        acc.psum += b.meanProbability * b.n;
        bins.set(b.bin, acc);
      }
    }
  }
  out.reliability = [...bins.entries()]
    .sort((x, y) => x[0] - y[0])
    .map(([bin, a]) => ({ bin, low: bin / 10, n: a.n, observed: a.hits / a.n, meanProbability: a.psum / a.n }));
  return out;
}
