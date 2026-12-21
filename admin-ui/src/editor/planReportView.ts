import { formatNumber } from "../format";
import type { ElementId, LayoutElement } from "./model";
import { REVIEW_FIRST_LINE, REVIEW_HEADLINE } from "./planReportText";
import { PLAN_REPORT_LABEL, type DraftMatch, type HotCell, type PlanReview, type PlanReviewModel, type StrategyReview } from "./planReport";

/** Pure German view texts and layer geometry for the plan review. Every figure is a simulated model prediction. */

export { REVIEW_FIRST_LINE, REVIEW_HEADLINE };
export const COVERAGE_ONLY_TEXT = "Nur Abdeckung; kein Schätzer ausgeführt.";
export const MATCH_LIMIT_TEXT = "Geänderte Regale, Wände und Gänge erkennt die Prüfung nicht.";
/** A cell is a hot spot above this wrong-aisle share (EP-17). Cells at or below are listed, not drawn. */
export const HOT_SHARE = 0.25;
/** Words the panel never uses: no verdict, no recommendation, no field proof. */
export const FORBIDDEN_WORDS = ["empfohlen", "bestanden", "verifiziert", "Feldnachweis erbracht", "beste"] as const;

const number1 = (value: number) => formatNumber(Math.round(value * 10) / 10, { min: 0, max: 1 });
export const percent = (share: number): string => `${number1(share * 100)} %`;
const plural = (n: number, one: string, many: string) => `${n} ${n === 1 ? one : many}`;

/** The simulator names its worlds in English. */
const worldText = (world: string) => world === "pessimistic" ? "pessimistisch" : world;

export interface SummaryRow { label: string; value: string }

export function headlineText(strategy: StrategyReview): string | null {
  const h = strategy.headline;
  if (!h) return null;
  return `${percent(h.aisleCorrect)} (schlechtester Fall: ${worldText(h.world)}, Intervall ${percent(h.ci[0])} bis ${percent(h.ci[1])}, simuliert)`;
}

export function summaryRows(model: PlanReviewModel, plan: PlanReview, strategy: StrategyReview | null): SummaryRow[] {
  const rows: SummaryRow[] = [
    { label: "Beacons", value: String(plan.beaconCount) },
    { label: "Beacons pro 100 m²", value: plan.beaconsPer100m2 === null ? "–" : number1(plan.beaconsPer100m2) },
    { label: "Regelabdeckung (Prognose)", value: plan.ruleCoverage === null ? "–" : percent(plan.ruleCoverage) }
  ];
  for (const entry of plan.modelCoverage) rows.push({ label: `Modellabdeckung ${worldText(entry.world)} (simuliert)`, value: percent(entry.share) });
  if (model.coverageOnly || !strategy) return rows;
  const headline = headlineText(strategy);
  rows.push({ label: "Treffer im richtigen Gang, schlechtester Fall (simuliert)", value: headline ?? "–" });
  rows.push({ label: "Treffer im richtigen Gang, nominal (simuliert)", value: strategy.nominalAisleCorrect === null ? "–" : percent(strategy.nominalAisleCorrect) });
  rows.push({ label: "Fehl-Gang, schlechtester Fall (simuliert)", value: strategy.headline ? percent(strategy.headline.wrongAisle) : "–" });
  rows.push({ label: "Hot-Spot-Zellen (simuliert)", value: strategy.hotspotCells === null ? "–" : String(strategy.hotspotCells) });
  if (strategy.hasRobustness) {
    rows.push({ label: "Kritische Beacons (simuliert)", value: strategy.criticalBeacons.length ? strategy.criticalBeacons.join(", ") : "keine" });
    rows.push({ label: "Schlechtester Wert beim Ausfall eines Beacons (simuliert)", value: strategy.minAisleCorrectLoo === null ? "–" : `${percent(strategy.minAisleCorrectLoo)}${strategy.sampled ? " (Stichprobe)" : ""}` });
  }
  return rows;
}

export function matchLine(match: DraftMatch, reportGrid: { width: number; height: number }, draftGrid: { width: number; height: number }): { fits: boolean; text: string } {
  if (match.fits) return { fits: true, text: "passt zum Entwurf" };
  const parts: string[] = [];
  if (!match.gridMatches) parts.push(`Raster ${reportGrid.width} × ${reportGrid.height} im Bericht, ${draftGrid.width} × ${draftGrid.height} im Entwurf`);
  if (match.draftHasNoBeacons) parts.push("Der Entwurf enthält keine Beacons");
  if (match.moved) parts.push(`${plural(match.moved, "Beacon verschoben", "Beacons verschoben")}`);
  if (match.missingInDraft) parts.push(`${plural(match.missingInDraft, "Beacon fehlt", "Beacons fehlen")} im Entwurf`);
  if (match.extraInDraft) parts.push(`${plural(match.extraInDraft, "Beacon", "Beacons")} zusätzlich im Entwurf`);
  return { fits: false, text: `weicht ab: ${parts.join("; ")}` };
}

export const STALE_TEXT = "veraltet: Die Zahlen gehören zu einem anderen Stand des Plans.";

export function comparisonLine(model: PlanReviewModel, strategy: StrategyReview | null): string | null {
  const v = strategy?.versusReference;
  if (!v || !model.referencePlan) return null;
  if (v.reference) return `Dieser Plan ist der Vergleichsplan (simuliert).`;
  if (v.difference === null) return `Vergleich mit ${model.referencePlan}: kein Unterschied berechnet (simuliert).`;
  const sign = v.difference > 0 ? "+" : v.difference < 0 ? "−" : "±";
  const interval = v.ci ? `, Intervall ${number1(v.ci[0] * 100).replace(/^-/, "−")} bis ${number1(v.ci[1] * 100).replace(/^-/, "−")} Prozentpunkte` : "";
  const note = /not distinguishable/i.test(v.note) ? "; nicht unterscheidbar" : "";
  return `Vergleich mit ${model.referencePlan} (simuliert): ${sign}${number1(Math.abs(v.difference) * 100)} Prozentpunkte${interval}${note}`;
}

export interface ListRow { key: string; text: string; cell?: { x: number; y: number }; drawn?: boolean }

export const isDrawn = (cell: HotCell): boolean => cell.wrongAisleShare > HOT_SHARE;

export function hotCellRows(strategy: StrategyReview | null): ListRow[] {
  if (!strategy) return [];
  return strategy.hotCells.map((c) => ({
    key: `${c.x}:${c.y}`, cell: { x: c.x, y: c.y }, drawn: isDrawn(c),
    text: `Zelle (${c.x}, ${c.y})${c.aisle ? `, Gang ${c.aisle}` : ""}: Fehl-Gang ${percent(c.wrongAisleShare)} bei ${c.n} Epochen (simuliert)${isDrawn(c) ? "" : "; unter der Hot-Spot-Schwelle, nicht eingezeichnet"}`
  }));
}

export function segmentRows(strategy: StrategyReview | null): ListRow[] {
  if (!strategy) return [];
  return strategy.hotSegments.map((s) => ({ key: s.aisle, text: `Gang ${s.aisle}: Fehl-Gang ${percent(s.wrongAisleShare)} bei ${s.n} Epochen (simuliert)` }));
}

export interface CriticalRow { minor: number; label: string; elementId: ElementId | null }

export function criticalRows(strategy: StrategyReview | null, elements: LayoutElement[]): CriticalRow[] {
  if (!strategy) return [];
  return strategy.criticalBeacons.map((minor) => {
    const element = elements.find((e) => e.type === "beacon" && e.beaconMinor === minor && e.id !== undefined);
    return element
      ? { minor, label: `Beacon ${minor} auswählen`, elementId: element.id as ElementId }
      : { minor, label: `Beacon ${minor}: Beacon nicht im Entwurf`, elementId: null };
  });
}

export function statusText(strategy: StrategyReview | null): string {
  if (!strategy) return "";
  const listed = strategy.hotCells.length;
  return `${plural(listed, "Hot-Spot-Zelle", "Hot-Spot-Zellen")} aufgelistet, ${strategy.hotCells.filter(isDrawn).length} davon eingezeichnet (simuliert).`;
}

export interface LegendEntry { step: 1 | 2 | 3; label: string; hatched: boolean }
export const LEGEND: LegendEntry[] = [
  { step: 1, label: "Fehl-Gang über 25 % bis unter 50 % (simuliert)", hatched: false },
  { step: 2, label: "Fehl-Gang 50 % bis unter 75 % (simuliert)", hatched: false },
  { step: 3, label: "Fehl-Gang ab 75 %, schraffiert (simuliert)", hatched: true }
];
export const RING_LEGEND = "Gestrichelter Ring: kritisches Beacon (simuliert)";
export const LEGEND_CAPTION = `Schwache Zonen (simuliert) – ${PLAN_REPORT_LABEL}`;

export const stepOf = (share: number): 1 | 2 | 3 | null => (share <= HOT_SHARE ? null : share < 0.5 ? 1 : share < 0.75 ? 2 : 3);

export interface LayerCell { x: number; y: number; step: 1 | 2 | 3; hatched: boolean }
export interface LayerGeometry { cells: LayerCell[]; rings: Array<{ minor: number; x: number; y: number }>; outsideGrid: number }

export function layerGeometry(strategy: StrategyReview | null, draftGrid: { width: number; height: number }, elements: LayoutElement[]): LayerGeometry {
  const out: LayerGeometry = { cells: [], rings: [], outsideGrid: 0 };
  if (!strategy) return out;
  for (const c of strategy.hotCells) {
    const step = stepOf(c.wrongAisleShare);
    if (step === null) continue;
    if (c.x >= draftGrid.width || c.y >= draftGrid.height) { out.outsideGrid++; continue; }
    out.cells.push({ x: c.x, y: c.y, step, hatched: step === 3 });
  }
  for (const minor of strategy.criticalBeacons) {
    const element = elements.find((e) => e.type === "beacon" && e.beaconMinor === minor);
    if (element) out.rings.push({ minor, x: element.x, y: element.y });
  }
  return out;
}

/** Every static and dynamic text of the review for one selection; the tests scan it for forbidden words. */
export function allViewStrings(model: PlanReviewModel, plan: PlanReview, strategy: StrategyReview | null, match: DraftMatch, draftGrid: { width: number; height: number }, elements: LayoutElement[]): string[] {
  return [
    REVIEW_HEADLINE, REVIEW_FIRST_LINE, COVERAGE_ONLY_TEXT, MATCH_LIMIT_TEXT, STALE_TEXT, LEGEND_CAPTION, RING_LEGEND,
    ...LEGEND.map((l) => l.label),
    ...summaryRows(model, plan, strategy).flatMap((r) => [r.label, r.value]),
    matchLine(match, model.gridSize, draftGrid).text,
    comparisonLine(model, strategy) ?? "",
    ...hotCellRows(strategy).map((r) => r.text), ...segmentRows(strategy).map((r) => r.text),
    ...criticalRows(strategy, elements).map((r) => r.label), statusText(strategy)
  ].filter(Boolean);
}
