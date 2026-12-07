import type { DataOrigin, MeasurementRun } from "./types";

/**
 * Data origin rules of the Lab (recording/README.md, "Origin resolution").
 *
 * - `real` is the stored value for data measured with real devices. For an Indooro recording it is only suggested when the
 *   session line explicitly declares origin `measured`.
 * - `synthetic` (generated in the Lab), `simulated` (external generator) and `external` (third-party dataset) are never
 *   measurements.
 * - `unknown` (no explicit declaration) is shown as such and never counts as measured evidence.
 */

/**
 * Every value of `DataOrigin`, in a stable order. The explicit tuple (with `satisfies`) makes a missing value a compile error.
 * Used by the bundle parser, CSV/JSON import and the CLI (`--origin`).
 */
export const DATA_ORIGINS = ["real", "synthetic", "simulated", "external", "unknown"] as const satisfies readonly DataOrigin[];
// compile-time exhaustiveness: every DataOrigin must be listed
const _exhaustive: DataOrigin extends (typeof DATA_ORIGINS)[number] ? true : never = true;
void _exhaustive;

export function isDataOrigin(v: unknown): v is DataOrigin {
  return typeof v === "string" && (DATA_ORIGINS as readonly string[]).includes(v);
}

/** How one origin is presented (design D1). The single source of origin text for badges, bars, tables, reports and exports. */
export interface OriginPresentation {
  /** short label of badges, run lists and table cells */
  label: string;
  /** longer explanation (tooltip, bar) */
  title: string;
  /** `measured` = team measurement; `notMeasured` = never a measurement (warning style) */
  tone: "measured" | "notMeasured";
}

/** Exhaustive over `DataOrigin`: adding an origin without a row is a compile error. */
export const ORIGIN_PRESENTATION: Record<DataOrigin, OriginPresentation> = {
  real: { label: "GEMESSEN", title: "Im Feld erfasste Messdaten", tone: "measured" },
  synthetic: { label: "SYNTHETISCH", title: "Im Lab erzeugte Daten – keine Messergebnisse", tone: "notMeasured" },
  simulated: { label: "SIMULIERT", title: "Daten eines Simulators – nicht von echten Messungen", tone: "notMeasured" },
  external: { label: "EXTERN", title: "Daten eines Fremddatensatzes – nicht von eigenen Messungen", tone: "notMeasured" },
  unknown: { label: "HERKUNFT UNBEKANNT, keine Messung", title: "Herkunft nicht erklärt – kein Messnachweis", tone: "notMeasured" },
};

/** Label of an origin; `external` carries the dataset id when known ("EXTERN: uji-ble-db"). */
export function originLabel(origin: DataOrigin, dataset?: string | null): string {
  const base = ORIGIN_PRESENTATION[origin].label;
  return origin === "external" && dataset ? `${base}: ${dataset}` : base;
}

/** Short German labels (badge, run lists, report tables), derived from the table above. */
export const ORIGIN_TEXT: Record<DataOrigin, string> = {
  real: ORIGIN_PRESENTATION.real.label,
  synthetic: ORIGIN_PRESENTATION.synthetic.label,
  simulated: ORIGIN_PRESENTATION.simulated.label,
  external: ORIGIN_PRESENTATION.external.label,
  unknown: ORIGIN_PRESENTATION.unknown.label,
};

/** Dataset id of an external run (from the `source` block of a `/3` recording), else null. */
export function datasetOf(run: Pick<MeasurementRun, "origin" | "provenance">): string | null {
  const id = run.provenance.recordingSource?.datasetId;
  return run.origin === "external" && typeof id === "string" && id !== "" ? id : null;
}

/** Label of a run's origin including the dataset of external data. */
export function runOriginLabel(run: Pick<MeasurementRun, "origin" | "provenance">): string {
  return originLabel(run.origin, datasetOf(run));
}

/** Origins whose numbers are not a measurement taken by the team (the synthetic notice applies). */
export function isNotMeasurement(origin: DataOrigin | undefined): boolean {
  return origin === "synthetic" || origin === "simulated" || origin === "external";
}

/**
 * Measured recording evidence: stored origin `real` AND, for an Indooro recording, the explicit declaration `measured`
 * in the session line. A stored label alone (legacy runs, a label chosen in the import form) is not enough for a
 * recording; CSV and JSON imports have no declaration to check and keep their user-chosen label.
 */
export function isMeasuredEvidence(run: Pick<MeasurementRun, "origin" | "provenance">): boolean {
  if (run.origin !== "real") return false;
  if (run.provenance.format !== "indooro-jsonl") return true;
  return run.provenance.recordingOrigin === "measured";
}

/** The origin a page header shows for several runs: the first non-real one by priority, else `real`. */
export function aggregateOrigin(origins: readonly (DataOrigin | undefined)[]): DataOrigin {
  for (const candidate of ["synthetic", "simulated", "external", "unknown"] as const) {
    if (origins.includes(candidate)) return candidate;
  }
  return "real";
}

/** " · SIMULIERT" and so on for run lists; empty for `real` (measured). */
export function originSuffix(origin: DataOrigin, dataset?: string | null): string {
  return origin === "real" ? "" : ` · ${originLabel(origin, dataset)}`;
}
