/**
 * Web Worker for the route preview of large layouts. Pure module, no DOM access.
 * Protocol: request {requestId, gridSize, elements, endpoints} -> reply {requestId, result} or {requestId, error}.
 */
import { computeRoutePreview, type RouteEndpoints, type RoutePreviewResult } from "./routePreview";
import type { LayoutElement } from "./model";

export interface RoutePreviewWorkerRequest {
  requestId: number;
  gridSize: { width: number; height: number };
  elements: LayoutElement[];
  endpoints: RouteEndpoints;
}

export type RoutePreviewWorkerReply = { requestId: number; result: RoutePreviewResult } | { requestId: number; error: string };

const scope = self as unknown as {
  onmessage: ((event: MessageEvent<RoutePreviewWorkerRequest>) => void) | null;
  postMessage: (reply: RoutePreviewWorkerReply) => void;
};

scope.onmessage = (event: MessageEvent<RoutePreviewWorkerRequest>) => {
  const { requestId, gridSize, elements, endpoints } = event.data;
  try {
    scope.postMessage({ requestId, result: computeRoutePreview({ gridSize, elements }, endpoints) });
  } catch (cause) {
    scope.postMessage({ requestId, error: cause instanceof Error ? cause.message : "Routenvorschau nicht verfügbar." });
  }
};
