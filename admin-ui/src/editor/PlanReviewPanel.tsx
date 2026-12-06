import { lazy, Suspense, useRef } from "react";
import type { ElementId, LayoutElement } from "./model";
import { PLAN_REPORT_MAX_BYTES, REVIEW_FIRST_LINE, REVIEW_HEADLINE } from "./planReportText";
import type { PlanReviewState } from "./usePlanReview";

// The report body (view helpers, tables, lists) is loaded when the first report is opened; the panel shell stays in the editor chunk.
const PlanReviewBody = lazy(() => import("./PlanReviewBody"));

const ERROR_PREVIEW = 5;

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
      await state.load(await file.text());
    } catch {
      state.setErrors(["Die Datei konnte nicht gelesen werden."]);
    } finally {
      if (inputRef.current) inputRef.current.value = "";
    }
  };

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
    {model && plan && <Suspense fallback={<p className="le-hint">Bericht wird geöffnet …</p>}>
      <PlanReviewBody state={state} model={model} plan={plan} strategy={strategy} match={match} warnings={warnings} gridSize={gridSize} elements={elements} onSelectBeacon={onSelectBeacon} />
    </Suspense>}
  </section>;
}
