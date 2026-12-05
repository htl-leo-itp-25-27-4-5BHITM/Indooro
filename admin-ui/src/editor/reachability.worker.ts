/**
 * Web Worker for the reachability analysis of large layouts. Pure module, no DOM access.
 * Protocol: request {requestId, gridSize, elements, boundary?} -> reply {requestId, result} or {requestId, error}.
 */
import { analyzeReachability, type ReachabilityResult } from "./reachability";
import type { LayoutElement } from "./model";

export interface ReachabilityWorkerRequest {
  requestId: number;
  gridSize: { width: number; height: number };
  elements: LayoutElement[];
  boundary?: unknown;
}

export type ReachabilityWorkerReply = { requestId: number; result: ReachabilityResult } | { requestId: number; error: string };

const scope = self as unknown as {
  onmessage: ((event: MessageEvent<ReachabilityWorkerRequest>) => void) | null;
  postMessage: (reply: ReachabilityWorkerReply) => void;
};

scope.onmessage = (event: MessageEvent<ReachabilityWorkerRequest>) => {
  const { requestId, gridSize, elements, boundary } = event.data;
  try {
    scope.postMessage({ requestId, result: analyzeReachability({ gridSize, elements, boundary }) });
  } catch (cause) {
    scope.postMessage({ requestId, error: cause instanceof Error ? cause.message : "Erreichbarkeit konnte nicht berechnet werden." });
  }
};
