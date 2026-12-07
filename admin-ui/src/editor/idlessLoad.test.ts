import assert from "node:assert/strict";
import test from "node:test";
import { DRAFT_FORMAT, decideDraftOffer, type LocalDraftRecord } from "./localDraft";
import { applyCommand, createEditorState, isDirty, markSaved, redo, undo, type LayoutDocument } from "./model";
import { guardReadOnly } from "./readOnly";

const idless = (): LayoutDocument => ({
  shopName: "S", gridSize: { width: 20, height: 20 },
  elements: [{ type: "shelf", x: 1, y: 1, width: 2, height: 1 }],
});
const mixed = (): LayoutDocument => ({
  shopName: "S", gridSize: { width: 20, height: 20 },
  elements: [
    { id: 7, type: "entrance", x: 1, y: 1, width: 3, height: 1 },
    { type: "shelf", x: 4, y: 4, width: 2, height: 1 },
    { id: null as unknown as undefined, type: "shelf", x: 8, y: 4, width: 2, height: 1 },
  ],
});

test("a document without ids loads clean with id 1", () => {
  const state = createEditorState(idless());
  assert.equal(state.document.elements[0].id, 1);
  assert.equal(isDirty(state), false);
  assert.equal(state.idsPending, true);
  assert.equal(state.past.length, 0);
});

test("ids are assigned after the largest id in array order and null counts as missing", () => {
  const state = createEditorState(mixed());
  assert.deepEqual(state.document.elements.map((e) => e.id), [7, 8, 9]);
});

test("the same input gives the same state", () => {
  assert.deepEqual(createEditorState(mixed()), createEditorState(mixed()));
});

test("existing ids stay and a string id blocks its number", () => {
  const doc = mixed();
  doc.elements[0].id = "9";
  doc.elements[2] = { type: "wall", x: 0, y: 0 };
  const state = createEditorState(doc);
  assert.equal(state.document.elements[0].id, "9");
  assert.equal(state.document.elements[1].id, 1);
  assert.equal(state.document.elements[2].id, 2);
  const withIds = createEditorState({ ...idless(), elements: [{ id: 5, type: "shelf", x: 1, y: 1 }] });
  assert.equal(withIds.idsPending, false);
  assert.equal(withIds.document.elements[0].id, 5);
});

test("markSaved clears idsPending", () => {
  const state = markSaved(createEditorState(idless()));
  assert.equal(state.idsPending, false);
  assert.equal(isDirty(state), false);
});

test("undo to the load keeps idsPending, an edit is dirty against the assigned load", () => {
  const loaded = createEditorState(idless());
  let state = applyCommand(loaded, { type: "move", id: 1, x: 5, y: 5 });
  assert.equal(isDirty(state), true);
  assert.equal(state.savedSignature, loaded.savedSignature);
  state = undo(state);
  assert.equal(isDirty(state), false);
  assert.equal(state.idsPending, true);
  state = redo(state);
  assert.equal(state.idsPending, true);
});

test("a draft of an edited session matches the next visit", () => {
  const first = applyCommand(createEditorState(mixed()), { type: "move", id: 8, x: 6, y: 6 });
  const record: LocalDraftRecord = { format: DRAFT_FORMAT, savedAt: new Date().toISOString(), baseSignature: first.savedSignature, document: first.document };
  const next = createEditorState(mixed());
  assert.deepEqual(decideDraftOffer(record, next.savedSignature), { kind: "offer", baseChanged: false });
});

test("read-only guard keeps an id-less load clean and pending", () => {
  const state = createEditorState(idless());
  const guarded = guardReadOnly(true, state, applyCommand(state, { type: "move", id: 1, x: 5, y: 5 }));
  assert.equal(guarded.idsPending, true);
  assert.equal(isDirty(guarded), false);
  assert.equal(guarded.past.length, 0);
});
