import assert from "node:assert/strict";
import test from "node:test";
import { readFileSync } from "node:fs";
import { applyCommand, createEditorState, redo, replaceDocument, selectElement, undo, type EditorState, type LayoutDocument } from "./model";
import { guardReadOnly, isEditorReadOnly, READ_ONLY_REASON } from "./readOnly";
import type { StaffRole } from "../routes";

const layout = (): LayoutDocument => JSON.parse(readFileSync(new URL("./fixtures/store-layout.json", import.meta.url), "utf8")) as LayoutDocument;
const withHistory = (): EditorState => {
  let state = createEditorState(layout());
  state = applyCommand(state, { type: "move", id: 2, x: 10, y: 10 });
  return undo(state); // one entry in `future`, none in `past`
};

test("isEditorReadOnly is false for the four writing roles", () => {
  for (const role of ["admin", "region-manager", "store-manager", "store-editor"]) assert.equal(isEditorReadOnly(role), false, role);
});

test("isEditorReadOnly is true for the viewer and for unknown or missing roles", () => {
  for (const role of ["store-viewer", null, undefined, "", "unknown", "intern"]) assert.equal(isEditorReadOnly(role), true, String(role));
});

// A Record over StaffRole fails to typecheck when the type gains a member that this table does not cover.
const EXPECTED_READ_ONLY: Record<StaffRole, boolean> = { admin: false, "region-manager": false, "store-manager": false, "store-editor": false, "store-viewer": true };

test("every StaffRole is covered: only the viewer is read-only", () => {
  const roles = Object.keys(EXPECTED_READ_ONLY) as StaffRole[];
  assert.equal(roles.length, 5);
  for (const role of roles) assert.equal(isEditorReadOnly(role), EXPECTED_READ_ONLY[role], role);
});

test("READ_ONLY_REASON is a non-empty German text that starts with Nur Lesen", () => {
  assert.ok(READ_ONLY_REASON.startsWith("Nur Lesen"));
});

test("guardReadOnly applies a selection-only change", () => {
  const state = createEditorState(layout());
  const next = selectElement(state, 2);
  assert.notEqual(next, state);
  assert.equal(guardReadOnly(true, state, next), next);
});

test("guardReadOnly drops every document change driven by the real model functions", () => {
  const state = createEditorState(layout());
  const other: LayoutDocument = { ...layout(), shopName: "Anderer Markt", elements: [] };
  const history = withHistory();
  const changes: Array<[string, EditorState, EditorState]> = [
    ["move", state, applyCommand(state, { type: "move", id: 2, x: 12, y: 12 })],
    ["delete", state, applyCommand(state, { type: "delete", id: 2 })],
    ["patch", state, applyCommand(state, { type: "patch", id: 2, changes: { label: "X" } })],
    ["document", state, applyCommand(state, { type: "document", changes: { shopName: "Neu" } })],
    ["replaceDocument", state, replaceDocument(state, other)],
    ["redo", history, redo(history)],
    ["undo", applyCommand(state, { type: "move", id: 2, x: 12, y: 12 }), undo(applyCommand(state, { type: "move", id: 2, x: 12, y: 12 }))],
  ];
  for (const [name, current, next] of changes) {
    assert.notEqual(next.document, current.document, `${name} must change the document`);
    assert.equal(guardReadOnly(true, current, next), current, `${name} is dropped`);
    assert.equal(guardReadOnly(false, current, next), next, `${name} passes when not read-only`);
  }
});

test("guardReadOnly keeps the loaded document and an empty history", () => {
  let state = createEditorState(layout());
  const loaded = state.document;
  state = guardReadOnly(true, state, applyCommand(state, { type: "delete", id: 2 }));
  state = guardReadOnly(true, state, undo(state));
  assert.equal(state.document, loaded);
  assert.deepEqual(state.past, []);
  assert.deepEqual(state.future, []);
});
