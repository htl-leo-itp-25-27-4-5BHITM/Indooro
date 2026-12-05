import { useEffect, useRef, useState } from "react";
import { analyzeReachability, type ReachabilityResult } from "./reachability";
import type { ReachabilityWorkerReply, ReachabilityWorkerRequest } from "./reachability.worker";
import type { LayoutElement } from "./model";

export interface ReachabilityState {
  enabled: boolean;
  setEnabled: (value: boolean) => void;
  /** Last finished result; null while off or before the first result. */
  result: ReachabilityResult | null;
  busy: boolean;
}

const DEBOUNCE_MS = 250;
/** Grids up to this many cells are analysed inline (a few milliseconds); larger ones go to a worker. */
const WORKER_THRESHOLD_CELLS = 250_000;

/**
 * View-only reachability for the editor. Input changes are debounced; the analysis runs in a worker (inline when no
 * worker is available), and replies for superseded requests are dropped.
 */
export function useReachability(gridSize: { width: number; height: number }, elements: LayoutElement[]): ReachabilityState {
  const [enabled, setEnabled] = useState(true);
  const [result, setResult] = useState<ReachabilityResult | null>(null);
  const [busy, setBusy] = useState(false);
  const worker = useRef<Worker | null>(null);
  const latest = useRef(0);

  useEffect(() => {
    if (!enabled) {
      setResult(null);
      setBusy(false);
      return;
    }
    setBusy(true);
    const timer = window.setTimeout(() => {
      latest.current += 1;
      const requestId = latest.current;
      const runInline = () => {
        try { if (requestId === latest.current) setResult(analyzeReachability({ gridSize, elements })); } finally { if (requestId === latest.current) setBusy(false); }
      };
      try {
        if (gridSize.width * gridSize.height <= WORKER_THRESHOLD_CELLS) { runInline(); return; }
        if (!worker.current) {
          const instance = new Worker(new URL("./reachability.worker.ts", import.meta.url), { type: "module" });
          instance.onmessage = (event: MessageEvent<ReachabilityWorkerReply>) => {
            const reply = event.data;
            if (reply.requestId !== latest.current) return;
            if ("error" in reply) { setBusy(false); return; }
            setResult(reply.result);
            setBusy(false);
          };
          instance.onerror = () => { instance.terminate(); worker.current = null; runInline(); };
          worker.current = instance;
        }
        const request: ReachabilityWorkerRequest = { requestId, gridSize, elements };
        worker.current.postMessage(request);
      } catch {
        worker.current = null;
        runInline();
      }
    }, DEBOUNCE_MS);
    return () => window.clearTimeout(timer);
  }, [enabled, gridSize, elements]);

  useEffect(() => () => { worker.current?.terminate(); worker.current = null; }, []);

  return { enabled, setEnabled, result, busy };
}
