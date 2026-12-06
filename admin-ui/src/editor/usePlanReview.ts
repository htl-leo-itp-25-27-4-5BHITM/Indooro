import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import type { LayoutElement } from "./model";
import { matchDraft, parsePlanReport, type DraftMatch, type PlanReview, type PlanReviewModel, type StrategyReview } from "./planReport";

const HIGHLIGHT_MS = 2000;

export interface PlanReviewState {
  model: PlanReviewModel | null;
  warnings: string[];
  errors: string[];
  plan: PlanReview | null;
  strategy: StrategyReview | null;
  selectPlan: (id: string) => void;
  selectStrategy: (id: string) => void;
  match: DraftMatch | null;
  layerOn: boolean;
  setLayerOn: (value: boolean) => void;
  highlight: { x: number; y: number } | null;
  highlightCell: (cell: { x: number; y: number }) => void;
  /** Parses report text; a failure keeps the previous report. */
  load: (text: string) => boolean;
  setErrors: (errors: string[]) => void;
  clear: () => void;
}

/**
 * Plan review state. The report lives in memory only: not in the layout document, the undo history or any storage.
 * `elements` are the draft elements including a drag preview.
 */
export function usePlanReview(gridSize: { width: number; height: number }, elements: LayoutElement[]): PlanReviewState {
  const [model, setModel] = useState<PlanReviewModel | null>(null);
  const [warnings, setWarnings] = useState<string[]>([]);
  const [errors, setErrors] = useState<string[]>([]);
  const [planId, setPlanId] = useState<string | null>(null);
  const [strategyId, setStrategyId] = useState<string | null>(null);
  const [layerChoice, setLayerChoice] = useState<boolean | null>(null);
  const [highlight, setHighlight] = useState<{ x: number; y: number } | null>(null);
  const timer = useRef<number | null>(null);
  useEffect(() => () => { if (timer.current !== null) window.clearTimeout(timer.current); }, []);

  const plan = useMemo(() => model?.plans.find((p) => p.id === planId) ?? model?.plans[0] ?? null, [model, planId]);
  const strategy = useMemo(() => plan?.strategies.find((s) => s.strategy === strategyId) ?? plan?.strategies[0] ?? null, [plan, strategyId]);
  const match = useMemo(() => (model && plan ? matchDraft(model.gridSize, plan, { gridSize, elements }) : null), [model, plan, gridSize, elements]);
  const layerOn = !!strategy && (layerChoice ?? match?.fits ?? false);

  const load = useCallback((text: string) => {
    const out = parsePlanReport(text);
    if (!out.report) { setErrors(out.errors); return false; }
    setErrors([]);
    setModel(out.report);
    setWarnings(out.warnings);
    setPlanId(out.report.plans[0]?.id ?? null);
    setStrategyId(null);
    setLayerChoice(null);
    setHighlight(null);
    return true;
  }, []);
  const clear = useCallback(() => { setModel(null); setWarnings([]); setErrors([]); setPlanId(null); setStrategyId(null); setLayerChoice(null); setHighlight(null); }, []);
  const highlightCell = useCallback((cell: { x: number; y: number }) => {
    setLayerChoice(true);
    setHighlight(cell);
    if (timer.current !== null) window.clearTimeout(timer.current);
    timer.current = window.setTimeout(() => setHighlight(null), HIGHLIGHT_MS);
  }, []);
  return { model, warnings, errors, plan, strategy, selectPlan: (id) => { setPlanId(id); setStrategyId(null); setLayerChoice(null); }, selectStrategy: setStrategyId, match, layerOn, setLayerOn: setLayerChoice, highlight, highlightCell, load, setErrors, clear };
}
