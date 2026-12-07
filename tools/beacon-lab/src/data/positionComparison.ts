import type { DataIssue, DataOrigin, DynamicMetrics, ErrorMetrics, MapScale, Point, PositionEstimate } from "../core/types";
import { computeDynamicMetrics, computeErrorMetrics } from "../positioning/metrics";

/**
 * Import of `indooro-position-comparison/1` (two methods, the former Swift tool `compare-positioning`) and
 * `indooro-position-comparison/2` (any number of strategies, written by `indooro-replay`: per epoch `truth` (or null) and
 * `estimates[<strategyId>]` with `position`, `raw`, `confidence`, `beacons`, `trusted`, `spreadMeters`, `aisleID`,
 * `aisleProbability`). The file already holds finished positions, so no algorithm runs here. Every method becomes a
 * list of `PositionEstimate`, and the Lab's own metric functions (`computeErrorMetrics`, `computeDynamicMetrics`)
 * give the figures. They are checked against the summary the Swift tool wrote (`summaryMismatches`), so the two
 * implementations of the metric definitions in `docs/METRICS.md` cannot drift apart unnoticed.
 *
 * Units: the file is in metres (1 layout cell = 1 m, `MEASUREMENT_PROTOCOL.md`), so the scale counts as confirmed.
 */
export const POSITION_COMPARISON_SCHEMA = "indooro-position-comparison/1";
export const POSITION_COMPARISON_SCHEMA_V2 = "indooro-position-comparison/2";

export const POSITION_COMPARISON_SCALE: MapScale = {
  metersPerUnit: 1,
  confirmed: true,
  note: "1 Rasterzelle = 1 m (MEASUREMENT_PROTOCOL.md); Positionen der Datei sind in Metern.",
};

/** Per-epoch extras of a `/2` strategy that `PositionEstimate` does not carry. All optional fields are null when absent. */
export interface ComparisonEpochDetail {
  t: number;
  position: Point | null;
  spreadM: number | null;
  confidence: number | null;
  aisleId: string | null;
  aisleProbability: number | null;
  /** the strategy's own validity flag (`trusted`), null in `/1` files without it */
  trusted: boolean | null;
}

export interface ComparisonMethod {
  id: string;
  label: string;
  /** one entry per kept epoch, same order as `estimates` */
  details: ComparisonEpochDetail[];
  /** One estimate per epoch, `position: null` = the pipeline displayed nothing (an outage when truth exists). */
  estimates: PositionEstimate[];
  metrics: ErrorMetrics;
  dynamic: DynamicMetrics;
  /** Figures written by the Swift tool for this method (verbatim), if present. */
  toolSummary: Record<string, number | null> | null;
}

export interface PositionComparison {
  schemaVersion: 1 | 2;
  /** origin as written in the file (`/1`: synthetic or field; `/2`: measured, simulated, external or unknown) */
  origin: "synthetic" | "field" | "measured" | "simulated" | "external" | "unknown";
  /** the Lab's origin value; a `/1` field file declares nothing and counts as `unknown`, never as measured */
  dataOrigin: DataOrigin;
  /** true when at least one epoch carries a truth position */
  hasTruth: boolean;
  /** layout name written by the tool */
  layoutName: string | null;
  /** epoch times in order, one per kept epoch */
  epochTimes: number[];
  recordingName: string;
  recordingSha256: string | null;
  session: { role: string | null; scenario: string | null; deviceModel: string | null } | null;
  epochCount: number;
  methods: ComparisonMethod[];
  /** Limits written by the tool (e.g. SYNTHETIC, shared pipeline core). Always show them next to the numbers. */
  warnings: string[];
  /** Differences between the Lab's figures and the tool's summary; empty when both agree. */
  summaryMismatches: string[];
}

export interface PositionComparisonImport {
  ok: boolean;
  comparison?: PositionComparison;
  issues: DataIssue[];
}

function isObject(v: unknown): v is Record<string, unknown> {
  return typeof v === "object" && v !== null && !Array.isArray(v);
}

function readPoint(v: unknown): Point | null | undefined {
  if (v === null) return null;
  if (!isObject(v) || typeof v.x !== "number" || typeof v.y !== "number" || !Number.isFinite(v.x) || !Number.isFinite(v.y)) {
    return undefined; // invalid
  }
  return { x: v.x, y: v.y };
}

const SUMMARY_TOLERANCE = 1e-4;

/** Lab figure name -> key in the tool's summary. */
function labFigures(m: ErrorMetrics, d: DynamicMetrics): Record<string, number | null> {
  return {
    epochsWithTruth: m.epochsWithTruth,
    validEstimates: m.validEstimates,
    failedEstimates: m.failedEstimates,
    outageRate: m.epochsWithTruth === 0 ? null : m.failureRate,
    mean: m.mean,
    median: m.median,
    rmse: m.rmse,
    p90: m.p90,
    p95: m.p95,
    max: m.max,
    within2: m.within2,
    within3: m.within3,
    within5: m.within5,
    pairs: d.pairs,
    jumps: d.jumps,
    jumpRate: d.jumpRate,
  };
}

function compareFigures(methodId: string, lab: Record<string, number | null>, tool: Record<string, number | null>): string[] {
  const out: string[] = [];
  for (const [key, labValue] of Object.entries(lab)) {
    if (!(key in tool)) continue;
    const toolValue = tool[key];
    if (labValue === null || toolValue === null) {
      if (labValue !== toolValue) out.push(`${methodId}.${key}: Lab ${labValue}, Werkzeug ${toolValue}`);
    } else if (Math.abs(labValue - toolValue) > SUMMARY_TOLERANCE) {
      out.push(`${methodId}.${key}: Lab ${labValue}, Werkzeug ${toolValue}`);
    }
  }
  return out;
}

function optNumber(v: unknown): number | null {
  return typeof v === "number" && Number.isFinite(v) ? v : null;
}

const V2_ORIGINS = ["measured", "simulated", "external", "unknown"] as const;

function dataOriginOf(version: 1 | 2, origin: PositionComparison["origin"]): DataOrigin {
  if (version === 1) return origin === "synthetic" ? "synthetic" : "unknown";
  return origin === "measured" ? "real" : (origin as DataOrigin);
}

export interface ParseComparisonOptions {
  /** truth for epochs whose own `truth` is null (the paired recording); a truth that the file carries is never replaced */
  truthAt?: (t: number) => Point | null;
}

/** Parses and validates a comparison file (`/1` and `/2`). Errors block the import; invalid epochs are dropped and reported. */
export function parsePositionComparison(text: string, options: ParseComparisonOptions = {}): PositionComparisonImport {
  const issues: DataIssue[] = [];
  const fail = (code: string, message: string): PositionComparisonImport => {
    issues.push({ severity: "error", code, message });
    return { ok: false, issues };
  };

  let raw: unknown;
  try {
    raw = JSON.parse(text);
  } catch (e) {
    return fail("json-parse-error", `Die Datei ist kein gültiges JSON (${e instanceof Error ? e.message : "unbekannter Fehler"}).`);
  }
  if (!isObject(raw)) return fail("json-shape", "Die Datei muss ein JSON-Objekt sein.");
  const version: 1 | 2 | null = raw.schema === POSITION_COMPARISON_SCHEMA ? 1 : raw.schema === POSITION_COMPARISON_SCHEMA_V2 ? 2 : null;
  if (version === null) {
    return fail("schema-mismatch", `Erwartet wird das Schema „${POSITION_COMPARISON_SCHEMA}“ oder „${POSITION_COMPARISON_SCHEMA_V2}“, gefunden: ${JSON.stringify(raw.schema ?? null)}.`);
  }
  if (raw.unit !== "m") return fail("unit-unsupported", `Nur die Einheit „m“ wird gelesen, gefunden: ${JSON.stringify(raw.unit ?? null)}.`);
  // `/1` calls them methods, `/2` strategies
  const methodDefs = Array.isArray(version === 1 ? raw.methods : raw.strategies) ? ((version === 1 ? raw.methods : raw.strategies) as unknown[]) : null;
  if (!methodDefs || methodDefs.length === 0) {
    return fail("methods-missing", `Die Datei nennt keine Verfahren („${version === 1 ? "methods" : "strategies"}“).`);
  }
  const ids = new Set<string>();
  const methods: { id: string; label: string }[] = [];
  for (const def of methodDefs) {
    if (!isObject(def) || typeof def.id !== "string" || def.id === "" || typeof def.label !== "string") {
      return fail("methods-invalid", "Jedes Verfahren braucht „id“ und „label“ als Text.");
    }
    if (ids.has(def.id)) return fail("methods-duplicate", `Das Verfahren „${def.id}“ kommt doppelt vor.`);
    ids.add(def.id);
    methods.push({ id: def.id, label: def.label });
  }
  const epochs = Array.isArray(raw.epochs) ? raw.epochs : null;
  if (!epochs || epochs.length === 0) return fail("epochs-missing", "Die Datei enthält keine Epochen.");

  const estimates = new Map<string, PositionEstimate[]>(methods.map((m) => [m.id, []]));
  const details = new Map<string, ComparisonEpochDetail[]>(methods.map((m) => [m.id, []]));
  const epochTimes: number[] = [];
  let hasTruth = false;
  let dropped = 0;
  const droppedRows: number[] = [];
  epochs.forEach((epoch, index) => {
    const row = index + 1;
    const t = isObject(epoch) ? epoch.t : undefined;
    let truth = isObject(epoch) ? readPoint(epoch.truth) : undefined;
    if (truth === null && options.truthAt && typeof t === "number") truth = options.truthAt(t);
    const perMethod = new Map<string, { estimate: PositionEstimate; detail: ComparisonEpochDetail }>();
    let valid = typeof t === "number" && Number.isFinite(t) && truth !== undefined;
    if (valid && isObject(epoch)) {
      const container = version === 1 ? epoch : isObject(epoch.estimates) ? epoch.estimates : {};
      for (const m of methods) {
        const entry = container[m.id];
        // `/2`: a strategy without an entry in an epoch displayed nothing
        const position = isObject(entry) ? readPoint(entry.position) : version === 2 && entry === undefined ? null : undefined;
        if (position === undefined) {
          valid = false;
          break;
        }
        const rawPosition = isObject(entry) ? readPoint(entry.raw) : null;
        const errorUnits = position && truth ? Math.hypot(position.x - truth.x, position.y - truth.y) : null;
        perMethod.set(m.id, {
          estimate: {
            t: t as number,
            position,
            rawPosition: rawPosition ?? null,
            ...(position ? {} : { failureReason: "nichts angezeigt" }),
            inputs: [],
            truth: truth ?? null,
            errorUnits,
          },
          detail: {
            t: t as number,
            position,
            spreadM: isObject(entry) ? optNumber(entry.spreadMeters) : null,
            confidence: isObject(entry) ? optNumber(entry.confidence) : null,
            aisleId: isObject(entry) && typeof entry.aisleID === "string" ? entry.aisleID : null,
            aisleProbability: isObject(entry) ? optNumber(entry.aisleProbability) : null,
            trusted: isObject(entry) && typeof entry.trusted === "boolean" ? entry.trusted : null,
          },
        });
      }
    }
    if (!valid) {
      dropped++;
      if (droppedRows.length < 5) droppedRows.push(row);
      return;
    }
    if (truth) hasTruth = true;
    epochTimes.push(t as number);
    for (const m of methods) {
      estimates.get(m.id)!.push(perMethod.get(m.id)!.estimate);
      details.get(m.id)!.push(perMethod.get(m.id)!.detail);
    }
  });
  if (dropped > 0) {
    issues.push({
      severity: "warning",
      code: "epochs-invalid",
      message: `${dropped} Epochen waren ungültig (Zeit, Referenz oder Position) und wurden verworfen (z. B. Epoche ${droppedRows.join(", ")}).`,
      rows: droppedRows,
      count: dropped,
    });
  }
  const kept = estimates.get(methods[0].id)!.length;
  if (kept === 0) return { ok: false, issues: [...issues, { severity: "error", code: "no-valid-epochs", message: "Keine gültige Epoche übrig." }] };

  const toolSummary = isObject(raw.summary) ? raw.summary : {};
  const mismatches: string[] = [];
  const result: ComparisonMethod[] = methods.map((m) => {
    const sorted = estimates.get(m.id)!.map((estimate, i) => ({ estimate, detail: details.get(m.id)![i] })).sort((a, b) => a.estimate.t - b.estimate.t);
    const list = sorted.map((x) => x.estimate);
    const metrics = computeErrorMetrics(list, POSITION_COMPARISON_SCALE);
    const dynamic = computeDynamicMetrics(list, [], POSITION_COMPARISON_SCALE);
    const fromTool = isObject(toolSummary[m.id]) ? (toolSummary[m.id] as Record<string, number | null>) : null;
    if (fromTool && dropped === 0) mismatches.push(...compareFigures(m.id, labFigures(metrics, dynamic), fromTool));
    return { id: m.id, label: m.label, details: sorted.map((x) => x.detail), estimates: list, metrics, dynamic, toolSummary: fromTool };
  });
  epochTimes.sort((a, b) => a - b);

  const session = isObject(raw.session)
    ? {
        role: typeof raw.session.role === "string" ? raw.session.role : null,
        scenario: typeof raw.session.scenario === "string" ? raw.session.scenario : null,
        deviceModel: typeof raw.session.deviceModel === "string" ? raw.session.deviceModel : null,
      }
    : null;
  const recording = isObject(raw.recording) ? raw.recording : {};
  let origin: PositionComparison["origin"];
  if (version === 1) origin = raw.origin === "synthetic" ? "synthetic" : "field";
  else origin = (V2_ORIGINS as readonly unknown[]).includes(raw.origin) ? (raw.origin as (typeof V2_ORIGINS)[number]) : "unknown";
  if (version === 2 && origin === "unknown" && raw.origin !== "unknown") {
    issues.push({ severity: "warning", code: "origin-undeclared", message: "Die Datei nennt keine gültige Herkunft („origin“); sie zählt als HERKUNFT UNBEKANNT, nicht als Messung." });
  }
  const dataOrigin = dataOriginOf(version, origin);
  const warnings = Array.isArray(raw.warnings) ? raw.warnings.filter((w): w is string => typeof w === "string") : [];
  if (origin === "synthetic") issues.push({ severity: "warning", code: "synthetic-origin", message: "SYNTHETISCH: erzeugte Daten, keine Messung. Nie als Messergebnis zitieren." });
  if (origin === "simulated") issues.push({ severity: "warning", code: "simulated-origin", message: "SIMULIERT: Daten eines Simulators, keine Messung. Nie als Messergebnis zitieren." });
  if (origin === "external") issues.push({ severity: "warning", code: "external-origin", message: "EXTERN: Daten eines Fremddatensatzes, keine eigene Messung." });
  if (mismatches.length > 0) {
    issues.push({ severity: "warning", code: "summary-mismatch", message: `Lab und Werkzeug rechnen unterschiedlich: ${mismatches.join("; ")}.`, count: mismatches.length });
  }
  const layout = isObject(raw.layout) ? raw.layout : {};

  return {
    ok: true,
    issues,
    comparison: {
      schemaVersion: version,
      origin,
      dataOrigin,
      hasTruth,
      layoutName: typeof layout.shopName === "string" ? layout.shopName : null,
      epochTimes,
      recordingName: typeof recording.name === "string" ? recording.name : "unbekannt",
      recordingSha256: typeof recording.sha256 === "string" ? recording.sha256 : null,
      session,
      epochCount: kept,
      methods: result,
      warnings,
      summaryMismatches: mismatches,
    },
  };
}
