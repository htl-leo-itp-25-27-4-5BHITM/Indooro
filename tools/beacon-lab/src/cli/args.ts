/**
 * Argument parsing of the headless Lab CLI. Hand-written (no dependency). Pure: no file access, no process access.
 * Every problem raises nothing – `parseArgs` returns `{ ok: false, error }` so the caller can print usage and exit 1.
 */
import { DEFAULT_POSITIONING_CONFIG } from "../core/defaults";
import type { AlgorithmId, PositioningConfig, ReferenceMatching, RunKind } from "../core/types";
import { ALGORITHMS } from "../positioning/algorithms";
import type { GateSpec } from "./gates";
import { DATA_ORIGINS, type CliOrigin } from "./origins";

/** Raised for problems that are the caller's fault (exit code 1). */
export class CliUsageError extends Error {
  constructor(message: string) {
    super(message);
    this.name = "CliUsageError";
  }
}

export interface CliOptions {
  help: boolean;
  recording?: string;
  layout?: string;
  demoPlan: boolean;
  calibration: string[];
  /** only set when given explicitly; otherwise the config (file or default) decides */
  algorithm?: AlgorithmId;
  config?: string;
  matching: ReferenceMatching;
  toleranceSec: number;
  kind?: RunKind;
  origin?: CliOrigin;
  rssiAt1m?: number;
  exponent?: number;
  metersPerUnit?: number;
  confirmScale?: string;
  out?: string;
  format: "json" | "csv";
  includeEstimates: boolean;
  /** normalised ISO timestamp */
  now?: string;
  gitCommit?: string;
  gates: GateSpec[];
}

export type ParseResult = { ok: true; options: CliOptions } | { ok: false; error: string };

type FlagKind = "bool" | "value" | "repeat";
interface FlagDef {
  name: string;
  kind: FlagKind;
  arg?: string;
  help: string;
}

/** Single source of the flag list: parser and usage text. */
export const FLAGS: FlagDef[] = [
  { name: "recording", kind: "value", arg: "DATEI", help: "Aufzeichnung (Indooro JSON Lines, Lab-JSON oder CSV). Pflicht." },
  { name: "layout", kind: "value", arg: "DATEI", help: "Indooro-Layout-JSON (Grundriss und Beacons)." },
  { name: "demo-plan", kind: "bool", help: "Statt --layout: eingebauter fiktiver Demo-Markt (synthetisch)." },
  { name: "calibration", kind: "repeat", arg: "DATEI", help: "Kalibrierungsaufzeichnung für kNN-Fingerprinting (mehrfach erlaubt)." },
  { name: "algorithm", kind: "value", arg: "ID", help: `Algorithmus: ${Object.keys(ALGORITHMS).join(", ")} (Standard: weighted-centroid).` },
  { name: "config", kind: "value", arg: "DATEI", help: "JSON-Objekt mit Überschreibungen der PositioningConfig (strikt: unbekannte Schlüssel sind ein Fehler)." },
  { name: "matching", kind: "value", arg: "MODUS", help: "Referenzzuordnung: hold-or-nearest (Standard) oder interpolate." },
  { name: "tolerance-sec", kind: "value", arg: "SEK", help: "Zeittoleranz der Referenzzuordnung in Sekunden (Standard: 1)." },
  { name: "kind", kind: "value", arg: "ART", help: "Laufart: stationary oder walk (Standard: Vorschlag der Datei, sonst walk)." },
  { name: "origin", kind: "value", arg: "HERKUNFT", help: `Datenherkunft: ${DATA_ORIGINS.join(" oder ")} (Standard: Vorschlag der Datei, dann Dateiname, dann unknown).` },
  { name: "rssi-at-1m", kind: "value", arg: "DBM", help: "Manuelles Pfadverlustmodell: RSSI bei 1 m (nur zusammen mit --exponent)." },
  { name: "exponent", kind: "value", arg: "N", help: "Manuelles Pfadverlustmodell: Exponent (nur zusammen mit --rssi-at-1m)." },
  { name: "meters-per-unit", kind: "value", arg: "ZAHL", help: "Meter pro Layout-Einheit (ersetzt den Standardmaßstab 1; bleibt unbestätigt ohne --confirm-scale)." },
  { name: "confirm-scale", kind: "value", arg: "NOTIZ", help: "Maßstab bestätigen; die Notiz (wie vor Ort geprüft) ist Pflicht und darf nicht leer sein. Erst dann sind Ergebnisse in Metern." },
  { name: "out", kind: "value", arg: "DATEI", help: "Ergebnis in diese Datei schreiben statt nach stdout." },
  { name: "format", kind: "value", arg: "FORMAT", help: "json (Standard) oder csv (eine Zeile, wie der CSV-Export des Labs)." },
  { name: "include-estimates", kind: "bool", help: "Schätzungen je Epoche in das JSON aufnehmen." },
  { name: "now", kind: "value", arg: "ISO", help: "Feste Uhrzeit (ISO 8601, z. B. 2026-01-01T00:00:00.000Z) für byte-identische Ausgabe." },
  { name: "git-commit", kind: "value", arg: "HASH", help: "Commit-Hash, der in tool.gitCommit eingetragen wird." },
  { name: "max-median", kind: "value", arg: "ZAHL", help: "Gate: Median-Fehler höchstens ZAHL (in der Einheit des Ergebnisses, LE oder m)." },
  { name: "max-p90", kind: "value", arg: "ZAHL", help: "Gate: P90-Fehler höchstens ZAHL (in der Einheit des Ergebnisses)." },
  { name: "max-failure-rate", kind: "value", arg: "0..1", help: "Gate: Ausfallrate höchstens dieser Anteil." },
  { name: "min-within3", kind: "value", arg: "0..1", help: "Gate: Anteil der Epochen mit Fehler ≤ 3 (Einheit des Ergebnisses) mindestens dieser Wert." },
  { name: "min-epochs", kind: "value", arg: "N", help: "Gate: mindestens N Epochen mit Referenz (ganze Zahl)." },
  { name: "help", kind: "bool", help: "Diese Hilfe anzeigen." },
];

export function usageText(): string {
  const width = Math.max(...FLAGS.map((f) => (f.name.length + (f.arg ? f.arg.length + 1 : 0))));
  const lines = FLAGS.map((f) => {
    const left = `--${f.name}${f.arg ? ` ${f.arg}` : ""}`;
    return `  ${left.padEnd(width + 4)}${f.help}`;
  });
  return [
    "Indooro Positioning Lab – Kommandozeile (Lab-Näherungen, keine Entscheidungsgrundlage)",
    "",
    "Aufruf: npm run cli -- evaluate --recording DATEI (--layout DATEI | --demo-plan) [Optionen]",
    "",
    "Optionen:",
    ...lines,
    "",
    "Exit-Codes: 0 ok, 1 Aufruffehler, 2 Datenfehler, 3 Datenleck (Leakage), 4 Gate nicht erfüllt.",
    "Ergebnis auf stdout (oder --out), Meldungen auf stderr.",
    "",
  ].join("\n");
}

const MATCHING: ReferenceMatching[] = ["hold-or-nearest", "interpolate"];
const KINDS: RunKind[] = ["stationary", "walk"];

function num(flag: string, raw: string): number {
  if (raw.trim() === "") throw new CliUsageError(`--${flag}: Zahl erwartet, leerer Wert erhalten.`);
  const n = Number(raw);
  if (!Number.isFinite(n)) throw new CliUsageError(`--${flag}: Zahl erwartet, erhalten „${raw}“.`);
  return n;
}

function oneOf<T extends string>(flag: string, raw: string, allowed: readonly T[]): T {
  if (!(allowed as readonly string[]).includes(raw)) throw new CliUsageError(`--${flag}: erlaubt sind ${allowed.join(", ")}, erhalten „${raw}“.`);
  return raw as T;
}

export function parseArgs(argv: string[]): ParseResult {
  try {
    return { ok: true, options: parse(argv) };
  } catch (e) {
    if (e instanceof CliUsageError) return { ok: false, error: e.message };
    throw e;
  }
}

function parse(argv: string[]): CliOptions {
  const raw = new Map<string, string[]>();
  const bools = new Set<string>();
  let command: string | undefined;
  const defs = new Map(FLAGS.map((f) => [f.name, f]));

  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (!a.startsWith("--")) {
      if (command === undefined) {
        command = a;
        continue;
      }
      throw new CliUsageError(`Unerwartetes Argument „${a}“.`);
    }
    const eq = a.indexOf("=");
    const name = eq >= 0 ? a.slice(2, eq) : a.slice(2);
    const def = defs.get(name);
    if (!def) throw new CliUsageError(`Unbekannte Option „--${name}“.`);
    if (def.kind === "bool") {
      if (eq >= 0) throw new CliUsageError(`--${name} erwartet keinen Wert.`);
      bools.add(name);
      continue;
    }
    let value: string;
    if (eq >= 0) value = a.slice(eq + 1);
    else {
      if (i + 1 >= argv.length) throw new CliUsageError(`--${name} erwartet einen Wert.`);
      value = argv[++i];
    }
    const list = raw.get(name) ?? [];
    if (def.kind === "value" && list.length > 0) throw new CliUsageError(`--${name} darf nur einmal angegeben werden.`);
    list.push(value);
    raw.set(name, list);
  }

  const help = bools.has("help");
  const first = (name: string): string | undefined => raw.get(name)?.[0];
  const options: CliOptions = {
    help,
    demoPlan: bools.has("demo-plan"),
    calibration: raw.get("calibration") ?? [],
    matching: "hold-or-nearest",
    toleranceSec: 1,
    format: "json",
    includeEstimates: bools.has("include-estimates"),
    gates: [],
  };
  if (help) return options;

  if (command !== "evaluate") {
    throw new CliUsageError(command === undefined ? "Kommando fehlt: erwartet wird „evaluate“." : `Unbekanntes Kommando „${command}“ (erwartet: evaluate).`);
  }

  for (const f of ["recording", "layout", "config", "out", "git-commit"] as const) {
    const v = first(f);
    if (v !== undefined && v.trim() === "") throw new CliUsageError(`--${f}: Wert darf nicht leer sein.`);
  }
  for (const f of options.calibration) if (f.trim() === "") throw new CliUsageError("--calibration: Wert darf nicht leer sein.");

  options.recording = first("recording");
  if (!options.recording) throw new CliUsageError("--recording ist erforderlich.");
  options.layout = first("layout");
  if (options.layout && options.demoPlan) throw new CliUsageError("--layout und --demo-plan schließen sich aus.");
  if (!options.layout && !options.demoPlan) throw new CliUsageError("Grundriss fehlt: --layout DATEI oder --demo-plan angeben.");

  if (first("algorithm") !== undefined) options.algorithm = oneOf("algorithm", first("algorithm")!, Object.keys(ALGORITHMS) as AlgorithmId[]);
  options.config = first("config");
  if (first("matching") !== undefined) options.matching = oneOf("matching", first("matching")!, MATCHING);
  if (first("tolerance-sec") !== undefined) {
    options.toleranceSec = num("tolerance-sec", first("tolerance-sec")!);
    if (options.toleranceSec < 0) throw new CliUsageError("--tolerance-sec darf nicht negativ sein.");
  }
  if (first("kind") !== undefined) options.kind = oneOf("kind", first("kind")!, KINDS);
  if (first("origin") !== undefined) options.origin = oneOf("origin", first("origin")!, DATA_ORIGINS);

  const rssi = first("rssi-at-1m");
  const exp = first("exponent");
  if ((rssi === undefined) !== (exp === undefined)) {
    throw new CliUsageError(rssi === undefined ? "--exponent braucht auch --rssi-at-1m (halbes Pfadverlustmodell)." : "--rssi-at-1m braucht auch --exponent (halbes Pfadverlustmodell).");
  }
  if (rssi !== undefined && exp !== undefined) {
    options.rssiAt1m = num("rssi-at-1m", rssi);
    if (options.rssiAt1m >= 0) throw new CliUsageError("--rssi-at-1m muss negativ sein (dBm).");
    options.exponent = num("exponent", exp);
    if (options.exponent <= 0) throw new CliUsageError("--exponent muss größer als 0 sein.");
  }
  if (first("meters-per-unit") !== undefined) {
    options.metersPerUnit = num("meters-per-unit", first("meters-per-unit")!);
    if (options.metersPerUnit <= 0) throw new CliUsageError("--meters-per-unit muss größer als 0 sein.");
  }
  if (raw.has("confirm-scale")) {
    const note = first("confirm-scale")!;
    if (note.trim() === "") throw new CliUsageError("--confirm-scale braucht eine nicht leere Notiz (wie wurde der Maßstab vor Ort geprüft?).");
    options.confirmScale = note.trim();
  }
  options.out = first("out");
  if (first("format") !== undefined) options.format = oneOf("format", first("format")!, ["json", "csv"] as const);
  if (first("now") !== undefined) {
    const s = first("now")!;
    const d = new Date(s);
    if (!/^\d{4}-\d{2}-\d{2}T/.test(s) || Number.isNaN(d.getTime())) throw new CliUsageError(`--now: ISO-8601-Zeitstempel erwartet (z. B. 2026-01-01T00:00:00.000Z), erhalten „${s}“.`);
    options.now = d.toISOString();
  }
  options.gitCommit = first("git-commit");

  const gate = (flag: string, metric: GateSpec["metric"], op: GateSpec["op"], check: (n: number) => string | null) => {
    const v = first(flag);
    if (v === undefined) return;
    const n = num(flag, v);
    const problem = check(n);
    if (problem) throw new CliUsageError(`--${flag}: ${problem}`);
    options.gates.push({ metric, op, limit: n });
  };
  const nonNeg = (n: number) => (n < 0 ? "darf nicht negativ sein." : null);
  const unit01 = (n: number) => (n < 0 || n > 1 ? "erwartet einen Anteil zwischen 0 und 1." : null);
  gate("max-median", "median", "<=", nonNeg);
  gate("max-p90", "p90", "<=", nonNeg);
  gate("max-failure-rate", "failureRate", "<=", unit01);
  gate("min-within3", "within3", ">=", unit01);
  gate("min-epochs", "epochsWithTruth", ">=", (n) => (!Number.isInteger(n) || n < 0 ? "erwartet eine ganze Zahl ≥ 0." : null));
  return options;
}

/* ------------------------------------------------------------------ */
/* --config file                                                       */
/* ------------------------------------------------------------------ */

const FILTER_KINDS = ["none", "moving-average", "ema", "median", "trimmed-mean", "kalman"];
const TEMPORAL_KINDS = ["none", "ema", "kalman"];
const POSITIVE_KEYS = new Set(["stepSec", "windowSec", "staleSec"]);

/**
 * Merges a JSON override onto `base` (default: DEFAULT_POSITIONING_CONFIG). Strict: unknown keys, wrong types and
 * non-finite numbers raise CliUsageError naming the dotted key. Nothing is clamped.
 */
export function mergeConfigOverride(override: unknown, base: PositioningConfig = DEFAULT_POSITIONING_CONFIG): PositioningConfig {
  const merged = structuredClone(base);
  if (override === null || typeof override !== "object" || Array.isArray(override)) {
    throw new CliUsageError("--config: erwartet ein JSON-Objekt.");
  }
  apply(override as Record<string, unknown>, merged as unknown as Record<string, unknown>, base as unknown as Record<string, unknown>, "");
  return merged;
}

function apply(src: Record<string, unknown>, dst: Record<string, unknown>, ref: Record<string, unknown>, prefix: string): void {
  for (const [key, value] of Object.entries(src)) {
    const path = prefix ? `${prefix}.${key}` : key;
    if (!Object.prototype.hasOwnProperty.call(ref, key)) throw new CliUsageError(`--config: unbekannter Schlüssel „${path}“.`);
    const def = ref[key];
    if (def !== null && typeof def === "object") {
      if (value === null || typeof value !== "object" || Array.isArray(value)) throw new CliUsageError(`--config: „${path}“ erwartet ein Objekt.`);
      apply(value as Record<string, unknown>, dst[key] as Record<string, unknown>, def as Record<string, unknown>, path);
    } else if (typeof def === "number") {
      if (typeof value !== "number" || !Number.isFinite(value)) throw new CliUsageError(`--config: „${path}“ erwartet eine endliche Zahl.`);
      if (POSITIVE_KEYS.has(path) && value <= 0) throw new CliUsageError(`--config: „${path}“ muss größer als 0 sein.`);
      dst[key] = value;
    } else if (typeof def === "boolean") {
      if (typeof value !== "boolean") throw new CliUsageError(`--config: „${path}“ erwartet true oder false.`);
      dst[key] = value;
    } else if (typeof def === "string") {
      const allowed = path === "algorithm" ? Object.keys(ALGORITHMS) : path === "rssiFilter.kind" ? FILTER_KINDS : path === "temporal.kind" ? TEMPORAL_KINDS : null;
      if (typeof value !== "string" || (allowed && !allowed.includes(value))) {
        throw new CliUsageError(`--config: „${path}“ erwartet ${allowed ? `einen von ${allowed.join(", ")}` : "einen Text"}.`);
      }
      dst[key] = value;
    }
  }
}
