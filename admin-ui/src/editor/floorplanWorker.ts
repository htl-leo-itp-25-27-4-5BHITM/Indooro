/**
 * Web Worker for reading a floor-plan SVG: tokenizer plus geometry only, no DOM. The caller enforces the 10 s limit
 * by terminating the worker (see useFloorplanImport). Protocol: request {requestId, bytes} -> reply {requestId, result}.
 */
import { readSvgPlan, type SvgReadResult } from "./floorplanSvg";

export interface FloorplanWorkerRequest { requestId: number; bytes: Uint8Array }
export interface FloorplanWorkerReply { requestId: number; result: SvgReadResult }

const scope = self as unknown as {
  onmessage: ((event: MessageEvent<FloorplanWorkerRequest>) => void) | null;
  postMessage: (reply: FloorplanWorkerReply) => void;
};

scope.onmessage = (event: MessageEvent<FloorplanWorkerRequest>) => {
  const { requestId, bytes } = event.data;
  let result: SvgReadResult;
  try {
    result = readSvgPlan(bytes);
  } catch {
    result = { ok: false, error: { code: "INTERNAL", message: "Die Datei konnte nicht gelesen werden." } };
  }
  scope.postMessage({ requestId, result });
};
