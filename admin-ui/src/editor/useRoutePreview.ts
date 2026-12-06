import { useEffect, useMemo, useRef, useState } from "react";
import type { LayoutElement } from "./model";
import { COVERAGE_WORKER_THRESHOLD } from "./coverageView";
import { clearMissingEndpoints, computeRoutePreview, type RouteEndpoint, type RouteEndpoints, type RoutePreviewResult } from "./routePreview";
import type { RoutePreviewWorkerReply, RoutePreviewWorkerRequest } from "./routePreview.worker";

export interface RoutePreviewState {
  enabled: boolean;
  setEnabled: (value: boolean) => void;
  endpoints: RouteEndpoints;
  setEndpoint: (which: "start" | "end", endpoint: RouteEndpoint | null) => void;
  clear: () => void;
  /** Which endpoint the next click on the canvas sets; null when not picking. */
  picking: "start" | "end" | null;
  setPicking: (which: "start" | "end" | null) => void;
  /** Sets the picked endpoint to a point of the plan (world coordinates in metres) and ends picking. */
  pickAt: (point: { x: number; y: number }) => void;
  /** Result for exactly the current elements and endpoints; null while it is computed (never a stale one). */
  result: RoutePreviewResult | null;
  busy: boolean;
  /** The worker failed: "Routenvorschau nicht verfügbar". */
  failed: boolean;
  /** Which endpoints were cleared because their element was deleted (until the next choice). */
  clearedNotice: Array<"start" | "end">;
}

type GridSize = { width: number; height: number };
interface Computed { id: number; result: RoutePreviewResult }

let inputCounter = 0;

/**
 * View-only route preview. Never writes into the document. The result is bound to the input it was computed for; grids
 * above the coverage threshold are computed in a worker (one request in flight, newer input replaces the queued one,
 * replies for superseded input are dropped).
 */
export function useRoutePreview(gridSize: GridSize, elements: LayoutElement[], active = true): RoutePreviewState {
  const [enabled, setEnabled] = useState(false);
  const [chosen, setChosen] = useState<RouteEndpoints>({ start: null, end: null });
  const [picking, setPicking] = useState<"start" | "end" | null>(null);
  const [clearedNotice, setClearedNotice] = useState<Array<"start" | "end">>([]);

  // An endpoint whose element was deleted is cleared, with a message.
  useEffect(() => {
    const { endpoints, cleared } = clearMissingEndpoints(chosen, elements);
    if (cleared.length === 0) return;
    setChosen(endpoints);
    setClearedNotice((previous) => [...new Set([...previous, ...cleared])]);
  }, [chosen, elements]);

  useEffect(() => { if (!enabled) { setWorkerFailed(false); setPicking(null); } }, [enabled]);

  const run = enabled && active;
  const useWorker = run && gridSize.width * gridSize.height > COVERAGE_WORKER_THRESHOLD;
  const [workerFailed, setWorkerFailed] = useState(false);
  const viaWorker = useWorker && !workerFailed;
  const failed = useWorker && workerFailed;

  const input = useMemo(() => ({ id: ++inputCounter, gridSize, elements, endpoints: chosen }), [gridSize, elements, chosen]);
  const inline = useMemo<Computed | null>(() => {
    if (!run || useWorker) return null;
    try { return { id: input.id, result: computeRoutePreview({ gridSize, elements }, chosen) }; } catch { return null; }
  }, [run, useWorker, input, gridSize, elements, chosen]);

  const [fromWorker, setFromWorker] = useState<Computed | null>(null);
  const worker = useRef<{ instance: Worker | null; inFlight: boolean; pending: RoutePreviewWorkerRequest | null; latest: number }>({ instance: null, inFlight: false, pending: null, latest: 0 });

  useEffect(() => {
    const state = worker.current;
    const dispose = () => { state.instance?.terminate(); state.instance = null; state.inFlight = false; state.pending = null; };
    const flush = () => {
      if (!state.instance || state.inFlight || !state.pending) return;
      state.instance.postMessage(state.pending);
      state.inFlight = true;
      state.pending = null;
    };
    if (!viaWorker) { dispose(); setFromWorker(null); return; }
    if (!state.instance) {
      try {
        const instance = new Worker(new URL("./routePreview.worker.ts", import.meta.url), { type: "module" });
        instance.onmessage = (event: MessageEvent<RoutePreviewWorkerReply>) => {
          if (state.instance !== instance) return;
          const reply = event.data;
          state.inFlight = false;
          if (reply.requestId === state.latest) {
            if ("error" in reply) { dispose(); setWorkerFailed(true); return; }
            setFromWorker({ id: reply.requestId, result: reply.result });
          }
          flush();
        };
        instance.onerror = () => { if (state.instance === instance) { dispose(); setWorkerFailed(true); } };
        state.instance = instance;
      } catch { setWorkerFailed(true); return; }
    }
    state.latest = input.id;
    state.pending = { requestId: input.id, gridSize, elements, endpoints: chosen };
    flush();
  }, [viaWorker, input, gridSize, elements, chosen]);

  useEffect(() => () => { worker.current.instance?.terminate(); worker.current.instance = null; }, []);

  const computed = useWorker ? fromWorker : inline;
  const current = computed !== null && computed.id === input.id ? computed.result : null;

  return {
    enabled,
    setEnabled,
    endpoints: chosen,
    setEndpoint: (which, endpoint) => { setChosen((previous) => ({ ...previous, [which]: endpoint })); setClearedNotice((previous) => previous.filter((item) => item !== which)); },
    clear: () => { setChosen({ start: null, end: null }); setClearedNotice([]); setPicking(null); },
    picking: run ? picking : null,
    setPicking,
    pickAt: (point) => {
      if (!picking) return;
      setChosen((previous) => ({ ...previous, [picking]: { kind: "point", x: point.x, y: point.y } }));
      setClearedNotice((previous) => previous.filter((item) => item !== picking));
      setPicking(null);
    },
    result: run ? current : null,
    busy: run && !failed && current === null,
    failed,
    clearedNotice,
  };
}
