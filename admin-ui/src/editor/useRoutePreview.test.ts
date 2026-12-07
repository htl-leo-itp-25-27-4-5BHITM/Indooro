import assert from "node:assert/strict";
import test, { afterEach, beforeEach } from "node:test";
import { createElement, act, type ReactElement } from "react";
import { createRoot, type Root } from "react-dom/client";
import { COVERAGE_WORKER_THRESHOLD } from "./coverageView";
import { createEditorState, isDirty, type LayoutDocument, type LayoutElement } from "./model";
import { computeRoutePreview, type RouteEndpoints } from "./routePreview";
import type { RoutePreviewWorkerReply, RoutePreviewWorkerRequest } from "./routePreview.worker";
import { useRoutePreview, type RoutePreviewState } from "./useRoutePreview";

// Hook tests without a DOM: the probe component renders null, so React DOM only needs a container object.
(globalThis as { IS_REACT_ACT_ENVIRONMENT?: boolean }).IS_REACT_ACT_ENVIRONMENT = true;

class FakeWorker {
  static instances: FakeWorker[] = [];
  posted: RoutePreviewWorkerRequest[] = [];
  terminated = false;
  onmessage: ((event: { data: RoutePreviewWorkerReply }) => void) | null = null;
  onerror: (() => void) | null = null;
  constructor(readonly url: URL | string, readonly options?: unknown) { FakeWorker.instances.push(this); }
  postMessage(message: RoutePreviewWorkerRequest) { this.posted.push(message); }
  terminate() { this.terminated = true; }
  reply(reply: RoutePreviewWorkerReply) { this.onmessage?.({ data: reply }); }
}

const realWorker = (globalThis as { Worker?: unknown }).Worker;
const realWindow = (globalThis as { window?: unknown }).window;
let root: Root;
let latest: RoutePreviewState;

beforeEach(() => {
  FakeWorker.instances = [];
  (globalThis as { Worker?: unknown }).Worker = FakeWorker;
  (globalThis as { window?: unknown }).window = { event: undefined, document: { activeElement: null }, HTMLIFrameElement: class {} }; // the few window members React DOM reads while committing
  const container = { nodeType: 1, tagName: "DIV", namespaceURI: "http://www.w3.org/1999/xhtml", ownerDocument: null, addEventListener() {}, removeEventListener() {}, appendChild() {}, removeChild() {} };
  root = createRoot(container as unknown as Element);
});
afterEach(async () => {
  await act(async () => { root.unmount(); });
  (globalThis as { Worker?: unknown }).Worker = realWorker;
  (globalThis as { window?: unknown }).window = realWindow;
});

type Grid = { width: number; height: number };
function Probe(props: { gridSize: Grid; elements: LayoutElement[] }): null {
  latest = useRoutePreview(props.gridSize, props.elements);
  return null;
}
const render = (gridSize: Grid, elements: LayoutElement[]) => act(async () => { root.render(createElement(Probe, { gridSize, elements }) as ReactElement); });
/** Lets the lazily imported route module load and the effects that depend on it run. */
const settle = () => act(async () => { for (let i = 0; i < 20; i++) await new Promise((resolve) => setImmediate(resolve)); });

const shelf = (x: number): LayoutElement => ({ id: 2, type: "shelf", category: "110/1", layoutCode: "110/1/1/1", label: "Regal A", x, y: 2, width: 3, height: 1 });
const draft = (shelfX: number): LayoutElement[] => [{ id: 1, type: "entrance", x: 0, y: 2, width: 1, height: 1 }, shelf(shelfX)];
const END: RouteEndpoints["end"] = { kind: "target", elementId: 2 };

test("fast drag: with a large layout only the result for the last input is shown, one request in flight, stale replies dropped", async () => {
  const grid: Grid = { width: 100, height: 60 };
  assert.ok(grid.width * grid.height > COVERAGE_WORKER_THRESHOLD);
  const v1 = draft(20), v2 = draft(30), v3 = draft(40), v4 = draft(50);

  await render(grid, v1);
  await act(async () => { latest.setEnabled(true); });
  await settle();
  await act(async () => { latest.setEndpoint("end", END); });
  await settle();

  // The large layout goes to the worker, which is created once; nothing is computed on the main thread.
  assert.equal(FakeWorker.instances.length, 1);
  const worker = FakeWorker.instances[0];
  assert.equal(worker.posted.length, 1);
  const first = worker.posted[0];
  assert.deepEqual(first.elements, v1);
  assert.equal(latest.result, null);
  assert.equal(latest.busy, true);

  // Three more inputs arrive while the first request is still in flight (the drag).
  await render(grid, v2);
  await render(grid, v3);
  await render(grid, v4);
  assert.equal(worker.posted.length, 1, "at most one request in flight");
  assert.equal(latest.result, null, "no stale result is shown while newer input waits");
  assert.equal(latest.busy, true);

  // The reply for the superseded first input is dropped; the queued latest input is sent next, only that one.
  await act(async () => { worker.reply({ requestId: first.requestId, result: computeRoutePreview({ gridSize: grid, elements: v1 }, { start: null, end: END }) }); });
  assert.equal(latest.result, null, "reply for a superseded input is not shown");
  assert.equal(latest.busy, true);
  assert.equal(worker.posted.length, 2, "v2 and v3 were replaced in the queue, never sent");
  const second = worker.posted[1];
  assert.deepEqual(second.elements, v4);
  assert.ok(second.requestId > first.requestId);

  // The reply for the last input is shown, and it is the result for exactly that geometry.
  const expected = computeRoutePreview({ gridSize: grid, elements: v4 }, { start: null, end: END });
  await act(async () => { worker.reply({ requestId: second.requestId, result: expected }); });
  assert.equal(latest.busy, false);
  assert.deepEqual(latest.result, expected);
  assert.equal(latest.failed, false);
  const staleFor1 = computeRoutePreview({ gridSize: grid, elements: v1 }, { start: null, end: END });
  assert.notDeepEqual(latest.result, staleFor1, "the v1 and v4 results differ, so the check above is meaningful");

  // A late reply for an older request does not replace the shown result.
  await act(async () => { worker.reply({ requestId: first.requestId, result: staleFor1 }); });
  assert.deepEqual(latest.result, expected);
});

test("preview does not touch the draft: unchanged document, no undo or redo, not dirty, so saving is not offered as changed", async () => {
  const grid: Grid = { width: 12, height: 6 };
  const document: LayoutDocument = { shopName: "t", gridSize: grid, elements: draft(4) };
  const editor = createEditorState(document);
  const before = JSON.stringify(editor);
  const elementsRef = editor.document.elements;
  assert.equal(isDirty(editor), false);

  await render(grid, editor.document.elements);
  await act(async () => { latest.setEnabled(true); });
  await settle();
  await act(async () => { latest.setEndpoint("end", END); });
  await settle();
  await act(async () => { latest.setPicking("start"); });
  await act(async () => { latest.pickAt({ x: 0.5, y: 2.5 }); });
  await settle();

  // The preview really ran (inline, small grid) and found a route, so the assertions below are about a used preview.
  assert.equal(FakeWorker.instances.length, 0);
  assert.equal(latest.result?.route?.status, "route");

  assert.equal(JSON.stringify(editor), before, "editor state, document included, is unchanged");
  assert.equal(editor.document.elements, elementsRef);
  assert.equal(editor.past.length, 0, "undo stays unavailable");
  assert.equal(editor.future.length, 0, "redo stays unavailable");
  assert.equal(isDirty(editor), false, "not dirty: the save indicator and the save button keep their unchanged state");
  assert.equal(editor.savedSignature, createEditorState(document).savedSignature);
});
