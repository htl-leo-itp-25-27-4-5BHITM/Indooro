import { useMemo } from "react";
import type { ElementId, LayoutElement } from "./model";
import type { DraftMatch, PlanReview, PlanReviewModel, StrategyReview } from "./planReport";
import {
  comparisonLine, COVERAGE_ONLY_TEXT, criticalRows, hotCellRows, LEGEND, LEGEND_CAPTION, layerGeometry, matchLine, MATCH_LIMIT_TEXT, RING_LEGEND,
  segmentRows, STALE_TEXT, statusText, summaryRows
} from "./planReportView";
import type { PlanReviewState } from "./usePlanReview";

const hatchStyle = (hatched: boolean) => (hatched ? "repeating-linear-gradient(45deg, #7a1d22 0 2px, #fff 2px 4px)" : undefined);

/** Body of the plan review panel once a report is loaded (loaded on first use with the reader). */
export default function PlanReviewBody({ state, model, plan, strategy, match, warnings, gridSize, elements, onSelectBeacon }: {
  state: PlanReviewState;
  model: PlanReviewModel;
  plan: PlanReview;
  strategy: StrategyReview | null;
  match: DraftMatch | null;
  warnings: string[];
  gridSize: { width: number; height: number };
  elements: LayoutElement[];
  onSelectBeacon: (id: ElementId) => void;
}) {
  const rows = useMemo(() => (model && plan ? summaryRows(model, plan, strategy) : []), [model, plan, strategy]);
  const matchText = model && match ? matchLine(match, model.gridSize, gridSize) : null;
  const stale = !!matchText && !matchText.fits;
  const hotRows = hotCellRows(strategy);
  const segRows = segmentRows(strategy);
  const critical = criticalRows(strategy, elements);
  const comparison = model && plan ? comparisonLine(model, strategy) : null;
  const geometry = layerGeometry(strategy, gridSize, elements);

  return <>
      <div className="le-plan-review-status" role="status" aria-live="polite">
        {warnings.map((warning, index) => <p key={index} className="le-hint">{warning}</p>)}
        {matchText && <p className={`le-plan-match is-${matchText.fits ? "fits" : "differs"}`}><span aria-hidden="true">{matchText.fits ? "✓ " : "⚠ "}</span>Plan und Entwurf: {matchText.text}</p>}
        {stale && <p className="le-plan-stale">{STALE_TEXT}</p>}
        {!model.coverageOnly && <p className="le-hint">{statusText(strategy)}</p>}
      </div>
      <p className="le-hint">{MATCH_LIMIT_TEXT} Layout-Prüfsumme im Bericht: <code>{model.layoutSha256.slice(0, 12)}</code> (nicht verglichen).</p>
      {model.plans.length > 1 && <label>Plan
        <select value={plan.id} onChange={(event) => state.selectPlan(event.target.value)}>{model.plans.map((p) => <option key={p.id} value={p.id}>{p.id}</option>)}</select>
      </label>}
      {plan.strategies.length > 1 && <label>Strategie
        <select value={strategy?.strategy ?? ""} onChange={(event) => state.selectStrategy(event.target.value)}>{plan.strategies.map((s) => <option key={s.strategy} value={s.strategy}>{s.strategy}</option>)}</select>
      </label>}
      <table className={`le-plan-table${stale ? " is-stale" : ""}`}>
        <caption>Plan {plan.id}{strategy ? `, Strategie ${strategy.strategy}` : ""} – simuliert{stale ? ", veraltet" : ""}</caption>
        <tbody>{rows.map((row) => <tr key={row.label}><th scope="row">{row.label}</th><td>{row.value}</td></tr>)}</tbody>
      </table>
      {model.coverageOnly && <p>{COVERAGE_ONLY_TEXT}</p>}
      {comparison && <p>{comparison}</p>}
      {!model.coverageOnly && strategy && <>
        <label className="le-coverage-toggle"><input type="checkbox" checked={state.layerOn} onChange={(event) => state.setLayerOn(event.target.checked)} /> Schwache Zonen im Plan zeigen</label>
        {state.layerOn && <div className="le-plan-legend">
          <p className="le-hint">{LEGEND_CAPTION}</p>
          <ul aria-label="Legende Schwache Zonen (simuliert)">
            {LEGEND.map((entry) => <li key={entry.step}><span className={`le-plan-swatch le-pr-step-${entry.step}`} aria-hidden="true" style={{ backgroundImage: hatchStyle(entry.hatched) }} />{entry.label}</li>)}
            <li><span className="le-plan-ring" aria-hidden="true" />{RING_LEGEND}</li>
          </ul>
          {geometry.outsideGrid > 0 && <p className="le-hint">{geometry.outsideGrid} Zelle(n) außerhalb des Entwurfsrasters nicht eingezeichnet.</p>}
        </div>}
        <h3>Hot-Spot-Zellen (simuliert)</h3>
        {hotRows.length ? <ul className="le-plan-list">{hotRows.map((row) => <li key={row.key}><button type="button" onClick={() => state.highlightCell(row.cell!)}>{row.text}</button></li>)}</ul> : <p className="le-hint">Keine Zellen mit mindestens 10 ausgewerteten Epochen gelistet.</p>}
        {segRows.length > 0 && <><h3>Gangabschnitte (simuliert)</h3><ul className="le-plan-list">{segRows.map((row) => <li key={row.key}>{row.text}</li>)}</ul></>}
        {strategy.hasRobustness && <><h3>Kritische Beacons (simuliert)</h3>
          {critical.length ? <ul className="le-plan-list">{critical.map((row) => <li key={row.minor}><button type="button" disabled={row.elementId === null} onClick={() => row.elementId !== null && onSelectBeacon(row.elementId)}>{row.label}</button></li>)}</ul> : <p className="le-hint">Keine kritischen Beacons im Modell.</p>}</>}
      </>}
      <details open className="le-plan-details"><summary>Noch im Feld zu prüfen</summary><ul>{model.remainingFieldChecks.map((item, index) => <li key={index}>{item}</li>)}</ul></details>
      <details className="le-plan-details"><summary>Grenzen des Modells</summary><ul>{model.limits.map((item, index) => <li key={index}>{item}</li>)}</ul></details>
      <button type="button" className="le-button" onClick={state.clear}>Bericht entfernen</button>
  </>;
}
