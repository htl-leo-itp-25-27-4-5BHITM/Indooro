import type { LayoutElement } from "./model";
import { PLAN_MAX_ROWS } from "./planImport";

/**
 * Reader for `plan-report.json` (`indooro-plan-evaluation/1`, written by tools/sim-lab plan-eval). The only module
 * that knows the report's member names. Everything in the report is simulated: it is refused unless it says so.
 */

export const PLAN_REPORT_SCHEMA = "indooro-plan-evaluation/1";
export const PLAN_REPORT_LABEL = "Modellprognose, keine Messung";
export const PLAN_REPORT_LABEL_EN = "SIMULATED: model prediction, not a measurement";
export const PLAN_REPORT_MAX_BYTES = 5_000_000;
export const PLAN_REPORT_MAX_PLANS = 8;
export const PLAN_REPORT_MAX_POSITIONS = PLAN_MAX_ROWS;
export const PLAN_REPORT_MAX_HOT = 10;
export const PLAN_REPORT_MAX_NOTES = 20;
export const PLAN_REPORT_MAX_TEXT = 500;
/** Hot cells need at least this many evaluated epochs (EP-17 never writes fewer). */
export const PLAN_REPORT_MIN_SAMPLES = 10;
/** Position tolerance of the match check in metres (the plan import rounds to centimetres). */
export const PLAN_MATCH_TOLERANCE = 0.01;
const ERROR_CAP = 50;

export interface ReviewPosition { minor: number; x: number; y: number }
export interface HotCell { x: number; y: number; aisle: string; n: number; wrongAisleShare: number }
export interface HotSegment { aisle: string; n: number; wrongAisleShare: number }
export interface Headline { aisleCorrect: number; world: string; ci: [number, number]; wrongAisle: number }
export interface VersusReference { reference: boolean; difference: number | null; ci: [number, number] | null; note: string }
export interface StrategyReview {
  strategy: string;
  headline: Headline | null;
  nominalAisleCorrect: number | null;
  /** Number of hot-spot cells as written by the tool (can exceed the listed top cells). */
  hotspotCells: number | null;
  hotCells: HotCell[];
  hotSegments: HotSegment[];
  hasRobustness: boolean;
  criticalBeacons: number[];
  worstBeacon: number | null;
  minAisleCorrectLoo: number | null;
  sampled: boolean;
  versusReference: VersusReference | null;
}
export interface PlanReview {
  id: string;
  beaconCount: number;
  beaconsPer100m2: number | null;
  ruleCoverage: number | null;
  modelCoverage: Array<{ world: string; share: number }>;
  positions: ReviewPosition[];
  strategies: StrategyReview[];
}
export interface PlanReviewModel {
  labelDe: string;
  labelEn: string;
  gridSize: { width: number; height: number };
  layoutSha256: string;
  coverageOnly: boolean;
  referencePlan: string | null;
  comparisonNote: string;
  plans: PlanReview[];
  remainingFieldChecks: string[];
  limits: string[];
}
export interface PlanReviewParse { report: PlanReviewModel | null; errors: string[]; warnings: string[] }

type Json = Record<string, unknown>;
const isObject = (value: unknown): value is Json => typeof value === "object" && value !== null && !Array.isArray(value);

class Reader {
  errors: string[] = [];
  warnings: string[] = [];
  fail(path: string, message: string) { if (this.errors.length < ERROR_CAP) this.errors.push(`${path}: ${message}`); }
  object(value: unknown, path: string): Json | null { if (isObject(value)) return value; this.fail(path, "Objekt erwartet."); return null; }
  array(value: unknown, path: string, max?: number): unknown[] | null {
    if (!Array.isArray(value)) { this.fail(path, "Liste erwartet."); return null; }
    if (max !== undefined && value.length > max) { this.fail(path, `höchstens ${max} Einträge erlaubt (gefunden: ${value.length}).`); return null; }
    return value;
  }
  text(value: unknown, path: string): string {
    if (typeof value !== "string") { this.fail(path, "Text erwartet."); return ""; }
    return value.length > PLAN_REPORT_MAX_TEXT ? `${value.slice(0, PLAN_REPORT_MAX_TEXT)}…` : value;
  }
  number(value: unknown, path: string): number {
    if (typeof value !== "number" || !Number.isFinite(value)) { this.fail(path, "endliche Zahl erwartet."); return 0; }
    return value;
  }
  share(value: unknown, path: string): number {
    const n = this.number(value, path);
    if (n < 0 || n > 1) { this.fail(path, "Anteil zwischen 0 und 1 erwartet."); return 0; }
    return n;
  }
  int(value: unknown, path: string, min = 0): number {
    const n = this.number(value, path);
    if (!Number.isInteger(n) || n < min) { this.fail(path, `ganze Zahl ab ${min} erwartet.`); return min; }
    return n;
  }
  optShare(value: unknown, path: string): number | null { return value === null || value === undefined ? null : this.share(value, path); }
  strings(value: unknown, path: string): string[] {
    const list = this.array(value, path, PLAN_REPORT_MAX_NOTES);
    return list ? list.map((entry, index) => this.text(entry, `${path}[${index}]`)) : [];
  }
}

function readStrategy(r: Reader, key: string, grid: { width: number; height: number }, parts: { result: Json | null; hotspot: Json | null; robustness: Json | null; row: Json | null; at: string }): { review: StrategyReview; dropped: number } {
  let headline: Headline | null = null;
  let nominal: number | null = null;
  if (parts.result) {
    const p = `${parts.at}.results`;
    const h = parts.result.headline;
    if (h !== null && h !== undefined) {
      const o = r.object(h, `${p}.headline`);
      if (o) {
        const ci = r.array(o.ci95, `${p}.headline.ci95`);
        const lo = ci ? r.share(ci[0], `${p}.headline.ci95[0]`) : 0;
        const hi = ci ? r.share(ci[1], `${p}.headline.ci95[1]`) : 0;
        headline = { aisleCorrect: r.share(o.aisleCorrect, `${p}.headline.aisleCorrect`), world: r.text(o.world, `${p}.headline.world`), ci: [lo, hi], wrongAisle: r.share(o.wrongAisle, `${p}.headline.wrongAisle`) };
      }
    }
    const n = parts.result.nominal;
    if (n !== null && n !== undefined) {
      const o = r.object(n, `${p}.nominal`);
      if (o) nominal = r.share(o.aisleCorrect, `${p}.nominal.aisleCorrect`);
    }
  }
  let hotspotCells: number | null = null;
  const hotCells: HotCell[] = [];
  const hotSegments: HotSegment[] = [];
  let dropped = 0;
  if (parts.hotspot) {
    const p = `${parts.at}.hotspots`;
    hotspotCells = parts.hotspot.hotspotCells === undefined ? null : r.int(parts.hotspot.hotspotCells, `${p}.hotspotCells`);
    const cells = r.array(parts.hotspot.topCells, `${p}.topCells`, PLAN_REPORT_MAX_HOT) ?? [];
    cells.forEach((raw, index) => {
      const at = `${p}.topCells[${index}]`;
      const o = r.object(raw, at);
      if (!o) return;
      const x = r.int(o.x, `${at}.x`);
      const y = r.int(o.y, `${at}.y`);
      if (x >= grid.width || y >= grid.height) r.fail(at, `Zelle liegt außerhalb des Berichtsgitters ${grid.width} × ${grid.height}.`);
      const n = r.int(o.n, `${at}.n`);
      const share = r.share(o.wrongAisleShare, `${at}.wrongAisleShare`);
      const aisle = o.aisle === undefined ? "" : r.text(o.aisle, `${at}.aisle`);
      if (n < PLAN_REPORT_MIN_SAMPLES) { dropped++; return; }
      hotCells.push({ x, y, aisle, n, wrongAisleShare: share });
    });
    const segments = r.array(parts.hotspot.topAisles, `${p}.topAisles`, PLAN_REPORT_MAX_HOT) ?? [];
    segments.forEach((raw, index) => {
      const at = `${p}.topAisles[${index}]`;
      const o = r.object(raw, at);
      if (o) hotSegments.push({ aisle: r.text(o.aisle, `${at}.aisle`), n: r.int(o.n, `${at}.n`), wrongAisleShare: r.share(o.wrongAisleShare, `${at}.wrongAisleShare`) });
    });
  }
  let criticalBeacons: number[] = [];
  let worstBeacon: number | null = null;
  let minLoo: number | null = null;
  let sampled = false;
  if (parts.robustness) {
    const p = `${parts.at}.robustness`;
    const crit = r.array(parts.robustness.criticalBeacons, `${p}.criticalBeacons`, PLAN_REPORT_MAX_POSITIONS) ?? [];
    criticalBeacons = crit.map((value, index) => r.int(value, `${p}.criticalBeacons[${index}]`));
    worstBeacon = parts.robustness.worstBeacon === null || parts.robustness.worstBeacon === undefined ? null : r.int(parts.robustness.worstBeacon, `${p}.worstBeacon`);
    minLoo = r.optShare(parts.robustness.minAisleCorrect, `${p}.minAisleCorrect`);
    sampled = parts.robustness.sampled === true;
  }
  let versus: VersusReference | null = null;
  if (parts.row) {
    const p = `${parts.at}.comparison.rows`;
    const ci = Array.isArray(parts.row.differenceCi95) ? parts.row.differenceCi95 : [null, null];
    const num = (v: unknown, path: string) => (v === null || v === undefined ? null : r.number(v, path));
    const lo = num(ci[0], `${p}.differenceCi95[0]`);
    const hi = num(ci[1], `${p}.differenceCi95[1]`);
    versus = {
      reference: parts.row.reference === true,
      difference: num(parts.row.differenceToReference, `${p}.differenceToReference`),
      ci: lo === null || hi === null ? null : [lo, hi],
      note: parts.row.differenceNote === undefined ? "" : r.text(parts.row.differenceNote, `${p}.differenceNote`)
    };
  }
  return {
    dropped,
    review: { strategy: key, headline, nominalAisleCorrect: nominal, hotspotCells, hotCells, hotSegments, hasRobustness: parts.robustness !== null, criticalBeacons, worstBeacon, minAisleCorrectLoo: minLoo, sampled, versusReference: versus }
  };
}

/** Parses and validates a plan report. Nothing is returned unless every rule holds. */
export function parsePlanReport(text: string): PlanReviewParse {
  const refuse = (...errors: string[]): PlanReviewParse => ({ report: null, errors, warnings: [] });
  if (new TextEncoder().encode(text).byteLength > PLAN_REPORT_MAX_BYTES) return refuse("Die Datei ist größer als 5 MB.");
  let root: unknown;
  try { root = JSON.parse(text); } catch { return refuse("Die Datei ist kein gültiges JSON."); }
  if (!isObject(root)) return refuse("Der Bericht muss ein JSON-Objekt sein.");
  if (root.schema !== PLAN_REPORT_SCHEMA) return refuse(`Dieses Berichtsformat (${typeof root.schema === "string" ? root.schema.slice(0, 60) : "unbekannt"}) wird von dieser Editor-Version nicht gelesen.`);
  if (root.origin !== "simulated" || root.advisory !== true) return refuse("Nur Berichte mit der Kennzeichnung ‚simuliert‘ werden angezeigt.");
  if (root.label !== PLAN_REPORT_LABEL || root.labelEn !== PLAN_REPORT_LABEL_EN) return refuse(`Der Bericht trägt nicht die Kennzeichnung „${PLAN_REPORT_LABEL}“ und wird nicht angezeigt.`);

  const r = new Reader();
  const layout = r.object(root.layout, "layout");
  const gridObj = layout ? r.object(layout.gridSize, "layout.gridSize") : null;
  const grid = { width: gridObj ? r.int(gridObj.width, "layout.gridSize.width", 1) : 1, height: gridObj ? r.int(gridObj.height, "layout.gridSize.height", 1) : 1 };
  const layoutSha = layout ? r.text(layout.sha256, "layout.sha256") : "";

  const planList = r.array(root.plans, "plans", PLAN_REPORT_MAX_PLANS) ?? [];
  const perPlanCoverage = new Map<string, Json>();
  const coverage = r.object(root.coverage, "coverage");
  (coverage ? r.array(coverage.perPlan, "coverage.perPlan", PLAN_REPORT_MAX_PLANS) ?? [] : []).forEach((raw, index) => {
    const o = r.object(raw, `coverage.perPlan[${index}]`);
    if (o) perPlanCoverage.set(r.text(o.plan, `coverage.perPlan[${index}].plan`), o);
  });
  const keyed = (name: "results" | "hotspots" | "robustness") => {
    const map = new Map<string, Json>();
    (r.array(root[name], name, PLAN_REPORT_MAX_PLANS * 8) ?? []).forEach((raw, index) => {
      const o = r.object(raw, `${name}[${index}]`);
      if (o) map.set(`${r.text(o.plan, `${name}[${index}].plan`)}\u0000${r.text(o.strategy, `${name}[${index}].strategy`)}`, o);
    });
    return map;
  };
  const results = keyed("results");
  const hotspots = keyed("hotspots");
  const robustness = keyed("robustness");
  const comparison = r.object(root.comparison, "comparison");
  const rows = new Map<string, Json>();
  (comparison ? r.array(comparison.rows, "comparison.rows", PLAN_REPORT_MAX_PLANS * 8) ?? [] : []).forEach((raw, index) => {
    const o = r.object(raw, `comparison.rows[${index}]`);
    if (o) rows.set(`${r.text(o.plan, `comparison.rows[${index}].plan`)}\u0000${r.text(o.strategy, `comparison.rows[${index}].strategy`)}`, o);
  });
  const strategyIds = new Set<string>();
  for (const key of [...results.keys(), ...hotspots.keys(), ...robustness.keys()]) strategyIds.add(key.split("\u0000")[1]);

  let droppedCells = 0;
  const plans: PlanReview[] = planList.map((raw, index) => {
    const at = `plans[${index}]`;
    const o = r.object(raw, at) ?? {};
    const id = r.text(o.id, `${at}.id`);
    const positions = (r.array(o.positions, `${at}.positions`, PLAN_REPORT_MAX_POSITIONS) ?? []).map((p, i): ReviewPosition => {
      const po = r.object(p, `${at}.positions[${i}]`) ?? {};
      return { minor: r.int(po.minor, `${at}.positions[${i}].minor`), x: r.number(po.x, `${at}.positions[${i}].x`), y: r.number(po.y, `${at}.positions[${i}].y`) };
    });
    const cov = perPlanCoverage.get(id);
    if (!cov) r.fail(`coverage.perPlan`, `kein Eintrag für Plan „${id}“.`);
    const modelCoverage = cov ? (r.array(cov.modelCoverage, "coverage.perPlan.modelCoverage", 16) ?? []).map((m, i) => {
      const mo = r.object(m, `coverage.perPlan.modelCoverage[${i}]`) ?? {};
      return { world: r.text(mo.world, `coverage.perPlan.modelCoverage[${i}].world`), share: r.share(mo.share, `coverage.perPlan.modelCoverage[${i}].share`) };
    }) : [];
    const strategies: StrategyReview[] = [...strategyIds].sort().map((strategy) => {
      const key = `${id}\u0000${strategy}`;
      const out = readStrategy(r, strategy, grid, { result: results.get(key) ?? null, hotspot: hotspots.get(key) ?? null, robustness: robustness.get(key) ?? null, row: rows.get(key) ?? null, at: `plan ${id}/${strategy}` });
      droppedCells += out.dropped;
      return out.review;
    });
    return {
      id,
      beaconCount: r.int(o.beaconCount, `${at}.beaconCount`),
      beaconsPer100m2: cov ? (cov.beaconsPer100m2 === undefined ? null : r.number(cov.beaconsPer100m2, "coverage.perPlan.beaconsPer100m2")) : null,
      ruleCoverage: cov ? r.optShare(cov.ruleCoverage, "coverage.perPlan.ruleCoverage") : null,
      modelCoverage, positions, strategies
    };
  });
  if (!plans.length && !r.errors.length) r.fail("plans", "mindestens ein Plan erwartet.");
  const fieldChecks = r.strings(root.remainingFieldChecks, "remainingFieldChecks");
  const limits = r.strings(root.limits, "limits");
  const coverageOnly = results.size === 0;
  if (r.errors.length) return { report: null, errors: r.errors, warnings: [] };
  const warnings: string[] = [];
  if (droppedCells > 0) warnings.push(`${droppedCells} Zelle${droppedCells === 1 ? "" : "n"} mit weniger als ${PLAN_REPORT_MIN_SAMPLES} ausgewerteten Epochen ${droppedCells === 1 ? "wurde" : "wurden"} nicht übernommen.`);
  return {
    report: {
      labelDe: PLAN_REPORT_LABEL, labelEn: PLAN_REPORT_LABEL_EN, gridSize: grid, layoutSha256: layoutSha, coverageOnly,
      referencePlan: comparison && typeof comparison.referencePlan === "string" ? r.text(comparison.referencePlan, "comparison.referencePlan") : null,
      comparisonNote: comparison && typeof comparison.note === "string" ? r.text(comparison.note, "comparison.note") : "",
      plans, remainingFieldChecks: fieldChecks, limits
    },
    errors: [], warnings
  };
}

export interface DraftMatch {
  gridMatches: boolean;
  matched: number;
  moved: number;
  missingInDraft: number;
  extraInDraft: number;
  draftHasNoBeacons: boolean;
  fits: boolean;
}

/** Compares the report's beacon positions of one plan with the beacon elements (including a drag preview) of the draft. */
export function matchDraft(reportGrid: { width: number; height: number }, plan: PlanReview, draft: { gridSize: { width: number; height: number }; elements: LayoutElement[] }): DraftMatch {
  const draftBeacons = draft.elements.filter((element) => element.type === "beacon");
  const byMinor = new Map<number, LayoutElement>();
  for (const element of draftBeacons) if (typeof element.beaconMinor === "number") byMinor.set(element.beaconMinor, element);
  let matched = 0;
  let moved = 0;
  let missing = 0;
  const known = new Set<number>();
  for (const position of plan.positions) {
    known.add(position.minor);
    const element = byMinor.get(position.minor);
    if (!element) missing++;
    else if (Math.abs(element.x - position.x) <= PLAN_MATCH_TOLERANCE + 1e-9 && Math.abs(element.y - position.y) <= PLAN_MATCH_TOLERANCE + 1e-9) matched++;
    else moved++;
  }
  const extra = draftBeacons.filter((element) => typeof element.beaconMinor !== "number" || !known.has(element.beaconMinor)).length;
  const gridMatches = reportGrid.width === draft.gridSize.width && reportGrid.height === draft.gridSize.height;
  return { gridMatches, matched, moved, missingInDraft: missing, extraInDraft: extra, draftHasNoBeacons: draftBeacons.length === 0, fits: gridMatches && moved === 0 && missing === 0 && extra === 0 };
}
