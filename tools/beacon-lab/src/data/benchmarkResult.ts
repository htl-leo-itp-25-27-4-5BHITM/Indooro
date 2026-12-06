import type { DataIssue } from "../core/types";

/**
 * Import of `indooro-benchmark-result/1` (tools/sim-lab/benchmark/schema/indooro-benchmark-result-1.schema.json).
 *
 * The Lab has no JSON Schema library and gets none, so the schema is checked by hand. The shared sample files
 * (`schema/samples/{valid,invalid}`) are the conformance test: exactly the files labelled valid are accepted.
 * Nothing is recomputed from the file; the numbers are the benchmark's.
 *
 * All numbers in such a file are `simulated` (or `external`); a result without `origin` is rejected.
 */
export const BENCHMARK_RESULT_SCHEMA = "indooro-benchmark-result/1";
const SCHEMA_PREFIX = "indooro-benchmark-result/";

export const SIMULATED_LABEL = "SIMULATED: model prediction on synthetic recordings, not a measurement of the real system.";

export type BenchmarkOrigin = "simulated" | "external" | "measured";
export type BenchmarkFamily = "matched" | "mismatched";

export interface BenchmarkStat {
  value: number | null;
  ci95: [number | null, number | null];
  n: number;
  sd?: number | null;
  min?: number | null;
  max?: number | null;
}
export type BenchmarkStatMap = Record<string, BenchmarkStat>;

export interface BenchmarkRun {
  seed: number;
  noFix: boolean;
  recovered?: boolean | null;
  metrics: Record<string, unknown> & { epochs: number; failureRate: number | null };
}

export interface BenchmarkCell {
  suite: string;
  layout: string;
  scenario: string;
  world: string;
  strategy: string;
  family: BenchmarkFamily;
  n: number;
  exploratory: boolean;
  runs: BenchmarkRun[];
  summary: BenchmarkStatMap;
}

export interface BenchmarkAggregate {
  strategy: string;
  scenario: string | null;
  family: BenchmarkFamily | null;
  metrics: BenchmarkStatMap;
  cells: number;
  runs: number;
  exploratory: boolean;
}

export interface BenchmarkComparison {
  a: string;
  b: string;
  scenario?: string | null;
  family?: string | null;
  difference?: string;
  metrics: BenchmarkStatMap;
}

export type AuditCheckId = "blind-input" | "no-shared-parameters" | "mismatch-margin" | "held-out" | "families" | "external-cross-check" | "labels";
export interface BenchmarkAuditCheck {
  id: AuditCheckId;
  passed?: boolean;
  status?: "present" | "missing";
  details?: unknown;
}

export interface BenchmarkResult {
  schema: typeof BENCHMARK_RESULT_SCHEMA;
  origin: BenchmarkOrigin;
  label: string;
  suite: string;
  corpus: { version: string; sha256: string };
  simlab: { version: string };
  replay: { binary: string; version?: string | null; sha256: string; provenance?: Record<string, unknown> | null };
  strategies: { id: string; pipelineRevision: string; configSha256: string }[];
  cells: BenchmarkCell[];
  aggregates: BenchmarkAggregate[];
  comparisons?: BenchmarkComparison[];
  audit: { checks: BenchmarkAuditCheck[] };
  warnings?: string[];
}

export interface BenchmarkImport {
  ok: boolean;
  result?: BenchmarkResult;
  issues: DataIssue[];
}

type Obj = Record<string, unknown>;
const isObj = (v: unknown): v is Obj => typeof v === "object" && v !== null && !Array.isArray(v);
const isNum = (v: unknown): v is number => typeof v === "number" && Number.isFinite(v);
const isNumOrNull = (v: unknown): boolean => v === null || isNum(v);
const isInt = (v: unknown, min = -Infinity): boolean => isNum(v) && Number.isInteger(v) && v >= min;
const isStr = (v: unknown): v is string => typeof v === "string";
const SHA = /^[0-9a-f]{64}$/;
const CHECK_IDS = ["blind-input", "no-shared-parameters", "mismatch-margin", "held-out", "families", "external-cross-check", "labels"];

/** Collects problems with their path; the code decides which `benchmark-*` issue they become. */
class Problems {
  list: { code: string; path: string; message: string }[] = [];
  add(code: string, path: string, message: string): void {
    this.list.push({ code, path, message });
  }
}

function noExtra(o: Obj, allowed: string[], path: string, code: string, p: Problems): void {
  for (const key of Object.keys(o)) if (!allowed.includes(key)) p.add(code, path, `unbekanntes Feld „${key}“ in ${path}`);
}

function checkStat(v: unknown, path: string, code: string, p: Problems): void {
  if (!isObj(v)) return p.add(code, path, `${path}: Objekt erwartet`);
  if (!("value" in v) || !isNumOrNull(v.value)) p.add(code, path, `${path}.value: Zahl oder null erwartet`);
  if (!Array.isArray(v.ci95) || v.ci95.length !== 2 || !v.ci95.every(isNumOrNull)) p.add(code, path, `${path}.ci95: zwei Zahlen oder null erwartet`);
  if (!isInt(v.n, 0)) p.add(code, path, `${path}.n: ganze Zahl >= 0 erwartet`);
  for (const key of ["sd", "min", "max"]) if (key in v && !isNumOrNull(v[key])) p.add(code, path, `${path}.${key}: Zahl oder null erwartet`);
}

function checkStatMap(v: unknown, path: string, code: string, p: Problems): void {
  if (!isObj(v)) return p.add(code, path, `${path}: Objekt erwartet`);
  for (const [k, stat] of Object.entries(v)) checkStat(stat, `${path}.${k}`, code, p);
}

function checkCell(v: unknown, path: string, p: Problems): void {
  const code = "benchmark-cell";
  if (!isObj(v)) return p.add(code, path, `${path}: Objekt erwartet`);
  const keys = ["suite", "layout", "scenario", "world", "strategy", "family", "n", "exploratory", "runs", "summary"];
  noExtra(v, keys, path, code, p);
  for (const k of keys) if (!(k in v)) p.add(code, path, `${path}: Feld „${k}“ fehlt`);
  for (const k of ["suite", "layout", "scenario", "world", "strategy"]) if (k in v && !isStr(v[k])) p.add(code, path, `${path}.${k}: Text erwartet`);
  if ("family" in v && v.family !== "matched" && v.family !== "mismatched") p.add(code, path, `${path}.family: „matched“ oder „mismatched“ erwartet`);
  if ("n" in v && !isInt(v.n, 1)) p.add(code, path, `${path}.n: ganze Zahl >= 1 erwartet`);
  if ("exploratory" in v && typeof v.exploratory !== "boolean") p.add(code, path, `${path}.exploratory: Wahrheitswert erwartet`);
  if ("runs" in v) {
    if (!Array.isArray(v.runs) || v.runs.length < 1) p.add(code, path, `${path}.runs: mindestens ein Lauf erwartet`);
    else
      v.runs.forEach((r, i) => {
        const rp = `${path}.runs[${i}]`;
        if (!isObj(r)) return p.add(code, rp, `${rp}: Objekt erwartet`);
        if (!isInt(r.seed)) p.add(code, rp, `${rp}.seed: ganze Zahl erwartet`);
        if (typeof r.noFix !== "boolean") p.add(code, rp, `${rp}.noFix: Wahrheitswert erwartet`);
        if ("recovered" in r && r.recovered !== null && typeof r.recovered !== "boolean") p.add(code, rp, `${rp}.recovered: Wahrheitswert oder null erwartet`);
        if (!isObj(r.metrics) || !("epochs" in r.metrics) || !("failureRate" in r.metrics)) p.add(code, rp, `${rp}.metrics: „epochs“ und „failureRate“ erwartet`);
      });
  }
  if ("summary" in v) checkStatMap(v.summary, `${path}.summary`, code, p);
}

function checkAggregate(v: unknown, path: string, p: Problems): void {
  const code = "benchmark-schema";
  if (!isObj(v)) return p.add(code, path, `${path}: Objekt erwartet`);
  const keys = ["strategy", "scenario", "family", "metrics", "cells", "runs", "exploratory"];
  noExtra(v, keys, path, code, p);
  for (const k of keys) if (!(k in v)) p.add(code, path, `${path}: Feld „${k}“ fehlt`);
  if ("strategy" in v && !isStr(v.strategy)) p.add(code, path, `${path}.strategy: Text erwartet`);
  if ("scenario" in v && v.scenario !== null && !isStr(v.scenario)) p.add(code, path, `${path}.scenario: Text oder null erwartet`);
  if ("family" in v && v.family !== null && v.family !== "matched" && v.family !== "mismatched") p.add(code, path, `${path}.family: ungültig`);
  if ("cells" in v && !isInt(v.cells)) p.add(code, path, `${path}.cells: ganze Zahl erwartet`);
  if ("runs" in v && !isInt(v.runs)) p.add(code, path, `${path}.runs: ganze Zahl erwartet`);
  if ("exploratory" in v && typeof v.exploratory !== "boolean") p.add(code, path, `${path}.exploratory: Wahrheitswert erwartet`);
  if ("metrics" in v) checkStatMap(v.metrics, `${path}.metrics`, code, p);
}

function checkComparison(v: unknown, path: string, p: Problems): void {
  const code = "benchmark-schema";
  if (!isObj(v)) return p.add(code, path, `${path}: Objekt erwartet`);
  for (const k of ["a", "b", "metrics"]) if (!(k in v)) p.add(code, path, `${path}: Feld „${k}“ fehlt`);
  if ("a" in v && !isStr(v.a)) p.add(code, path, `${path}.a: Text erwartet`);
  if ("b" in v && !isStr(v.b)) p.add(code, path, `${path}.b: Text erwartet`);
  if ("scenario" in v && v.scenario !== null && !isStr(v.scenario)) p.add(code, path, `${path}.scenario: Text oder null erwartet`);
  if ("family" in v && v.family !== null && !isStr(v.family)) p.add(code, path, `${path}.family: Text oder null erwartet`);
  if ("metrics" in v) checkStatMap(v.metrics, `${path}.metrics`, code, p);
}

function checkCheck(v: unknown, path: string, p: Problems): void {
  const code = "benchmark-schema";
  if (!isObj(v)) return p.add(code, path, `${path}: Objekt erwartet`);
  if (!isStr(v.id) || !CHECK_IDS.includes(v.id)) p.add(code, path, `${path}.id: unbekannte Prüfung ${JSON.stringify(v.id ?? null)}`);
  const hasPassed = "passed" in v;
  const hasStatus = "status" in v;
  if (hasPassed === hasStatus) p.add(code, path, `${path}: genau eines von „passed“ und „status“ erwartet`);
  if (hasPassed && typeof v.passed !== "boolean") p.add(code, path, `${path}.passed: Wahrheitswert erwartet`);
  if (hasStatus && v.status !== "present" && v.status !== "missing") p.add(code, path, `${path}.status: „present“ oder „missing“ erwartet`);
}

function checkTop(o: Obj, p: Problems): void {
  const code = "benchmark-schema";
  const top = ["schema", "origin", "label", "suite", "corpus", "simlab", "replay", "strategies", "cells", "aggregates", "comparisons", "audit", "warnings"];
  noExtra(o, top, "Datei", code, p);
  for (const k of ["schema", "label", "suite", "corpus", "simlab", "replay", "strategies", "cells", "aggregates", "audit"]) {
    if (!(k in o)) p.add(code, k, `Pflichtfeld „${k}“ fehlt`);
  }
  if ("origin" in o && o.origin !== "simulated" && o.origin !== "external" && o.origin !== "measured") {
    p.add(code, "origin", `origin: „simulated“, „external“ oder „measured“ erwartet, gefunden ${JSON.stringify(o.origin)}`);
  }
  if ("label" in o && (!isStr(o.label) || o.label === "")) p.add(code, "label", "label: nicht leerer Text erwartet");
  if (o.origin === "simulated" && isStr(o.label) && o.label !== SIMULATED_LABEL) p.add(code, "label", `Eine simulierte Datei muss das Label „${SIMULATED_LABEL}“ tragen.`);
  if ("suite" in o && (!isStr(o.suite) || o.suite === "")) p.add(code, "suite", "suite: nicht leerer Text erwartet");

  if ("corpus" in o) {
    const c = o.corpus;
    if (!isObj(c)) p.add(code, "corpus", "corpus: Objekt erwartet");
    else {
      noExtra(c, ["version", "sha256"], "corpus", code, p);
      if (!isStr(c.version)) p.add(code, "corpus.version", "corpus.version: Text erwartet");
      if (!isStr(c.sha256) || !SHA.test(c.sha256)) p.add(code, "corpus.sha256", "corpus.sha256: 64 Hex-Zeichen erwartet");
    }
  }
  if ("simlab" in o) {
    const s = o.simlab;
    if (!isObj(s)) p.add(code, "simlab", "simlab: Objekt erwartet");
    else {
      noExtra(s, ["version"], "simlab", code, p);
      if (!isStr(s.version)) p.add(code, "simlab.version", "simlab.version: Text erwartet");
    }
  }
  if ("replay" in o) {
    const r = o.replay;
    if (!isObj(r)) p.add(code, "replay", "replay: Objekt erwartet");
    else {
      noExtra(r, ["binary", "version", "sha256", "provenance"], "replay", code, p);
      if ("provenance" in r && r.provenance !== null) {
        const pv = r.provenance;
        if (!isObj(pv)) p.add(code, "replay.provenance", "replay.provenance: Objekt oder null erwartet");
        else {
          noExtra(pv, ["tree", "commit", "dirty", "swift", "platform", "checkoutTree", "policy", "problems"], "replay.provenance", code, p);
          const bad = (field: string, expected: string): void => p.add(code, `replay.provenance.${field}`, `replay.provenance.${field}: ${expected} erwartet`);
          if (typeof pv.tree !== "string" || !/^([0-9a-f]{40}|unstamped)$/.test(pv.tree)) bad("tree", "40 Hex-Zeichen oder unstamped");
          if ("commit" in pv && (typeof pv.commit !== "string" || !/^([0-9a-f]{40}|unknown)$/.test(pv.commit))) bad("commit", "40 Hex-Zeichen oder unknown");
          if ("dirty" in pv && !["true", "false", "unknown"].includes(pv.dirty as string)) bad("dirty", "true, false oder unknown");
          if ("swift" in pv && (typeof pv.swift !== "string" || pv.swift === "")) bad("swift", "nicht leerer Text");
          if ("platform" in pv && !["linux", "macos"].includes(pv.platform as string)) bad("platform", "linux oder macos");
          if (!("checkoutTree" in pv) || (pv.checkoutTree !== null && (typeof pv.checkoutTree !== "string" || !/^[0-9a-f]{40}$/.test(pv.checkoutTree)))) bad("checkoutTree", "40 Hex-Zeichen oder null");
          if (!["warn", "require", "off"].includes(pv.policy as string)) bad("policy", "warn, require oder off");
          if (!Array.isArray(pv.problems) || !pv.problems.every((x) => typeof x === "string")) bad("problems", "Liste von Texten");
        }
      }
      if (!isStr(r.binary)) p.add(code, "replay.binary", "replay.binary: Text erwartet");
      if ("version" in r && r.version !== null && !isStr(r.version)) p.add(code, "replay.version", "replay.version: Text oder null erwartet");
      if (!isStr(r.sha256) || !SHA.test(r.sha256)) p.add(code, "replay.sha256", "replay.sha256: 64 Hex-Zeichen erwartet");
    }
  }
  if ("strategies" in o) {
    if (!Array.isArray(o.strategies) || o.strategies.length < 1) p.add(code, "strategies", "strategies: mindestens eine Strategie erwartet");
    else
      o.strategies.forEach((s, i) => {
        const sp = `strategies[${i}]`;
        if (!isObj(s)) return p.add(code, sp, `${sp}: Objekt erwartet`);
        noExtra(s, ["id", "pipelineRevision", "configSha256"], sp, code, p);
        if (!isStr(s.id) || s.id === "") p.add(code, `${sp}.id`, `${sp}.id: nicht leerer Text erwartet`);
        if (!isStr(s.pipelineRevision) || s.pipelineRevision === "") p.add(code, `${sp}.pipelineRevision`, `${sp}.pipelineRevision: nicht leerer Text erwartet`);
        if (!isStr(s.configSha256) || !SHA.test(s.configSha256)) p.add(code, `${sp}.configSha256`, `${sp}.configSha256: 64 Hex-Zeichen erwartet`);
      });
  }
  if ("cells" in o) {
    if (!Array.isArray(o.cells)) p.add("benchmark-cell", "cells", "cells: Liste erwartet");
    else o.cells.forEach((c, i) => checkCell(c, `cells[${i}]`, p));
  }
  if ("aggregates" in o) {
    if (!Array.isArray(o.aggregates)) p.add(code, "aggregates", "aggregates: Liste erwartet");
    else o.aggregates.forEach((a, i) => checkAggregate(a, `aggregates[${i}]`, p));
  }
  if ("comparisons" in o) {
    if (!Array.isArray(o.comparisons)) p.add(code, "comparisons", "comparisons: Liste erwartet");
    else o.comparisons.forEach((c, i) => checkComparison(c, `comparisons[${i}]`, p));
  }
  if ("audit" in o) {
    const a = o.audit;
    if (!isObj(a)) p.add(code, "audit", "audit: Objekt erwartet");
    else {
      noExtra(a, ["checks"], "audit", code, p);
      if (!Array.isArray(a.checks)) p.add(code, "audit.checks", "audit.checks: Liste erwartet");
      else a.checks.forEach((c, i) => checkCheck(c, `audit.checks[${i}]`, p));
    }
  }
  if ("warnings" in o && (!Array.isArray(o.warnings) || !o.warnings.every(isStr))) p.add(code, "warnings", "warnings: Liste von Texten erwartet");
}

/** Parses and validates a benchmark result file. Any error rejects the file; nothing partial is returned. */
export function parseBenchmarkResult(text: string): BenchmarkImport {
  const fail = (code: string, message: string): BenchmarkImport => ({ ok: false, issues: [{ severity: "error", code, message }] });
  let raw: unknown;
  try {
    raw = JSON.parse(text);
  } catch (e) {
    return fail("benchmark-json", `Die Datei ist kein gültiges JSON (${e instanceof Error ? e.message : "unbekannter Fehler"}).`);
  }
  if (!isObj(raw)) return fail("benchmark-json", "Die Datei muss ein JSON-Objekt sein.");

  const schema = raw.schema;
  if (schema !== BENCHMARK_RESULT_SCHEMA) {
    const major = isStr(schema) && schema.startsWith(SCHEMA_PREFIX) ? schema.slice(SCHEMA_PREFIX.length) : null;
    if (major !== null && /^\d+$/.test(major)) {
      return fail("benchmark-version", `Nicht unterstützte Version „${schema}“. Unterstützt wird „${BENCHMARK_RESULT_SCHEMA}“.`);
    }
    return fail("benchmark-schema", `Erwartet wird das Schema „${BENCHMARK_RESULT_SCHEMA}“, gefunden: ${JSON.stringify(schema ?? null)}.`);
  }
  if (!("origin" in raw) || raw.origin === undefined || raw.origin === null) {
    return fail("benchmark-origin-missing", "Die Datei nennt ihre Herkunft („origin“) nicht. Ohne Herkunft wird kein Ergebnis angezeigt.");
  }

  const problems = new Problems();
  checkTop(raw, problems);
  if (problems.list.length > 0) {
    const shown = problems.list.slice(0, 20);
    const issues: DataIssue[] = shown.map((x) => ({ severity: "error", code: x.code, message: x.message }));
    if (problems.list.length > shown.length) {
      issues.push({ severity: "error", code: "benchmark-schema", message: `${problems.list.length - shown.length} weitere Abweichungen nicht aufgelistet.`, count: problems.list.length - shown.length });
    }
    return { ok: false, issues };
  }
  return { ok: true, result: raw as unknown as BenchmarkResult, issues: [] };
}
