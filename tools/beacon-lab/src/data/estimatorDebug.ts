import type { DataIssue } from "../core/types";

/**
 * Consumer side of `indooro-estimator-debug/1` (JSON Lines, provisional contract owned by the producer change):
 *
 *   {"type":"header","schema":"indooro-estimator-debug/1","strategy":"gridBayes","cellSizeM":1,"recordingSha256":"..."}
 *   {"type":"belief","t":12.0,"cells":[[x,y,p],...],"aisles":[[id,p],...],"offsetDb":-3.0}
 *
 * `cells` holds the top cells covering at least 95 percent of the mass. The producer is out of scope (open question);
 * this parser and the sample fix the contract on the consumer side.
 */
export const ESTIMATOR_DEBUG_SCHEMA = "indooro-estimator-debug/1";
/** Minimum probability mass the cells of one epoch must cover. */
export const MIN_CELL_MASS = 0.95;
const MASS_TOLERANCE = 1e-6;

export interface BeliefEpoch {
  t: number;
  /** [x, y, probability] of cell centres in layout units */
  cells: [number, number, number][];
  aisles: [string, number][];
  offsetDb: number | null;
}

export interface EstimatorDebugStream {
  strategy: string;
  cellSizeM: number;
  recordingSha256: string;
  epochs: BeliefEpoch[];
}

export interface EstimatorDebugImport {
  ok: boolean;
  stream?: EstimatorDebugStream;
  issues: DataIssue[];
}

const isObj = (v: unknown): v is Record<string, unknown> => typeof v === "object" && v !== null && !Array.isArray(v);
const num = (v: unknown): v is number => typeof v === "number" && Number.isFinite(v);

export function parseEstimatorDebug(text: string): EstimatorDebugImport {
  const issues: DataIssue[] = [];
  const fail = (code: string, message: string): EstimatorDebugImport => ({ ok: false, issues: [...issues, { severity: "error", code, message }] });
  const lines = text.split("\n").filter((l) => l.trim() !== "");
  if (lines.length === 0) return fail("debug-empty", "Die Debug-Datei ist leer.");
  let header: unknown;
  try {
    header = JSON.parse(lines[0]);
  } catch {
    return fail("debug-header", "Die erste Zeile der Debug-Datei ist kein gültiges JSON.");
  }
  if (!isObj(header) || header.type !== "header" || header.schema !== ESTIMATOR_DEBUG_SCHEMA) {
    return fail("debug-schema", `Erwartet wird eine Kopfzeile mit dem Schema „${ESTIMATOR_DEBUG_SCHEMA}“.`);
  }
  if (typeof header.strategy !== "string" || !num(header.cellSizeM) || header.cellSizeM <= 0 || typeof header.recordingSha256 !== "string" || !/^[0-9a-f]{64}$/.test(header.recordingSha256)) {
    return fail("debug-header", "Die Kopfzeile braucht „strategy“, „cellSizeM“ (> 0) und „recordingSha256“ (64 Hex-Zeichen).");
  }
  const epochs: BeliefEpoch[] = [];
  const bad: number[] = [];
  const lowMass: number[] = [];
  lines.slice(1).forEach((line, i) => {
    const row = i + 2;
    let doc: unknown;
    try {
      doc = JSON.parse(line);
    } catch {
      bad.push(row);
      return;
    }
    if (!isObj(doc) || doc.type !== "belief" || !num(doc.t) || !Array.isArray(doc.cells) || !Array.isArray(doc.aisles)) {
      bad.push(row);
      return;
    }
    const cells = doc.cells.filter((c): c is [number, number, number] => Array.isArray(c) && c.length === 3 && c.every(num) && c[2] >= 0 && c[2] <= 1);
    const aisles = doc.aisles.filter((a): a is [string, number] => Array.isArray(a) && a.length === 2 && typeof a[0] === "string" && num(a[1]) && a[1] >= 0 && a[1] <= 1);
    if (cells.length !== doc.cells.length || aisles.length !== doc.aisles.length) {
      bad.push(row);
      return;
    }
    const mass = cells.reduce((s, c) => s + c[2], 0);
    const aisleMass = aisles.reduce((s, a) => s + a[1], 0);
    if (mass > 1 + MASS_TOLERANCE || aisleMass > 1 + MASS_TOLERANCE) {
      bad.push(row);
      return;
    }
    if (mass < MIN_CELL_MASS - MASS_TOLERANCE) lowMass.push(row);
    epochs.push({ t: doc.t, cells, aisles, offsetDb: num(doc.offsetDb) ? doc.offsetDb : null });
  });
  if (bad.length > 0) {
    issues.push({ severity: "warning", code: "debug-line-invalid", message: `${bad.length} Zeilen der Debug-Datei sind ungültig (kein „belief“, falsche Felder oder Wahrscheinlichkeiten über 1) und wurden verworfen.`, rows: bad.slice(0, 5), count: bad.length });
  }
  if (lowMass.length > 0) {
    issues.push({ severity: "warning", code: "debug-mass-low", message: `${lowMass.length} Epochen decken weniger als ${MIN_CELL_MASS * 100} % der Wahrscheinlichkeit durch ihre Zellen ab.`, rows: lowMass.slice(0, 5), count: lowMass.length });
  }
  if (epochs.length === 0) return fail("debug-no-epochs", "Die Debug-Datei enthält keine gültige Belief-Epoche.");
  epochs.sort((a, b) => a.t - b.t);
  return { ok: true, issues, stream: { strategy: header.strategy, cellSizeM: header.cellSizeM, recordingSha256: header.recordingSha256, epochs } };
}

/** The belief epoch active at replay time `t`: the latest epoch at or before `t` (zero-order hold), null before the first. */
export function beliefAt(stream: EstimatorDebugStream, t: number): BeliefEpoch | null {
  let found: BeliefEpoch | null = null;
  for (const e of stream.epochs) {
    if (e.t <= t + 1e-9) found = e;
    else break;
  }
  return found;
}
