/**
 * Import pipeline: format detection, column mapping, parsing, validation.
 *
 * Principles (see docs/IMPORT_FORMATS.md):
 *  - Raw values are never silently "fixed". Every conversion lands in provenance.transformations,
 *    every rejected row in provenance.issues (German, with up to 5 example row numbers).
 *  - Ambiguity blocks the import (mixed time formats, decimal commas without ";" delimiter, ...).
 */
import { ORIGIN_PRESENTATION } from "../core/origin";
import { sha256Hex } from "../core/hash";
import type {
  DataIssue,
  DataOrigin,
  ImportFormat,
  ImportProvenance,
  RecordingOrigin,
  ReferencePoint,
  RssiSample,
  RunKind,
  RunRole,
} from "../core/types";
import { parseCsv, stripBom } from "./csv";
import { IssueCollector, hasBlockingError } from "./issues";
import { RSSI_MAX, RSSI_MIN, missingReferencesIssue, validateSamples } from "./validate";

/* ------------------------------------------------------------------ */
/* Column mapping                                                      */
/* ------------------------------------------------------------------ */

export type TargetField = "t" | "beaconId" | "rssi" | "deviceId" | "refX" | "refY" | "refLabel" | "runName" | "kind";
export type ColumnMapping = { [K in TargetField]?: string };

export const REQUIRED_FIELDS: TargetField[] = ["t", "beaconId", "rssi"];

/** Synonyms in normalised form (lower case, umlauts transliterated, only [a-z0-9]). Order = priority. */
const SYNONYMS: Record<TargetField, string[]> = {
  t: ["t", "timestamp", "time", "zeit", "ts", "zeitstempel", "zeitpunkt", "datetime"],
  beaconId: ["beaconid", "beacon", "beaconname", "name", "id"],
  rssi: ["rssi", "signal", "dbm", "signalstaerke", "signalstrength"],
  deviceId: ["deviceid", "device", "geraet", "geraeteid"],
  refX: ["refx", "xref", "truthx", "xtruth", "xm", "referenzx", "x"],
  refY: ["refy", "yref", "truthy", "ytruth", "ym", "referenzy", "y"],
  refLabel: ["reflabel", "marker", "label", "markierung", "referenzlabel"],
  runName: ["runname", "run", "lauf", "laufname", "messlauf"],
  kind: ["kind", "runkind", "laufart", "lauftyp"],
};

function normalizeName(s: string): string {
  return s
    .toLowerCase()
    .replace(/ä/g, "ae")
    .replace(/ö/g, "oe")
    .replace(/ü/g, "ue")
    .replace(/ß/g, "ss")
    .replace(/[^a-z0-9]/g, "");
}

/** Case-insensitive synonym matching. Each source column is used at most once. */
export function suggestColumnMapping(header: string[]): ColumnMapping {
  const mapping: ColumnMapping = {};
  const used = new Set<number>();
  const normalized = header.map(normalizeName);
  (Object.keys(SYNONYMS) as TargetField[]).forEach((field) => {
    for (const syn of SYNONYMS[field]) {
      const idx = normalized.findIndex((h, i) => h === syn && !used.has(i));
      if (idx >= 0) {
        mapping[field] = header[idx];
        used.add(idx);
        return;
      }
    }
  });
  return mapping;
}

/* ------------------------------------------------------------------ */
/* Format detection & draft                                            */
/* ------------------------------------------------------------------ */

const JSONL_TYPES = new Set(["measurement", "truth", "layout", "scan", "step", "heading", "event", "session", "sync", "shadow"]);

export function detectFormat(fileName: string, text: string): ImportFormat {
  const lower = fileName.toLowerCase();
  if (lower.endsWith(".jsonl") || lower.endsWith(".ndjson")) return "indooro-jsonl";
  const t = stripBom(text).trimStart();
  if (t.startsWith("{")) {
    const nl = t.indexOf("\n");
    const first = nl >= 0 ? t.slice(0, nl) : t;
    try {
      const o = JSON.parse(first) as unknown;
      if (o && typeof o === "object" && !Array.isArray(o)) {
        const type = (o as Record<string, unknown>).type;
        if (typeof type === "string" && JSONL_TYPES.has(type)) return "indooro-jsonl";
      }
    } catch {
      /* not a single-line object: regular JSON */
    }
    return "json";
  }
  if (t.startsWith("[") || lower.endsWith(".json")) return "json";
  return "csv";
}

export interface ImportDraft {
  format: ImportFormat;
  fileName: string;
  header: string[];
  previewRows: string[][];
  mapping: ColumnMapping;
  requiredMissing: TargetField[];
  /** only for CSV: detected delimiter */
  delimiter?: string;
  /** set if the file could not be read at all */
  error?: string;
}

const PREVIEW_ROWS = 8;

function cellToString(v: unknown): string {
  if (v === null || v === undefined) return "";
  if (typeof v === "object") return JSON.stringify(v);
  return String(v);
}

function jsonSampleRows(parsed: unknown): Record<string, unknown>[] | null {
  const arr = jsonSampleArray(parsed);
  return arr ? (arr.filter((r) => r && typeof r === "object" && !Array.isArray(r)) as Record<string, unknown>[]) : null;
}

function jsonSampleArray(parsed: unknown): unknown[] | null {
  if (Array.isArray(parsed)) return parsed;
  if (parsed && typeof parsed === "object") {
    const o = parsed as Record<string, unknown>;
    if (Array.isArray(o.samples)) return o.samples;
    if (o.run && typeof o.run === "object" && Array.isArray((o.run as Record<string, unknown>).samples)) {
      return (o.run as Record<string, unknown>).samples as unknown[];
    }
  }
  return null;
}

export function prepareImport(fileName: string, text: string): ImportDraft {
  const format = detectFormat(fileName, text);
  if (format === "indooro-jsonl") {
    return { format, fileName, header: [], previewRows: [], mapping: {}, requiredMissing: [] };
  }
  if (format === "json") {
    let parsed: unknown;
    try {
      parsed = JSON.parse(stripBom(text));
    } catch (e) {
      return {
        format,
        fileName,
        header: [],
        previewRows: [],
        mapping: {},
        requiredMissing: [...REQUIRED_FIELDS],
        error: `JSON nicht lesbar: ${(e as Error).message}`,
      };
    }
    const rows = jsonSampleRows(parsed) ?? [];
    const keys: string[] = [];
    const seen = new Set<string>();
    for (const r of rows.slice(0, 200)) {
      for (const k of Object.keys(r)) {
        if (!seen.has(k)) {
          seen.add(k);
          keys.push(k);
        }
      }
    }
    const mapping = suggestColumnMapping(keys);
    return {
      format,
      fileName,
      header: keys,
      previewRows: rows.slice(0, PREVIEW_ROWS).map((r) => keys.map((k) => cellToString(r[k]))),
      mapping,
      requiredMissing: REQUIRED_FIELDS.filter((f) => !mapping[f]),
    };
  }
  const csv = parseCsv(text);
  const mapping = suggestColumnMapping(csv.header);
  return {
    format: "csv",
    fileName,
    header: csv.header,
    previewRows: csv.rows.slice(0, PREVIEW_ROWS),
    mapping,
    requiredMissing: REQUIRED_FIELDS.filter((f) => !mapping[f]),
    delimiter: csv.delimiter,
  };
}

/* ------------------------------------------------------------------ */
/* Raw records produced by the format-specific parsers                 */
/* ------------------------------------------------------------------ */

interface RawSample {
  row: number;
  t: unknown;
  beaconId: unknown;
  rssi: unknown;
  deviceId?: string;
  source: string;
}
interface RawRef {
  row: number;
  t: unknown;
  x: unknown;
  y: unknown;
  label?: string;
  /** index into samples if the reference was read from a sample row (shares its time cell) */
  sampleIndex?: number;
}

interface ParsedFile {
  samples: RawSample[];
  refs: RawRef[];
  /** continuous truth lines of a simulated or external recording (origin gate already applied) */
  track?: RawRef[];
  issues: DataIssue[];
  transformations: string[];
  totalRows: number;
  /** rows already rejected by the parser (e.g. unparsable JSON lines) */
  rejectedRows: number;
  convertDecimalComma: boolean;
  /** CSV/JSON long format repeats the reference on every beacon row: collapse identical repeats */
  collapseRepeatedRefs: boolean;
  columnMapping?: Record<string, string>;
  layoutInfo?: ImportOutcome["layoutInfo"];
  suggested?: ImportOutcome["suggested"];
  /** Indooro recording: origin resolved from the session line (never from the file name) */
  recordingOrigin?: RecordingOrigin;
  recordingSource?: Record<string, string | number>;
}

/* ------------------------------------------------------------------ */
/* Outcome                                                             */
/* ------------------------------------------------------------------ */

export interface ImportOutcome {
  /** false => blocking errors, run must not be created */
  ok: boolean;
  samples: RssiSample[];
  references: ReferencePoint[];
  /** continuous truth track (kind continuous) of a simulated or external recording; absent otherwise */
  continuousTruth?: ReferencePoint[];
  provenance: ImportProvenance;
  /** beacons found in the file but not in the campaign */
  unknownBeaconIds: string[];
  /** layout found inside an Indooro recording ("layout" line) – metadata only */
  layoutInfo?: { layoutId?: string; revision?: number; shopName?: string };
  /** hints found in the file (run name / kind column, declared origin) – the UI may pre-fill with them */
  suggested?: { runName?: string; kind?: RunKind; origin?: DataOrigin; role?: RunRole; deviceId?: string };
}

export type TimeFormatOption = "auto" | "epoch-s" | "epoch-ms" | "iso";

/* ------------------------------------------------------------------ */
/* Number & time cell parsing                                          */
/* ------------------------------------------------------------------ */

interface NumCtx {
  convertComma: boolean;
  converted: Map<string, number>;
  rejected: Map<string, { count: number; rows: number[] }>;
  minus: Map<string, number>;
}

const PLAIN_NUMBER = /^[+-]?(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?$/;
const DECIMAL_COMMA = /^[+-]?\d+,\d+$/;

/** null = missing, NaN = invalid, otherwise the number. */
function parseNum(raw: unknown, field: string, row: number, ctx: NumCtx): number | null {
  if (raw === null || raw === undefined) return null;
  if (typeof raw === "number") return Number.isFinite(raw) ? raw : NaN;
  if (typeof raw !== "string") return NaN;
  let s = raw.trim();
  if (s === "") return null;
  if (s.includes("−")) {
    s = s.replace(/−/g, "-");
    ctx.minus.set(field, (ctx.minus.get(field) ?? 0) + 1);
  }
  if (PLAIN_NUMBER.test(s)) return Number(s);
  if (DECIMAL_COMMA.test(s)) {
    if (ctx.convertComma) {
      ctx.converted.set(field, (ctx.converted.get(field) ?? 0) + 1);
      return Number(s.replace(",", "."));
    }
    const r = ctx.rejected.get(field) ?? { count: 0, rows: [] };
    r.count++;
    if (r.rows.length < 5) r.rows.push(row);
    ctx.rejected.set(field, r);
    return NaN;
  }
  return NaN;
}

type TimeKind = "epoch-ms" | "epoch-s" | "relative" | "iso";
const ISO_RE = /^(\d{4}-\d{2}-\d{2})(?:[T ](\d{2}:\d{2}(?::\d{2}(?:\.\d+)?)?)(Z|[+-]\d{2}:?\d{2})?)?$/i;

const KIND_LABEL: Record<TimeKind, string> = {
  "epoch-ms": "Epoch-Millisekunden",
  "epoch-s": "Epoch-Sekunden",
  relative: "relative Sekunden",
  iso: "ISO-8601-Text",
};

interface TimeCell {
  /** "missing" | "invalid" | a kind */
  kind: TimeKind | "missing" | "invalid";
  value: number;
  /** ISO without time zone: UTC assumed */
  assumedUtc?: boolean;
}

/**
 * Date.parse silently rolls over impossible dates (2024-02-31 -> 2024-03-02). Validate the calendar fields first,
 * so an impossible timestamp is rejected and reported instead of being shifted.
 */
export function isoFieldsValid(date: string, time: string | undefined): boolean {
  const [y, mo, d] = date.split("-").map(Number);
  if (!(mo >= 1 && mo <= 12)) return false;
  const daysInMonth = new Date(Date.UTC(y, mo, 0)).getUTCDate();
  if (!(d >= 1 && d <= daysInMonth)) return false;
  if (time) {
    const [h, mi, sec] = time.split(":").map(Number);
    if (!(h >= 0 && h <= 23 && mi >= 0 && mi <= 59)) return false;
    if (sec !== undefined && !(sec >= 0 && sec < 60)) return false;
  }
  return true;
}

/**
 * Heuristic for relative timestamps that are probably milliseconds read as seconds: BLE beacons advertise every
 * 0.1–1 s, so a median per-beacon interval of >= 50 "s" or a run longer than ~28 h is implausible.
 * Returns a German warning text, or null.
 */
export function relativeTimeLooksLikeMilliseconds(samples: readonly { t: number; beaconId: string }[]): string | null {
  if (samples.length < 3) return null;
  let tMin = Infinity, tMax = -Infinity;
  const byBeacon = new Map<string, number[]>();
  for (const s of samples) {
    if (!Number.isFinite(s.t)) continue;
    tMin = Math.min(tMin, s.t);
    tMax = Math.max(tMax, s.t);
    const arr = byBeacon.get(s.beaconId);
    if (arr) arr.push(s.t);
    else byBeacon.set(s.beaconId, [s.t]);
  }
  const dts: number[] = [];
  for (const ts of byBeacon.values()) {
    ts.sort((a, b) => a - b);
    for (let i = 1; i < ts.length; i++) if (ts[i] > ts[i - 1]) dts.push(ts[i] - ts[i - 1]);
  }
  dts.sort((a, b) => a - b);
  const medianDt = dts.length > 0 ? dts[Math.floor(dts.length / 2)] : NaN;
  if ((Number.isFinite(medianDt) && medianDt >= 50) || tMax - tMin > 1e5) {
    return `Relative Zeitstempel wirken unplausibel (Median-Abstand je Beacon ${Number.isFinite(medianDt) ? medianDt.toFixed(0) : "–"} s, Dauer ${(tMax - tMin).toFixed(0)} s). Möglicherweise sind es Millisekunden – dann Zeitformat „Epoch-Millisekunden“ wählen bzw. Datei prüfen. Es wurde NICHT automatisch umgerechnet.`;
  }
  return null;
}

function classifyTime(raw: unknown, row: number, fmt: TimeFormatOption, ctx: NumCtx): TimeCell {
  const num = parseNum(raw, "t", row, ctx);
  if (num === null) return { kind: "missing", value: NaN };
  if (!Number.isNaN(num)) {
    if (fmt === "iso") return { kind: "invalid", value: NaN };
    if (fmt === "epoch-s") return { kind: "epoch-s", value: num };
    if (fmt === "epoch-ms") return { kind: "epoch-ms", value: num };
    const a = Math.abs(num);
    if (a > 1e11) return { kind: "epoch-ms", value: num };
    if (a >= 1e8) return { kind: "epoch-s", value: num };
    return { kind: "relative", value: num };
  }
  if (typeof raw === "string" && (fmt === "auto" || fmt === "iso")) {
    const m = ISO_RE.exec(raw.trim());
    if (m) {
      const [, date, time, zone] = m;
      const assumedUtc = !zone;
      const iso = `${date}T${time ?? "00:00:00"}${zone ?? "Z"}`;
      if (!isoFieldsValid(date, time)) return { kind: "invalid", value: NaN };
      const ms = Date.parse(iso);
      if (Number.isFinite(ms)) return { kind: "iso", value: ms / 1000, assumedUtc };
    }
  }
  return { kind: "invalid", value: NaN };
}

/* ------------------------------------------------------------------ */
/* CSV / JSON parsers                                                  */
/* ------------------------------------------------------------------ */

function mappingToRecord(m: ColumnMapping): Record<string, string> {
  const out: Record<string, string> = {};
  for (const [k, v] of Object.entries(m)) if (v) out[k] = v;
  return out;
}

const KIND_ALIASES: Record<string, RunKind> = {
  stationary: "stationary",
  stationaer: "stationary",
  stationär: "stationary",
  statisch: "stationary",
  stehen: "stationary",
  walk: "walk",
  gehen: "walk",
  lauf: "walk",
  dynamisch: "walk",
};

/** Origins from the least to the most measured: a file takes the first one present (design D4). */
const ORIGIN_LEAST_MEASURED_FIRST: readonly DataOrigin[] = ["unknown", "synthetic", "simulated", "external", "real"];

const ORIGIN_ALIASES: Record<string, DataOrigin> = {
  real: "real",
  echt: "real",
  echtdaten: "real",
  measured: "real",
  gemessen: "real",
  synthetic: "synthetic",
  synthetisch: "synthetic",
  simulated: "simulated",
  simuliert: "simulated",
  external: "external",
  extern: "external",
  unknown: "unknown",
  unbekannt: "unknown",
};

/** One origin cell or field: a spelling of the five origins, `unrecognised`, or `undefined` for empty / non-text. */
function parseOriginCell(raw: unknown): DataOrigin | "unrecognised" | undefined {
  if (raw === undefined || raw === null) return undefined;
  if (typeof raw !== "string") return "unrecognised"; // a JSON number, boolean or object is a statement we cannot read: never ignore it
  const o = raw.trim().toLowerCase();
  if (o === "") return undefined;
  return Object.hasOwn(ORIGIN_ALIASES, o) ? ORIGIN_ALIASES[o] : "unrecognised";
}

class MetaCollector {
  runNames = new Set<string>();
  kinds = new Set<RunKind>();
  firstRunName?: string;
  firstKind?: RunKind;
  origins = new Set<DataOrigin>();
  unrecognised: string[] = [];
  addOrigin(origin: unknown): void {
    const o = parseOriginCell(origin);
    if (o === undefined) return;
    if (o === "unrecognised") {
      const raw = typeof origin === "string" ? origin.trim() : JSON.stringify(origin);
      if (!this.unrecognised.includes(raw)) this.unrecognised.push(raw);
      this.origins.add("unknown");
    } else this.origins.add(o);
  }
  add(runName: unknown, kind: unknown, origin?: unknown): void {
    this.addOrigin(origin);
    if (typeof runName === "string" && runName.trim()) {
      this.runNames.add(runName.trim());
      this.firstRunName ??= runName.trim();
    }
    if (typeof kind === "string") {
      const k = KIND_ALIASES[kind.trim().toLowerCase()];
      if (k) {
        this.kinds.add(k);
        this.firstKind ??= k;
      }
    }
  }
  finish(issues: DataIssue[]): ImportOutcome["suggested"] {
    if (this.runNames.size > 1) {
      issues.push({
        severity: "warning",
        code: "multiple-runs-in-file",
        count: this.runNames.size,
        message:
          `Die Datei enthält ${this.runNames.size} verschiedene Lauf-Namen (${[...this.runNames].slice(0, 5).join(", ")}). ` +
          `Alle Zeilen werden in EINEN Lauf importiert – bei getrennten Läufen die Datei vorher aufteilen.`,
      });
    }
    if (this.kinds.size > 1) {
      issues.push({
        severity: "warning",
        code: "mixed-run-kinds",
        message: "Die Datei mischt Lauf-Arten (stationär und Gehen) – bitte getrennt importieren.",
      });
    }
    const s: NonNullable<ImportOutcome["suggested"]> = {};
    if (this.unrecognised.length > 0) {
      issues.push({
        severity: "warning",
        code: "origin-column-unrecognised",
        count: this.unrecognised.length,
        message: `Die Spalte „origin“ enthält unbekannte Werte (${this.unrecognised.slice(0, 3).map((v) => `„${v}“`).join(", ")}). Sie zählen als UNBEKANNT; die Herkunft wird nie geraten.`,
      });
    }
    if (this.origins.size > 1) {
      issues.push({
        severity: "warning",
        code: "mixed-origin-column",
        count: this.origins.size,
        message: `Die Herkunft ist nicht einheitlich (${this.origins.size} verschiedene Werte: ${[...this.origins].join(", ")}). Es gilt die am wenigsten gemessene.`,
      });
    }
    const resolved = ORIGIN_LEAST_MEASURED_FIRST.find((o) => this.origins.has(o));
    if (resolved) {
      s.origin = resolved;
      if (resolved === "synthetic") {
        issues.push({
          severity: "warning",
          code: "synthetic-origin-column",
          message: "Die Spalte „origin“ kennzeichnet (mindestens einen Teil der) Zeilen als SYNTHETISCH. Die Messreihe muss als synthetisch übernommen werden.",
        });
      } else if (resolved !== "real") {
        issues.push({
          severity: "warning",
          code: "origin-column-not-measured",
          message: `Die Spalte „origin“ kennzeichnet die Daten als ${ORIGIN_PRESENTATION[resolved].label}. Die Messreihe muss mit dieser Herkunft übernommen werden; sie ist keine Messung.`,
        });
      }
    }
    if (this.firstRunName) s.runName = this.firstRunName;
    if (this.firstKind) s.kind = this.firstKind;
    return Object.keys(s).length > 0 ? s : undefined;
  }
}

interface Table {
  count: number;
  cell(i: number, column: string): unknown;
  rowNumber(i: number): number;
  hasColumn(column: string): boolean;
  rowLength?(i: number): number;
  columnCount?: number;
}

function parseTable(
  table: Table,
  mapping: ColumnMapping,
  defaultSource: string,
  convertDecimalComma: boolean,
  rootOrigin?: unknown,
): ParsedFile {
  const issues: DataIssue[] = [];
  const col = mapping;
  const samples: RawSample[] = [];
  const refs: RawRef[] = [];
  const meta = new MetaCollector();
  meta.addOrigin(rootOrigin);
  const coll = new IssueCollector();

  for (const f of REQUIRED_FIELDS) {
    if (!col[f]) {
      issues.push({
        severity: "error",
        code: "missing-column",
        message: `Pflichtfeld „${f}“ ist keiner Spalte zugeordnet. Bitte die Spaltenzuordnung ergänzen (Zeit, Beacon, RSSI).`,
      });
    } else if (!table.hasColumn(col[f]!)) {
      issues.push({
        severity: "error",
        code: "unknown-column",
        message: `Die zugeordnete Spalte „${col[f]}“ für „${f}“ existiert in der Datei nicht.`,
      });
    }
  }
  if (issues.length > 0) {
    return {
      samples,
      refs,
      issues,
      transformations: [],
      totalRows: table.count,
      rejectedRows: 0,
      convertDecimalComma,
      collapseRepeatedRefs: true,
      columnMapping: mappingToRecord(mapping),
    };
  }

  const get = (i: number, f: TargetField): unknown => (col[f] ? table.cell(i, col[f]!) : undefined);

  for (let i = 0; i < table.count; i++) {
    const row = table.rowNumber(i);
    if (table.rowLength && table.columnCount !== undefined && table.rowLength(i) !== table.columnCount) {
      coll.add(
        "ragged-row",
        "warning",
        row,
        (n) => `${n} Zeilen haben eine andere Spaltenanzahl als die Kopfzeile (fehlende Zellen gelten als leer).`,
      );
    }
    const device = get(i, "deviceId");
    samples.push({
      row,
      t: get(i, "t"),
      beaconId: get(i, "beaconId"),
      rssi: get(i, "rssi"),
      deviceId: typeof device === "string" && device.trim() ? device.trim() : typeof device === "number" ? String(device) : undefined,
      source: defaultSource,
    });
    const rx = get(i, "refX");
    const ry = get(i, "refY");
    const hasX = rx !== undefined && rx !== null && String(rx).trim() !== "";
    const hasY = ry !== undefined && ry !== null && String(ry).trim() !== "";
    if (hasX || hasY) {
      const label = get(i, "refLabel");
      refs.push({
        row,
        t: get(i, "t"),
        x: rx,
        y: ry,
        label: typeof label === "string" && label.trim() ? label.trim() : undefined,
        sampleIndex: samples.length - 1,
      });
    }
    meta.add(get(i, "runName"), get(i, "kind"), table.hasColumn("origin") ? table.cell(i, "origin") : undefined);
  }

  const out = coll.toIssues();
  const suggested = meta.finish(out);
  return {
    samples,
    refs,
    issues: out,
    transformations: [],
    totalRows: table.count,
    rejectedRows: 0,
    convertDecimalComma,
    collapseRepeatedRefs: true,
    columnMapping: mappingToRecord(mapping),
    suggested,
  };
}

function parseCsvFile(text: string, mapping: ColumnMapping | undefined): ParsedFile {
  const csv = parseCsv(text);
  const effective = mapping ?? suggestColumnMapping(csv.header);
  const index = new Map<string, number>();
  csv.header.forEach((h, i) => {
    if (!index.has(h)) index.set(h, i);
  });
  const table: Table = {
    count: csv.rows.length,
    cell: (i, column) => {
      const idx = index.get(column);
      return idx === undefined ? undefined : csv.rows[i][idx];
    },
    rowNumber: (i) => csv.lineNumbers[i],
    hasColumn: (c) => index.has(c),
    rowLength: (i) => csv.rows[i].length,
    columnCount: csv.header.length,
  };
  const parsed = parseTable(table, effective, "csv", csv.delimiter === ";");
  if (csv.header.length === 0) {
    parsed.issues.unshift({ severity: "error", code: "empty-file", message: "Die Datei ist leer oder enthält keine Kopfzeile." });
  } else {
    parsed.transformations.unshift(
      `CSV gelesen: Trennzeichen ${csv.delimiter === "\t" ? "Tabulator" : `„${csv.delimiter}“`} automatisch erkannt.`,
    );
  }
  return parsed;
}

function refFromJson(r: Record<string, unknown>, row: number): RawRef {
  const pos = r.position && typeof r.position === "object" ? (r.position as Record<string, unknown>) : undefined;
  const label = r.label ?? r.refLabel ?? r.marker;
  return {
    row,
    t: r.t ?? r.time ?? r.timestamp,
    x: r.x ?? r.refX ?? pos?.x,
    y: r.y ?? r.refY ?? pos?.y,
    label: typeof label === "string" && label.trim() ? label.trim() : undefined,
  };
}

function parseJsonFile(text: string, mapping: ColumnMapping | undefined): ParsedFile {
  const fail = (message: string, code = "json-invalid"): ParsedFile => ({
    samples: [],
    refs: [],
    issues: [{ severity: "error", code, message }],
    transformations: [],
    totalRows: 0,
    rejectedRows: 0,
    convertDecimalComma: false,
    collapseRepeatedRefs: false,
  });
  let parsed: unknown;
  try {
    parsed = JSON.parse(stripBom(text));
  } catch (e) {
    return fail(`JSON nicht lesbar: ${(e as Error).message}`, "json-parse-error");
  }
  if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) {
    const o = parsed as Record<string, unknown>;
    if (o.schema === "indooro-positioning-lab/campaign-bundle") {
      return fail(
        "Dies ist ein Kampagnen-Bundle (kompletter Export einer Kampagne), keine Messdatei. " +
          "Bitte über „Kampagne importieren“ laden.",
        "wrong-file-kind",
      );
    }
  }
  const root =
    parsed && typeof parsed === "object" && !Array.isArray(parsed) && (parsed as Record<string, unknown>).run &&
    typeof (parsed as Record<string, unknown>).run === "object"
      ? ((parsed as Record<string, unknown>).run as Record<string, unknown>)
      : parsed;
  const sampleArr = jsonSampleArray(root);
  if (!sampleArr) {
    return fail(
      'JSON hat nicht das erwartete Format: erwartet wird ein Array von Zeilen-Objekten oder { "samples": [...], "references": [...] }.',
      "json-shape",
    );
  }
  const rows = sampleArr.map((r, i) => ({ r, i }));
  const objects = rows.filter((x) => x.r && typeof x.r === "object" && !Array.isArray(x.r)) as {
    r: Record<string, unknown>;
    i: number;
  }[];
  const keys: string[] = [];
  const seen = new Set<string>();
  for (const { r } of objects.slice(0, 200)) {
    for (const k of Object.keys(r)) {
      if (!seen.has(k)) {
        seen.add(k);
        keys.push(k);
      }
    }
  }
  const effective = mapping ?? suggestColumnMapping(keys);
  const table: Table = {
    count: objects.length,
    cell: (i, column) => objects[i].r[column],
    rowNumber: (i) => objects[i].i + 1,
    hasColumn: (c) => seen.has(c),
  };
  const result = parseTable(table, effective, "json", false, root && typeof root === "object" && !Array.isArray(root) ? (root as Record<string, unknown>).origin : undefined);
  // per-sample "source" field of the lab's own export
  objects.forEach(({ r }, i) => {
    if (typeof r.source === "string" && r.source && result.samples[i]) result.samples[i].source = r.source;
  });
  const notObjects = rows.length - objects.length;
  if (notObjects > 0) {
    result.issues.push({
      severity: "warning",
      code: "json-non-object-rows",
      count: notObjects,
      message: `${notObjects} Einträge im Array sind keine Objekte und wurden verworfen.`,
    });
    result.rejectedRows += notObjects;
    result.totalRows += notObjects;
  }
  // separate "references" array (Indooro Lab JSON)
  const refArr = root && typeof root === "object" && !Array.isArray(root) ? (root as Record<string, unknown>).references : undefined;
  if (Array.isArray(refArr)) {
    refArr.forEach((r, i) => {
      if (r && typeof r === "object" && !Array.isArray(r)) {
        result.refs.push(refFromJson(r as Record<string, unknown>, i + 1));
      } else {
        result.rejectedRows++;
      }
    });
    result.totalRows += refArr.length;
  }
  if (root && typeof root === "object" && !Array.isArray(root)) {
    const o = root as Record<string, unknown>;
    result.suggested = { ...(result.suggested ?? {}) };
    if (typeof o.runName === "string" && o.runName) result.suggested.runName = o.runName;
    if (typeof o.name === "string" && o.name && !result.suggested.runName) result.suggested.runName = o.name;
    if (typeof o.kind === "string" && KIND_ALIASES[o.kind.toLowerCase()]) result.suggested.kind = KIND_ALIASES[o.kind.toLowerCase()];
    if (Object.keys(result.suggested).length === 0) result.suggested = undefined;
    // top-level deviceId applies to samples without their own
    if (typeof o.deviceId === "string" && o.deviceId) {
      for (const s of result.samples) s.deviceId ??= o.deviceId as string;
    }
  }
  // JSON without explicit references array: references are collapsed rows (long format); lab refs are not repeated
  result.collapseRepeatedRefs = true;
  return result;
}

/* ------------------------------------------------------------------ */
/* Indooro recording (JSON Lines)                                      */
/* ------------------------------------------------------------------ */

const SOURCE_SCALAR_KEYS = [
  "kind", "generator", "version", "seed", "scenarioId", "parameterHash",
  "datasetId", "licence", "doi", "url", "citation", "converter", "archiveSha256",
] as const;

/** Scalar fields of a `/3` provenance block (the format validators own the patterns; the Lab shows what is declared). */
function summarizeSource(raw: unknown): Record<string, string | number> | undefined {
  if (!raw || typeof raw !== "object" || Array.isArray(raw)) return undefined;
  const source = raw as Record<string, unknown>;
  const out: Record<string, string | number> = {};
  for (const key of SOURCE_SCALAR_KEYS) {
    const v = source[key];
    if (typeof v === "string" && v !== "") out[key] = v.slice(0, 400);
    else if (typeof v === "number" && Number.isFinite(v)) out[key] = v;
  }
  return Object.keys(out).length > 0 ? out : undefined;
}

function sourceMessage(source: Record<string, string | number>): string {
  if (source.kind === "simulator") {
    return `Quelle: Simulator ${source.generator ?? "–"} ${source.version ?? ""}, Seed ${source.seed ?? "–"}, Szenario ${source.scenarioId ?? "–"}.`.replace(/\s+,/g, ",");
  }
  if (source.kind === "dataset") {
    return `Quelle: Datensatz ${source.datasetId ?? "–"}, Lizenz ${source.licence ?? "–"}${source.doi ? `, DOI ${source.doi}` : ""}.`;
  }
  return `Quelle: ${Object.entries(source).map(([k, v]) => `${k} ${v}`).join(", ")}.`;
}

const ORIGIN_FROM_RECORDING: Record<RecordingOrigin, DataOrigin> = {
  measured: "real",
  simulated: "simulated",
  external: "external",
  unknown: "unknown",
};

/**
 * Origin of an Indooro recording (recording/README.md, shared table recording/schema/origin-resolution.json).
 * Only an explicit `origin` in a session line that is not `indooro-recording/2` counts; `/2`, a missing session and a
 * missing origin resolve to `unknown`. The file name never matters. A declared value that is not `measured`,
 * `external` or `simulated` (including the reader-only value `unknown`) is `"error"`: nothing may be guessed.
 */
export function resolveRecordingOrigin(
  session: { schema?: string; origin?: unknown } | null | undefined,
  _fileName?: string | null,
): RecordingOrigin | "error" {
  if (!session || session.schema === "indooro-recording/2" || session.origin === undefined) return "unknown";
  const declared = session.origin;
  return declared === "measured" || declared === "external" || declared === "simulated" ? declared : "error";
}

function parseJsonlFile(text: string, fileName: string): ParsedFile {
  const lines = stripBom(text).split(/\r?\n/);
  const samples: RawSample[] = [];
  const refs: RawRef[] = [];
  const contLines: RawRef[] = [];
  const coll = new IssueCollector();
  const counts: Record<string, number> = {};
  const scanPairs = new Map<string, number>();
  let scanCount = 0;
  let total = 0;
  let rejected = 0;
  let layoutInfo: ImportOutcome["layoutInfo"];
  const layoutVariants = new Set<string>();
  let session:
    | {
        schema?: string; app?: string; deviceModel?: string; os?: string; scenario?: string; role?: RunRole;
        origin?: unknown; receiver?: string; source?: Record<string, string | number>; shadowMode?: boolean;
      }
    | undefined;
  let syncCount = 0;
  let shadowCount = 0;

  lines.forEach((line, idx) => {
    if (line.trim() === "") return;
    total++;
    const row = idx + 1;
    let o: Record<string, unknown>;
    try {
      const parsed = JSON.parse(line) as unknown;
      if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) throw new Error("kein Objekt");
      o = parsed as Record<string, unknown>;
    } catch {
      rejected++;
      coll.add("jsonl-parse-error", "warning", row, (n) => `${n} Zeilen sind kein gültiges JSON-Objekt und wurden verworfen.`);
      return;
    }
    const type = typeof o.type === "string" ? o.type : "";
    counts[type || "(ohne type)"] = (counts[type || "(ohne type)"] ?? 0) + 1;
    switch (type) {
      case "measurement": {
        const b = o.beacon;
        samples.push({
          row,
          t: o.t,
          beaconId: typeof b === "string" ? b : typeof b === "number" ? String(b) : null,
          rssi: o.rssi,
          source: typeof o.source === "string" && o.source ? o.source : "rssi",
        });
        break;
      }
      case "truth": {
        // indooro-recording/2: optional marker name (M1…M999) becomes the reference label
        // indooro-recording/3: `kind` "continuous" lines are a position track of a simulator or dataset, never markers;
        // marker-based metrics ignore them (spec "Truth kind"); they are collected separately and kept as a
        // continuous truth track only for simulated or external recordings (decided after the session line is known)
        if (o.kind === "continuous") {
          contLines.push({ row, t: o.t, x: o.x, y: o.y });
          break;
        }
        const marker = typeof o.marker === "string" && /^M[0-9]{1,3}$/.test(o.marker) ? o.marker : undefined;
        if (typeof o.marker === "string" && !marker) {
          coll.add("invalid-marker", "warning", row, (n) => `${n} Referenzzeilen mit ungültigem Marker-Namen (erwartet M1…M999); der Name wurde ignoriert, die Position übernommen.`);
        }
        refs.push({ row, t: o.t, x: o.x, y: o.y, label: marker });
        break;
      }
      case "session": {
        if (session) {
          coll.add("multiple-sessions", "warning", row, (n) => `${n} weitere „session“-Zeilen gefunden – es gilt nur die erste. Wurden Aufnahmen zusammengefügt?`);
          break;
        }
        session = {
          schema: typeof o.schema === "string" ? o.schema : undefined,
          app: typeof o.app === "string" ? o.app : undefined,
          deviceModel: typeof o.deviceModel === "string" ? o.deviceModel : undefined,
          os: typeof o.os === "string" ? o.os : undefined,
          scenario: typeof o.scenario === "string" && /^S[1-4]$/.test(o.scenario) ? o.scenario : undefined,
          role: o.role === "calibration" || o.role === "evaluation" || o.role === "exploration" ? o.role : undefined,
          origin: "origin" in o ? o.origin : undefined,
          receiver: typeof o.receiver === "string" ? o.receiver : undefined,
          source: summarizeSource(o.source),
          shadowMode: typeof o.shadowMode === "boolean" ? o.shadowMode : undefined,
        };
        break;
      }
      case "sync":
        syncCount++;
        break;
      case "shadow":
        shadowCount++;
        break;
      case "layout": {
        const info = {
          layoutId: typeof o.layoutId === "string" ? o.layoutId : undefined,
          revision: typeof o.revision === "number" ? o.revision : undefined,
          shopName: typeof o.shopName === "string" ? o.shopName : undefined,
        };
        layoutVariants.add(JSON.stringify(info));
        layoutInfo ??= Object.fromEntries(Object.entries(info).filter(([, v]) => v !== undefined));
        break;
      }
      case "scan": {
        scanCount++;
        const key = `${String(o.major)}-${String(o.minor)}`;
        scanPairs.set(key, (scanPairs.get(key) ?? 0) + 1);
        break;
      }
      case "step":
      case "heading":
      case "event":
        break;
      default:
        coll.add("unknown-line-type", "info", row, (n) => `${n} Zeilen mit unbekanntem oder fehlendem „type“ wurden ignoriert.`);
    }
  });

  const issues = coll.toIssues();
  if (scanCount > 0) {
    const pairs = [...scanPairs.entries()].map(([k, n]) => `${k} (${n}×)`);
    issues.push({
      severity: "info",
      code: "unmatched-ibeacon",
      count: scanCount,
      message:
        `Nicht zugeordnete iBeacons (unmatched iBeacon major-minor): ${pairs.slice(0, 5).join(", ")}${pairs.length > 5 ? ", …" : ""} – ` +
        `${scanCount} Scan-Zeilen. Sie gehören zu keinem Beacon des Layouts und wurden nicht als Messwerte übernommen.`,
    });
  }
  const ignored = (["step", "heading", "event"] as const).filter((k) => counts[k]);
  if (ignored.length > 0) {
    issues.push({
      severity: "info",
      code: "ignored-lines",
      count: ignored.reduce((a, k) => a + counts[k], 0),
      message:
        `Ignoriert (nicht relevant für die RSSI-Auswertung): ${ignored.map((k) => `${counts[k]}× ${k}`).join(", ")}.`,
    });
  }
  let suggested: ImportOutcome["suggested"];
  const transformations: string[] = [];
  const resolved = resolveRecordingOrigin(session, fileName);
  const recordingOrigin: RecordingOrigin | undefined = resolved === "error" ? undefined : resolved;
  const trackAccepted = resolved === "simulated" || resolved === "external";
  if (contLines.length > 0 && !trackAccepted) {
    const measured = resolved === "measured";
    issues.push({
      severity: measured ? "warning" : "info",
      code: "continuous-truth-ignored",
      count: contLines.length,
      rows: contLines.slice(0, 5).map((l) => l.row),
      message: measured
        ? `${contLines.length} kontinuierliche Wahrheitszeilen (kind continuous) in einer gemessenen Aufnahme wurden nicht verwendet: Eine gemessene Aufnahme hat keine kontinuierliche Wahrheit, die Zeilen würden sonst als Referenz durchgehen, die niemand gemessen hat.`
        : `${contLines.length} kontinuierliche Wahrheitszeilen (kind continuous) wurden nicht verwendet: Die Herkunft der Aufnahme ist nicht als simuliert oder extern erklärt (Format /3 mit origin simulated oder external nötig).`,
    });
  }
  if (resolved === "error" && session) {
    issues.push({
      severity: "error",
      code: "unknown-recording-origin",
      message: `Unbekannter Herkunftswert „${String(session.origin)}“ im Feld origin der session-Zeile (erlaubt: measured, external, simulated). Die Aufnahme wird nicht importiert; die Herkunft wird nie geraten.`,
    });
  }
  if (session) {
    suggested = {};
    if (session.role) suggested.role = session.role;
    if (session.scenario) suggested.kind = session.scenario === "S1" ? "stationary" : "walk";
    const device = [session.deviceModel ?? session.receiver, session.os].filter(Boolean).join(" · ");
    if (device) suggested.deviceId = device;
    if (recordingOrigin) suggested.origin = ORIGIN_FROM_RECORDING[recordingOrigin];
    if (session.schema !== "indooro-recording/2" && session.schema !== "indooro-recording/3") {
      issues.push({ severity: "warning", code: "unknown-recording-schema", message: `Unbekannte Aufnahme-Version „${session.schema ?? "–"}“ – gelesen wie indooro-recording/3. Ergebnis prüfen.` });
    }
    const roleText = session.role === "calibration" ? "Kalibrierung" : session.role === "exploration" ? "Exploration" : "Evaluation";
    issues.push({
      severity: "info",
      code: "recording-session",
      message:
        `Aufnahme-Metadaten (${session.schema ?? "ohne Version"}): Gerät ${device || "–"}, App ${session.app ?? "–"}` +
        `${session.scenario ? `, Szenario ${session.scenario}` : ""}${session.role ? `, Rolle ${roleText}` : ""}${session.shadowMode ? ", Schattenmodus" : ""}. ` +
        "Rolle und Laufart wurden als Vorschlag übernommen und können vor der Übernahme geändert werden.",
    });
    transformations.push("„session“-Zeile gelesen: Gerät, Szenario und Rolle als Vorschläge übernommen (keine Messwerte).");
    if (session.source) {
      issues.push({ severity: "info", code: "recording-source", message: sourceMessage(session.source) });
      transformations.push("Herkunftsblock „source“ der session-Zeile gelesen (nur Anzeige, keine Messwerte).");
    }
  }
  if (recordingOrigin === "unknown") {
    suggested = { ...(suggested ?? {}), origin: "unknown" };
    issues.push({
      severity: "info",
      code: "recording-origin-unknown",
      message:
        "Herkunft UNBEKANNT: Die Aufnahme erklärt nicht ausdrücklich, dass sie gemessen wurde (Format /2, keine session-Zeile oder kein origin). " +
        "Sie zählt nicht als Messnachweis; der Dateiname spielt dabei keine Rolle.",
    });
  } else if (recordingOrigin) {
    issues.push({
      severity: "info",
      code: "recording-origin",
      message: `Herkunft laut session-Zeile: ${recordingOrigin === "measured" ? "gemessen (Echtdaten)" : recordingOrigin === "simulated" ? "SIMULIERT, nicht von echten Messungen" : "EXTERN, Daten eines Fremddatensatzes"}.`,
    });
  }
  if (suggested && Object.keys(suggested).length === 0) suggested = undefined;
  if (shadowCount > 0) {
    issues.push({
      severity: "info",
      code: "shadow-lines",
      count: shadowCount,
      message: `${shadowCount} Schatten-Zeile(n) (shadow) wurden nicht als Messwerte importiert; sie halten nur den Vergleich von alter und neuer Pipeline fest.`,
    });
  }
  if (syncCount > 0) {
    issues.push({
      severity: "info",
      code: "sync-markers",
      count: syncCount,
      message: `${syncCount} Sync-Marke(n) zur Zuordnung externer Referenzen (z. B. Video) gefunden. Sie sind keine Messwerte und wurden nicht übernommen.`,
    });
  }
  if (layoutVariants.size > 1) {
    issues.push({
      severity: "warning",
      code: "layout-changed",
      count: layoutVariants.size,
      message: "Die Aufzeichnung enthält mehrere unterschiedliche Layout-Zeilen (Layout wurde während der Aufnahme gewechselt?). Es wird nur die erste verwendet.",
    });
  }
  return {
    samples,
    refs,
    ...(trackAccepted && contLines.length > 0 ? { track: contLines } : {}),
    issues,
    transformations: [
      "Indooro-Aufzeichnung (JSON Lines) gelesen: „measurement“ → RSSI-Messwerte, „truth“ → Referenzpunkte (Langdruck-Markierungen in Layout-Einheiten; Marker-Name → Label).",
      ...transformations,
    ],
    suggested,
    totalRows: total,
    rejectedRows: rejected,
    convertDecimalComma: false,
    collapseRepeatedRefs: false,
    layoutInfo,
    ...(recordingOrigin ? { recordingOrigin } : {}),
    ...(session?.source ? { recordingSource: session.source } : {}),
  };
}

/* ------------------------------------------------------------------ */
/* Finalisation: numbers, time, rejection, ordering, validation        */
/* ------------------------------------------------------------------ */

export async function runImport(args: {
  fileName: string;
  text: string;
  mapping?: ColumnMapping;
  knownBeaconIds: string[];
  timeFormat?: TimeFormatOption;
}): Promise<ImportOutcome> {
  const { fileName, text, knownBeaconIds } = args;
  const timeFormat: TimeFormatOption = args.timeFormat ?? "auto";
  const format = detectFormat(fileName, text);
  const sha256 = await sha256Hex(text);

  const parsed =
    format === "indooro-jsonl"
      ? parseJsonlFile(text, fileName)
      : format === "json"
        ? parseJsonFile(text, args.mapping)
        : parseCsvFile(text, args.mapping);

  const issues: DataIssue[] = [...parsed.issues];
  const transformations = [...parsed.transformations];
  const makeProvenance = (acceptedRows: number, rejectedRows: number): ImportProvenance => {
    const p: ImportProvenance = {
      fileName,
      format,
      importedAt: new Date().toISOString(),
      sha256,
      totalRows: parsed.totalRows,
      acceptedRows,
      rejectedRows,
      transformations,
      issues,
    };
    if (parsed.columnMapping) p.columnMapping = parsed.columnMapping;
    if (parsed.recordingOrigin) p.recordingOrigin = parsed.recordingOrigin;
    if (parsed.recordingSource) p.recordingSource = parsed.recordingSource;
    return p;
  };
  const failed = (): ImportOutcome => ({
    ok: false,
    samples: [],
    references: [],
    provenance: makeProvenance(0, parsed.rejectedRows),
    unknownBeaconIds: [],
    layoutInfo: parsed.layoutInfo,
    suggested: parsed.suggested,
  });

  if (hasBlockingError(issues)) return failed();

  const ctx: NumCtx = { convertComma: parsed.convertDecimalComma, converted: new Map(), rejected: new Map(), minus: new Map() };

  // ---- 1. time classification over samples AND references (one format per file)
  const sampleTimes = parsed.samples.map((s) => classifyTime(s.t, s.row, timeFormat, ctx));
  const refTimes = parsed.refs.map((r) =>
    r.sampleIndex !== undefined ? sampleTimes[r.sampleIndex] : classifyTime(r.t, r.row, timeFormat, ctx),
  );
  const kindCounts = new Map<TimeKind, number>();
  const kindRows = new Map<TimeKind, number[]>();
  const tally = (cells: TimeCell[], rows: number[]) => {
    cells.forEach((c, i) => {
      if (c.kind === "missing" || c.kind === "invalid") return;
      kindCounts.set(c.kind, (kindCounts.get(c.kind) ?? 0) + 1);
      const l = kindRows.get(c.kind) ?? [];
      if (l.length < 5) l.push(rows[i]);
      kindRows.set(c.kind, l);
    });
  };
  tally(sampleTimes, parsed.samples.map((s) => s.row));
  tally(
    refTimes.filter((_, i) => parsed.refs[i].sampleIndex === undefined),
    parsed.refs.filter((r) => r.sampleIndex === undefined).map((r) => r.row),
  );

  const trackTimes = (parsed.track ?? []).map((r) => classifyTime(r.t, r.row, timeFormat, ctx));
  tally(trackTimes, (parsed.track ?? []).map((r) => r.row));

  if (kindCounts.size > 1) {
    const parts = [...kindCounts.entries()].map(([k, n]) => `${n}× ${KIND_LABEL[k]} (z. B. Zeile ${kindRows.get(k)!.join(", ")})`);
    issues.push({
      severity: "error",
      code: "mixed-time-formats",
      count: kindCounts.size,
      message:
        `Die Zeitspalte mischt Formate: ${parts.join("; ")}. Der Import ist blockiert, weil die Zeitbasis sonst falsch wäre. ` +
        `Bitte die Datei bereinigen oder unter „Zeitformat“ ein Format erzwingen.`,
    });
    return failed();
  }
  const timeKind: TimeKind | undefined = [...kindCounts.keys()][0];
  let assumedUtcCount = 0;
  const toSeconds = (c: TimeCell): number => {
    if (c.kind === "epoch-ms") return c.value / 1000;
    if (c.assumedUtc) assumedUtcCount++;
    return c.value;
  };

  // ---- 2. samples: reject invalid rows (reported, never kept)
  const coll = new IssueCollector();
  const samples: RssiSample[] = [];
  for (let i = 0; i < parsed.samples.length; i++) {
    const raw = parsed.samples[i];
    const tc = sampleTimes[i];
    const beacon = typeof raw.beaconId === "string" ? raw.beaconId.trim() : "";
    const rssi = parseNum(raw.rssi, "rssi", raw.row, ctx);
    if (tc.kind === "missing" || beacon === "" || rssi === null) {
      coll.add("missing-value", "warning", raw.row, (n) => `${n} Zeilen mit fehlenden Werten (Zeit, Beacon oder RSSI leer) wurden verworfen.`);
      continue;
    }
    if (tc.kind === "invalid") {
      coll.add(
        "invalid-timestamp",
        "warning",
        raw.row,
        (n) => `${n} Zeilen mit nicht lesbarem Zeitstempel wurden verworfen (erwartet: Zahl in Sekunden/Millisekunden oder ISO-8601).`,
      );
      continue;
    }
    if (Number.isNaN(rssi)) {
      coll.add("rssi-not-numeric", "warning", raw.row, (n) => `${n} Zeilen mit nicht-numerischem RSSI (Text, „NaN“ o. Ä.) wurden verworfen.`);
      continue;
    }
    if (rssi < RSSI_MIN || rssi > RSSI_MAX) {
      coll.add(
        "rssi-out-of-range",
        "warning",
        raw.row,
        (n) =>
          `${n} Zeilen mit RSSI außerhalb von ${RSSI_MIN} bis ${RSSI_MAX} dBm wurden verworfen ` +
          `(RSSI 0 bedeutet bei CoreLocation „unbekannt“, positive Werte sind unplausibel).`,
      );
      continue;
    }
    const s: RssiSample = { t: toSeconds(tc), beaconId: beacon, rssi, source: raw.source, sourceRow: raw.row };
    if (raw.deviceId) s.deviceId = raw.deviceId;
    samples.push(s);
  }

  // ---- 3. references
  let references: ReferencePoint[] = [];
  const refColl = new IssueCollector();
  for (let i = 0; i < parsed.refs.length; i++) {
    const raw = parsed.refs[i];
    const tc = refTimes[i];
    const x = parseNum(raw.x, "refX", raw.row, ctx);
    const y = parseNum(raw.y, "refY", raw.row, ctx);
    if (tc.kind === "missing" || tc.kind === "invalid" || x === null || y === null || Number.isNaN(x) || Number.isNaN(y)) {
      refColl.add(
        "reference-invalid",
        "warning",
        raw.row,
        (n) => `${n} Referenzpunkte mit fehlender/ungültiger Zeit oder Position (x, y) wurden verworfen.`,
      );
      continue;
    }
    const r: ReferencePoint = { t: toSeconds(tc), position: { x, y }, sourceRow: raw.row };
    if (raw.label) r.label = raw.label;
    references.push(r);
  }
  issues.push(...coll.toIssues(), ...refColl.toIssues());

  // ---- 3b. continuous truth track (simulated / external recordings only; never part of the references)
  let track: ReferencePoint[] | undefined;
  if (parsed.track && parsed.track.length > 0) {
    const trackColl = new IssueCollector();
    const pts: ReferencePoint[] = [];
    parsed.track.forEach((raw, i) => {
      const tc = trackTimes[i];
      const x = parseNum(raw.x, "refX", raw.row, ctx);
      const y = parseNum(raw.y, "refY", raw.row, ctx);
      if (tc.kind === "missing" || tc.kind === "invalid" || x === null || y === null || Number.isNaN(x) || Number.isNaN(y)) {
        trackColl.add("continuous-truth-invalid", "warning", raw.row, (n) => `${n} kontinuierliche Wahrheitszeilen mit fehlender/ungültiger Zeit oder Position (x, y) wurden verworfen.`);
        return;
      }
      pts.push({ t: toSeconds(tc), position: { x, y }, sourceRow: raw.row });
    });
    issues.push(...trackColl.toIssues());
    if (pts.length > 0) {
      track = pts.some((p, i) => i > 0 && p.t < pts[i - 1].t) ? pts.slice().sort((a, b) => a.t - b.t) : pts;
      let dup = 0;
      for (let i = 1; i < track.length; i++) if (track[i].t === track[i - 1].t) dup++;
      issues.push({
        severity: "info",
        code: "continuous-truth",
        count: track.length,
        message: `${track.length} kontinuierliche Wahrheitszeilen (kind continuous) wurden als Wahrheitsspur übernommen, nicht als Referenzpunkte oder Marker (Marker-Zahl und Marker-Metriken bleiben unverändert). Wahrheit eines Simulators oder Datensatzes, keine Messung.`,
      });
      if (dup > 0) {
        issues.push({
          severity: "info",
          code: "continuous-truth-duplicate-time",
          count: dup,
          message: `${dup} Punkte der Wahrheitsspur haben dieselbe Zeit wie ihr Vorgänger; sie bleiben erhalten (genauer Treffer: erster Punkt, dazwischen: Interpolation zum nächsten Punkt).`,
        });
      }
      transformations.push(`${track.length} kontinuierliche Wahrheitspunkte als Wahrheitsspur übernommen (nicht als Referenzpunkte).`);
    }
  }

  // ---- 4. decimal comma / unicode minus reports
  for (const [field, n] of ctx.converted) {
    issues.push({
      severity: "info",
      code: "decimal-comma-converted",
      count: n,
      message:
        `Spalte „${field}“: ${n} Werte mit Dezimalkomma wurden in Dezimalpunkt umgewandelt (Trennzeichen „;“, deutsches Zahlenformat). ` +
        `Stichprobe prüfen.`,
    });
    transformations.push(`Dezimalkomma → Dezimalpunkt in Feld „${field}“ (${n} Werte, Trennzeichen „;“).`);
  }
  for (const [field, r] of ctx.rejected) {
    issues.push({
      severity: "error",
      code: "decimal-comma-unconverted",
      count: r.count,
      rows: r.rows,
      message:
        `Feld „${field}“: ${r.count} Werte enthalten ein Dezimalkomma (z. B. „−72,5“), das Trennzeichen der Datei ist aber nicht „;“. ` +
        `Eine automatische Umwandlung wäre mehrdeutig und unterbleibt (z. B. Zeile ${r.rows.join(", ")}). ` +
        `Bitte mit Semikolon als Trennzeichen exportieren oder Dezimalpunkte verwenden.`,
    });
  }
  for (const [field, n] of ctx.minus) {
    transformations.push(`Unicode-Minuszeichen „−“ → „-“ in Feld „${field}“ (${n} Werte).`);
  }

  // ---- 5. time transformations
  if (timeKind === "epoch-ms") transformations.push("Zeitstempel: Epoch-Millisekunden → Sekunden (÷ 1000).");
  if (timeKind === "iso") {
    transformations.push("Zeitstempel: ISO-8601-Text → Epoch-Sekunden.");
    if (assumedUtcCount > 0) {
      transformations.push(`ISO-Zeitstempel ohne Zeitzone (${assumedUtcCount} Werte): UTC angenommen.`);
    }
  }
  if (timeKind === "relative") {
    issues.push({
      severity: "info",
      code: "relative-time",
      message: "Zeitstempel wurden als relative Sekunden (seit Messbeginn) interpretiert; es gibt keinen absoluten Zeitbezug.",
    });
    const msHint = relativeTimeLooksLikeMilliseconds(samples);
    if (msHint) {
      issues.push({ severity: "warning", code: "possible-milliseconds", message: msHint });
    }
  }

  // ---- 6. rejection accounting
  const accepted = samples.length + references.length;
  const rejectedRows = parsed.rejectedRows + (parsed.samples.length - samples.length) + (parsed.refs.length - references.length);
  if (rejectedRows > 0) {
    transformations.push(`${rejectedRows} ungültige Zeilen verworfen (Details unter Hinweise).`);
  }
  const rejectedFrac = parsed.samples.length > 0 ? (parsed.samples.length - samples.length) / parsed.samples.length : 0;
  if (rejectedFrac > 0.2 && samples.length > 0) {
    issues.push({
      severity: "warning",
      code: "many-rows-rejected",
      message: `${(rejectedFrac * 100).toFixed(0)} % der Messzeilen wurden verworfen – Format und Spaltenzuordnung prüfen.`,
    });
  }
  if (samples.length === 0) {
    issues.push({
      severity: "error",
      code: "no-valid-samples",
      message: "Keine einzige gültige Messzeile gefunden – der Import wird nicht angelegt. Spaltenzuordnung, Zeitformat und Dezimaltrennzeichen prüfen.",
    });
    return { ...failed(), provenance: makeProvenance(0, rejectedRows) };
  }

  // ---- 7. validation (reports), then documented ordering / duplicate removal
  issues.push(...validateSamples(samples, knownBeaconIds));

  let ordered = samples;
  let unsorted = false;
  for (let i = 1; i < ordered.length; i++) {
    if (ordered[i].t < ordered[i - 1].t) {
      unsorted = true;
      break;
    }
  }
  if (unsorted) {
    ordered = samples.slice().sort((a, b) => a.t - b.t);
    transformations.push(`${samples.length} Messwerte stabil nach Zeitstempel aufsteigend sortiert (Eingabe war unsortiert).`);
  }
  const seen = new Set<string>();
  const deduped: RssiSample[] = [];
  for (const s of ordered) {
    const key = `${s.t}|${s.beaconId}|${s.rssi}|${s.deviceId ?? ""}`;
    if (seen.has(key)) continue;
    seen.add(key);
    deduped.push(s);
  }
  if (deduped.length < ordered.length) {
    const removed = ordered.length - deduped.length;
    transformations.push(`${removed} exakte Duplikate (gleiche Zeit, Beacon, RSSI, Gerät) entfernt; jeweils erstes Vorkommen behalten.`);
    const frac = removed / ordered.length;
    if (frac > 0.05) {
      issues.push({
        severity: "warning",
        code: "many-duplicates",
        count: removed,
        message: `${(frac * 100).toFixed(1)} % der Messwerte waren exakte Duplikate und wurden entfernt. Bei grober Zeitauflösung (z. B. ganze Sekunden) können das echte, gleich starke Pakete sein – die Abtastrate sinkt dann künstlich. Zeitauflösung der Quelle prüfen.`,
      });
    }
  }

  // references: collapse exact repeats (long format repeats the reference on every beacon row), sort
  if (parsed.collapseRepeatedRefs && references.length > 0) {
    const refSeen = new Set<string>();
    const collapsed: ReferencePoint[] = [];
    for (const r of references) {
      const key = `${r.t}|${r.position.x}|${r.position.y}|${r.label ?? ""}`;
      if (refSeen.has(key)) continue;
      refSeen.add(key);
      collapsed.push(r);
    }
    if (collapsed.length < references.length) {
      transformations.push(
        `${references.length - collapsed.length} identische Referenz-Wiederholungen (gleiche Zeit/Position in mehreren Messzeilen) zu je einem Referenzpunkt zusammengefasst.`,
      );
    }
    references = collapsed;
  }
  let refUnsorted = false;
  for (let i = 1; i < references.length; i++) {
    if (references[i].t < references[i - 1].t) {
      refUnsorted = true;
      break;
    }
  }
  if (refUnsorted) {
    references = references.slice().sort((a, b) => a.t - b.t);
    transformations.push("Referenzpunkte stabil nach Zeit sortiert (Eingabe war unsortiert).");
    issues.push({ severity: "warning", code: "reference-unsorted", message: "Referenzpunkte waren zeitlich nicht sortiert; sie wurden sortiert (siehe Transformationen)." });
  }
  if (references.length === 0 && !track) issues.push(missingReferencesIssue());

  const unknown = [...new Set(deduped.map((s) => s.beaconId))].filter((id) => !knownBeaconIds.includes(id)).sort();

  const ok = !hasBlockingError(issues);
  return {
    ok,
    samples: deduped,
    references,
    ...(track ? { continuousTruth: track } : {}),
    provenance: makeProvenance(accepted, rejectedRows),
    unknownBeaconIds: unknown,
    layoutInfo: parsed.layoutInfo,
    suggested: parsed.suggested,
  };
}
