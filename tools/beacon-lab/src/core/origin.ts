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

/** Short German labels (badge, run lists, report tables). */
export const ORIGIN_TEXT: Record<DataOrigin, string> = {
  real: "ECHTDATEN",
  synthetic: "SYNTHETISCH",
  simulated: "SIMULIERT",
  external: "EXTERN",
  unknown: "UNBEKANNT",
};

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

/** " · SIMULIERT" and so on for run lists; empty for `real`. */
export function originSuffix(origin: DataOrigin): string {
  return origin === "real" ? "" : ` · ${ORIGIN_TEXT[origin]}`;
}
