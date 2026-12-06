import { useMemo, useRef } from "react";
import type { ElementId, LayoutElement } from "./model";
import { PLAN_REPORT_MAX_BYTES } from "./planReport";
import {
  comparisonLine, COVERAGE_ONLY_TEXT, criticalRows, hotCellRows, LEGEND, LEGEND_CAPTION, layerGeometry, matchLine, MATCH_LIMIT_TEXT, RING_LEGEND,
  REVIEW_FIRST_LINE, REVIEW_HEADLINE, segmentRows, STALE_TEXT, statusText, summaryRows
} from "./planReportView";
import type { PlanReviewState } from "./usePlanReview";

const ERROR_PREVIEW = 5;
const hatchStyle = (hatched: boolean) => (hatched ? "repeating-linear-gradient(45deg, #7a1d22 0 2px, #fff 2px 4px)" : undefined);

/** Left-panel block (store mode): loads a plan-report.json and shows its simulated figures. Read-only. */
export function PlanReviewPanel({ state, gridSize, elements, disabled, onSelectBeacon }: {
  state: PlanReviewState;
  gridSize: { width: number; height: number };
  elements: LayoutElement[];
  disabled: boolean;
  onSelectBeacon: (id: ElementId) => void;
}) {
  const inputRef = useRef<HTMLInputElement>(null);
  const { model, plan, strategy, match, errors, warnings } = state;

  const readFile = async (file: File | undefined) => {
    if (!file) return;
    try {
      if (file.size > PLAN_REPORT_MAX_BYTES) { state.setErrors(["Die Datei ist größer als 5 MB."]); return; }
      state.load(await file.text());
    } catch {
      state.setErrors(["Die Datei konnte nicht gelesen werden."]);
    } finally {
      if (inputRef.current) inputRef.current.value = "";
    }
  };

  const rows = useMemo(() => (model && plan ? summaryRows(model, plan, strategy) : []), [model, plan, strategy]);
  const matchText = model && match ? matchLine(match, model.gridSize, gridSize) : null;
  const stale = !!matchText && !matchText.fits;
  const hotRows = hotCellRows(strategy);
  const segRows = segmentRows(strategy);
  const critical = criticalRows(strategy, elements);
  const comparison = model && plan ? comparisonLine(model, strategy) : null;
  const geometry = layerGeometry(strategy, gridSize, elements);

  return <section className="le-plan-review" aria-label="Plan-Prüfung (simuliert)">
    <h2>{REVIEW_HEADLINE}</h2>
    <p className="le-plan-review-label"><strong>{REVIEW_FIRST_LINE}</strong></p>
    <p className="le-hint">Öffnet einen <code>plan-report.json</code> aus der Simulation. Der Bericht bleibt nur im Speicher und verändert den Entwurf nicht.</p>
    <button type="button" className="le-button" disabled={disabled} onClick={() => inputRef.current?.click()}>Bericht laden (JSON)</button>
    <input ref={inputRef} className="le-plan-file-input" type="file" accept=".json,application/json" aria-label="Plan-Bericht (plan-report.json) laden" disabled={disabled} onChange={(event) => void readFile(event.target.files?.[0])} />
    {errors.length > 0 && <div role="alert" className="le-plan-errors">
      <p>Bericht nicht übernommen:</p>
      <ul>{errors.slice(0, ERROR_PREVIEW).map((error, index) => <li key={index}>{error}</li>)}</ul>
      {errors.length > ERROR_PREVIEW && <p>… und {errors.length - ERROR_PREVIEW} weitere.</p>}
    </div>}
    {model && plan && <>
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
    </>}
  </section>;
}

/** View-only layer inside the canvas transform: hot cells in three steps (hatch on the top step) and rings on critical beacons. */
export function PlanReviewLayer({ state, gridSize, elements }: { state: PlanReviewState; gridSize: { width: number; height: number }; elements: LayoutElement[] }) {
  const { strategy, layerOn, highlight } = state;
  const geometry = useMemo(() => layerGeometry(layerOn ? strategy : null, gridSize, elements), [layerOn, strategy, gridSize, elements]);
  if (!layerOn || (!geometry.cells.length && !geometry.rings.length && !highlight)) return null;
  return <g className="le-plan-review-layer" pointerEvents="none" aria-hidden="true">
    <defs>
      <pattern id="le-plan-review-hatch" width={0.5} height={0.5} patternUnits="userSpaceOnUse" patternTransform="rotate(45)"><line x1={0} y1={0} x2={0} y2={0.5} stroke="#fff" strokeWidth={0.12} /></pattern>
    </defs>
    {geometry.cells.map((cell) => <g key={`${cell.x}:${cell.y}`} data-testid="plan-review-cell" data-step={cell.step}>
      <rect className={`le-pr-step-${cell.step}`} x={cell.x} y={cell.y} width={1} height={1} fillOpacity={0.55} />
      {cell.hatched && <rect x={cell.x} y={cell.y} width={1} height={1} fill="url(#le-plan-review-hatch)" />}
    </g>)}
    {geometry.rings.map((ring) => <circle key={ring.minor} data-testid="plan-review-ring" className="le-plan-ring-svg" cx={ring.x} cy={ring.y} r={0.7} fill="none" strokeWidth={0.08} strokeDasharray="0.2 0.15" />)}
    {highlight && <rect data-testid="plan-review-highlight" className="le-plan-highlight" x={highlight.x - 0.1} y={highlight.y - 0.1} width={1.2} height={1.2} fill="none" strokeWidth={0.12} />}
  </g>;
}
