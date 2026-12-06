import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { checkPlanFile, importSourceFor, prepareApply, sha256Hex, type ApplyPlan, type ImportSource } from "./floorplanApply";
import { compileLayerRules, DEFAULT_LAYER_RULES, type LayerRule, type ProposalKind } from "./floorplanClassify";
import { buildProposals, withKind, type Proposal, type ProposalSet, type SnapStep } from "./floorplanImport";
import { repeatAlongLine, repeatProposals, type RepeatOptions } from "./floorplanRepeat";
import { calibrate, declaredScale, type ScaleResult } from "./floorplanScale";
import { readSvgPlan, type SvgPlan, type SvgReadResult } from "./floorplanSvg";
import { XML_LIMITS } from "./floorplanXml";
import type { FloorplanWorkerReply, FloorplanWorkerRequest } from "./floorplanWorker";
import type { LayoutDocument } from "./model";
import type { Point } from "./floorplanSvg";

/** idle -> reading -> parsed (scale not confirmed) -> review (scale confirmed); apply happens in the editor. */
export type ImportPhase = "idle" | "reading" | "scale" | "review";

export interface Override { kind?: ProposalKind; accepted?: boolean }

export interface FloorplanImportState {
  phase: ImportPhase;
  /** "plan" for an SVG, "repeat" for the repeat-along-line tool. */
  source: "plan" | "repeat";
  error: string | null;
  fileName: string | null;
  plan: SvgPlan | null;
  declared: ScaleResult | null;
  scaleMode: "declared" | "calibrate";
  points: Point[];
  distance: string;
  calibrationError: string | null;
  metersPerUnit: number | null;
  scaleConfirmed: boolean;
  step: SnapStep;
  align: boolean;
  rules: LayerRule[];
  ruleErrors: string[];
  set: ProposalSet | null;
  proposals: Proposal[];
}

export interface FloorplanImport extends FloorplanImportState {
  openFile: (file: File | undefined) => Promise<void>;
  startRepeat: (a: Point, b: Point, options: RepeatOptions) => string | null;
  setScaleMode: (mode: "declared" | "calibrate") => void;
  setPoint: (index: 0 | 1, point: Point | null) => void;
  setDistance: (value: string) => void;
  applyCalibration: () => void;
  confirmScale: () => void;
  setStep: (step: SnapStep) => void;
  setAlign: (value: boolean) => void;
  setRules: (rules: LayerRule[]) => void;
  resetRules: () => void;
  setKind: (id: number, kind: ProposalKind) => void;
  setAccepted: (ids: number[], accepted: boolean) => void;
  reset: () => void;
  backToScale: () => void;
  /** Dry run of "Anwenden" against the current editor document. */
  planApply: (document: LayoutDocument) => ApplyPlan;
  importSource: () => ImportSource | null;
}

const WATCHDOG_MS = XML_LIMITS.timeoutMs;

interface Base { fileName: string; sha256: string; kind: ImportSource["kind"] }

/** Runs the reader in a worker with a hard time limit; falls back to the main thread without Worker support. */
function readInWorker(bytes: Uint8Array, workers: { current: Worker | null }): Promise<SvgReadResult> {
  if (typeof Worker === "undefined") return Promise.resolve(readSvgPlan(bytes));
  return new Promise((resolve) => {
    const worker = new Worker(new URL("./floorplanWorker.ts", import.meta.url), { type: "module" });
    workers.current = worker;
    const finish = (result: SvgReadResult) => { window.clearTimeout(timer); worker.terminate(); if (workers.current === worker) workers.current = null; resolve(result); };
    const timer = window.setTimeout(() => finish({ ok: false, error: { code: "TIMEOUT", message: `Die Verarbeitung dauerte länger als ${WATCHDOG_MS / 1000} s und wurde abgebrochen.` } }), WATCHDOG_MS);
    worker.onmessage = (event: MessageEvent<FloorplanWorkerReply>) => finish(event.data.result);
    worker.onerror = () => finish({ ok: false, error: { code: "INTERNAL", message: "Die Datei konnte nicht gelesen werden." } });
    const request: FloorplanWorkerRequest = { requestId: 1, bytes };
    worker.postMessage(request);
  });
}

export function useFloorplanImport(): FloorplanImport {
  const [phase, setPhase] = useState<ImportPhase>("idle");
  const [source, setSource] = useState<"plan" | "repeat">("plan");
  const [error, setError] = useState<string | null>(null);
  const [base, setBase] = useState<Base | null>(null);
  const [plan, setPlan] = useState<SvgPlan | null>(null);
  const [scaleMode, setScaleModeState] = useState<"declared" | "calibrate">("calibrate");
  const [points, setPoints] = useState<Point[]>([]);
  const [distance, setDistanceState] = useState("");
  const [calibrationError, setCalibrationError] = useState<string | null>(null);
  const [metersPerUnit, setMetersPerUnit] = useState<number | null>(null);
  const [scaleConfirmed, setScaleConfirmed] = useState(false);
  const [step, setStepState] = useState<SnapStep>(1);
  const [align, setAlignState] = useState(false);
  const [rules, setRulesState] = useState<LayerRule[]>(DEFAULT_LAYER_RULES.map((rule) => ({ ...rule })));
  const [overrides, setOverrides] = useState<Record<number, Override>>({});
  const [repeatSet, setRepeatSet] = useState<ProposalSet | null>(null);
  const workers = useRef<Worker | null>(null);
  const run = useRef(0);

  useEffect(() => () => { workers.current?.terminate(); }, []);

  const declared = useMemo(() => (plan ? declaredScale(plan.root) : null), [plan]);
  const compiled = useMemo(() => compileLayerRules(rules), [rules]);

  const alignSegment = useMemo(() => (align && points.length === 2 ? { a: points[0], b: points[1] } : null), [align, points]);
  const planSet = useMemo<ProposalSet | null>(() => {
    if (source !== "plan" || !plan || metersPerUnit === null) return null;
    return buildProposals(plan.shapes, { metersPerUnit, step, rules: compiled.rules, align: alignSegment });
  }, [source, plan, metersPerUnit, step, compiled.rules, alignSegment]);

  const set = source === "repeat" ? repeatSet : planSet;
  const proposals = useMemo(() => {
    if (!set) return [];
    return set.proposals.map((proposal) => {
      const override = overrides[proposal.id];
      let next = proposal;
      if (override?.kind && override.kind !== proposal.kind) next = withKind(next, override.kind, { step });
      if (override?.accepted !== undefined) next = { ...next, accepted: override.accepted && next.kind !== "ignore" && next.rect !== null };
      return next;
    });
  }, [set, overrides, step]);

  const reset = useCallback(() => {
    run.current += 1;
    workers.current?.terminate();
    workers.current = null;
    setPhase("idle"); setSource("plan"); setError(null); setBase(null); setPlan(null); setPoints([]); setDistanceState("");
    setCalibrationError(null); setMetersPerUnit(null); setScaleConfirmed(false); setOverrides({}); setRepeatSet(null); setAlignState(false);
    setScaleModeState("calibrate");
  }, []);

  const openFile = useCallback(async (file: File | undefined) => {
    if (!file) return;
    const ticket = ++run.current;
    reset();
    run.current = ticket;
    const refusal = checkPlanFile(file.name, file.type);
    if (refusal) { setError(refusal); return; }
    if (file.size > XML_LIMITS.maxFileBytes) { setError(`Die Datei ist größer als ${XML_LIMITS.maxFileBytes / 1024 / 1024} MiB.`); return; }
    setPhase("reading");
    try {
      const bytes = new Uint8Array(await file.arrayBuffer());
      const sha256 = await sha256Hex(bytes);
      const result = await readInWorker(bytes, workers);
      if (ticket !== run.current) return;
      if (!result.ok) { setError(result.error.message); setPhase("idle"); return; }
      const scale = declaredScale(result.plan.root);
      setBase({ fileName: file.name, sha256, kind: "SVG" });
      setPlan(result.plan);
      setSource("plan");
      setScaleModeState(scale.ok ? "declared" : "calibrate");
      setMetersPerUnit(scale.ok ? scale.metersPerUnit : null);
      setPhase("scale");
    } catch {
      if (ticket === run.current) { setError("Die Datei konnte nicht gelesen werden."); setPhase("idle"); }
    }
  }, [reset]);

  const startRepeat = useCallback((a: Point, b: Point, options: RepeatOptions): string | null => {
    const result = repeatAlongLine(a, b, options);
    if (!result.ok) return result.message;
    reset();
    setSource("repeat");
    setRepeatSet(repeatProposals(result.modules, step));
    setBase({ fileName: "Regalreihe (Wiederholung)", sha256: "", kind: "RASTER_TRACE" });
    setPhase("review");
    void sha256Hex(new TextEncoder().encode(JSON.stringify({ a, b, options }))).then((sha256) => setBase((current) => current && { ...current, sha256 }));
    return null;
  }, [reset, step]);

  const invalidateScale = () => setScaleConfirmed(false);
  const setScaleMode = (mode: "declared" | "calibrate") => {
    setScaleModeState(mode); invalidateScale(); setCalibrationError(null);
    setMetersPerUnit(mode === "declared" && declared?.ok ? declared.metersPerUnit : null);
  };
  const setPoint = (index: 0 | 1, point: Point | null) => {
    setPoints((current) => { const next = [...current]; if (point) next[index] = point; else next.splice(index, 1); return next.filter(Boolean); });
    setCalibrationError(null); invalidateScale();
    if (scaleMode === "calibrate") setMetersPerUnit(null);
  };
  const setDistance = (value: string) => { setDistanceState(value); setCalibrationError(null); };
  const applyCalibration = () => {
    if (points.length < 2) { setCalibrationError("Bitte zwei Punkte wählen."); return; }
    const result = calibrate(points[0], points[1], Number(distance.replace(",", ".")));
    if (!result.ok) { setCalibrationError(result.message); setMetersPerUnit(null); invalidateScale(); return; }
    setCalibrationError(null); setMetersPerUnit(result.metersPerUnit); invalidateScale();
  };
  const confirmScale = () => { if (set && set.extentStatus !== "block" && set.extentStatus !== "empty") { setScaleConfirmed(true); setPhase("review"); } };

  const setStep = (value: SnapStep) => {
    setStepState(value);
    if (source === "repeat") setRepeatSet((current) => current && repeatProposals(current.proposals.map((p) => ({ kind: "shelf" as const, rect: p.raw! })), value));
  };
  const setAlign = (value: boolean) => { setAlignState(value); invalidateScale(); setPhase("scale"); };
  const setRules = (next: LayerRule[]) => setRulesState(next);
  const resetRules = () => setRulesState(DEFAULT_LAYER_RULES.map((rule) => ({ ...rule })));
  const setKind = (id: number, kind: ProposalKind) => setOverrides((current) => ({ ...current, [id]: { ...current[id], kind, accepted: kind !== "ignore" } }));
  const setAccepted = (ids: number[], accepted: boolean) => setOverrides((current) => {
    const next = { ...current };
    for (const id of ids) next[id] = { ...next[id], accepted };
    return next;
  });

  const backToScale = () => { setScaleConfirmed(false); setPhase(source === "plan" ? "scale" : "review"); };
  const planApply = (document: LayoutDocument): ApplyPlan => prepareApply(document, proposals.filter((proposal) => proposal.accepted));
  const importSource = (): ImportSource | null => base ? importSourceFor(base.kind, base.fileName, base.sha256, proposals.length, proposals.filter((proposal) => proposal.accepted).length) : null;

  return {
    phase, source, error, fileName: base?.fileName ?? null, plan, declared, scaleMode, points, distance, calibrationError, metersPerUnit, scaleConfirmed,
    step, align, rules, ruleErrors: compiled.errors.map((entry) => entry.message), set, proposals,
    openFile, startRepeat, setScaleMode, setPoint, setDistance, applyCalibration, confirmScale, setStep, setAlign, setRules, resetRules, setKind, setAccepted, reset, backToScale, planApply, importSource,
  };
}
