import assert from "node:assert/strict";
import test from "node:test";
import { elementBounds } from "./geometry";
import { applyCommand, createEditorState, newElementIds, redo, selectAll, selectElement, selectMany, toggleSelection, undo, type EditorState, type LayoutDocument, type LayoutElement } from "./model";
import { prepareCopies } from "./selection";
import { validateLayout } from "./validation";

const doc = (elements: LayoutElement[], gridSize = { width: 40, height: 30 }): LayoutDocument => ({ shopName: "Gruppe", gridSize, elements });
const entrance = (): LayoutElement => ({ id: 1, type: "entrance", x: 0, y: 0, width: 2, height: 1 });
const shelf = (id: number, x: number, y: number, extra: Partial<LayoutElement> = {}): LayoutElement => ({ id, type: "shelf", x, y, width: 3, height: 1, ...extra });
const make = (...elements: LayoutElement[]) => createEditorState(doc([entrance(), ...elements]));
const xy = (state: EditorState, id: number) => { const e = state.document.elements.find((item) => item.id === id)!; return [e.x, e.y]; };
const issueCodes = (document: LayoutDocument) => validateLayout(document).map((issue) => issue.code);

test("selectedId follows the last of selectedIds and unknown ids are dropped", () => {
  let state = make(shelf(2, 2, 2), shelf(3, 6, 2), shelf(4, 10, 2));
  state = selectElement(state, 2);
  assert.deepEqual([state.selectedIds, state.selectedId], [[2], 2]);
  state = toggleSelection(state, 3);
  assert.deepEqual([state.selectedIds, state.selectedId], [[2, 3], 3]);
  state = toggleSelection(state, 2);
  assert.deepEqual([state.selectedIds, state.selectedId], [[3], 3]);
  state = selectMany(state, [4, 99, 2, 4]);
  assert.deepEqual([state.selectedIds, state.selectedId], [[4, 2], 2]);
  assert.equal(toggleSelection(state, 99), state);
  state = selectAll(state);
  assert.equal(state.selectedIds.length, 4);
  assert.equal(state.selectedId, 4);
  state = selectMany(state, []);
  assert.deepEqual([state.selectedIds, state.selectedId], [[], null]);
  assert.equal(state.past.length, 0, "selection is not a history step");
});

test("undo and redo keep only ids that still exist; delete removes ids from the selection", () => {
  let state = make(shelf(2, 2, 2), shelf(3, 6, 2));
  state = applyCommand(state, { type: "createMany", elements: [shelf(5, 10, 2), shelf(6, 14, 2)], select: true });
  assert.deepEqual(state.selectedIds, [5, 6]);
  state = undo(state);
  assert.deepEqual(state.selectedIds, []);
  state = redo(state);
  assert.deepEqual(state.selectedIds, []);
  state = selectMany(state, [2, 3, 5]);
  const deleted = applyCommand(state, { type: "deleteMany", ids: [2, 3] });
  assert.deepEqual(deleted.selectedIds, [5]);
  const single = applyCommand(selectMany(state, [2, 3]), { type: "delete", id: 3 });
  assert.deepEqual([single.selectedIds, single.selectedId], [[2], 2]);
});

test("createMany selects the added elements only with select: true", () => {
  const state = selectMany(make(shelf(2, 2, 2)), [2]);
  const plain = applyCommand(state, { type: "createMany", elements: [shelf(5, 10, 2)] });
  assert.deepEqual(plain.selectedIds, [2]);
  const selected = applyCommand(state, { type: "createMany", elements: [shelf(5, 10, 2), shelf(6, 14, 2)], select: true });
  assert.deepEqual(selected.selectedIds, [5, 6]);
  assert.equal(selected.past.length, 1);
});

test("moveMany keeps the shape, snaps the delta and is one history step", () => {
  const state = make(shelf(2, 2, 2), shelf(3, 6, 2));
  const moved = applyCommand(state, { type: "moveMany", ids: [2, 3], dx: 1, dy: 0 });
  assert.deepEqual([xy(moved, 2), xy(moved, 3)], [[3, 2], [7, 2]]);
  assert.equal(moved.past.length, 1);
  assert.deepEqual(undo(moved).document, state.document);
  const snapped = applyCommand(state, { type: "moveMany", ids: [2, 3], dx: 1.4, dy: 0.6 });
  assert.deepEqual([xy(snapped, 2), xy(snapped, 3)], [[3, 3], [7, 3]]);
  const free = applyCommand(state, { type: "moveMany", ids: [2, 3], dx: 1.25, dy: 0 }, 1, false);
  assert.deepEqual(xy(free, 2), [3.25, 2]);
});

test("moveMany keeps fractional coordinates of imported elements", () => {
  const state = make(shelf(2, 2.37, 2.5), shelf(3, 6.1, 2.5));
  const moved = applyCommand(state, { type: "moveMany", ids: [2, 3], dx: 2, dy: 1 });
  assert.deepEqual([xy(moved, 2), xy(moved, 3)], [[4.37, 3.5], [8.1, 3.5]]);
});

test("moveMany stops the whole group at every border", () => {
  const grid = { width: 20, height: 20 };
  const base = createEditorState(doc([{ id: 2, type: "shelf", x: 0, y: 5, width: 4, height: 1 }, { id: 3, type: "shelf", x: 16, y: 5, width: 4, height: 1 }], grid));
  const right = applyCommand(base, { type: "moveMany", ids: [2, 3], dx: 3, dy: 0 });
  assert.equal(right, base, "already at both borders: nothing changes");
  const inner = createEditorState(doc([{ id: 2, type: "shelf", x: 2, y: 5, width: 4, height: 1 }, { id: 3, type: "shelf", x: 14, y: 5, width: 4, height: 1 }], grid));
  assert.deepEqual([xy(applyCommand(inner, { type: "moveMany", ids: [2, 3], dx: 9, dy: 0 }), 2), xy(applyCommand(inner, { type: "moveMany", ids: [2, 3], dx: 9, dy: 0 }), 3)], [[4, 5], [16, 5]]);
  assert.deepEqual(xy(applyCommand(inner, { type: "moveMany", ids: [2, 3], dx: -9, dy: 0 }), 2), [0, 5]);
  assert.deepEqual(xy(applyCommand(inner, { type: "moveMany", ids: [2, 3], dx: 0, dy: -50 }), 2), [2, 0]);
  assert.deepEqual(xy(applyCommand(inner, { type: "moveMany", ids: [2, 3], dx: 0, dy: 50 }), 2), [2, 19]);
});

test("an already out-of-bounds group can still move inward", () => {
  const state = createEditorState(doc([{ id: 2, type: "shelf", x: -3, y: 5, width: 4, height: 1 }, { id: 3, type: "shelf", x: 4, y: 5, width: 4, height: 1 }], { width: 20, height: 20 }));
  assert.equal(applyCommand(state, { type: "moveMany", ids: [2, 3], dx: -2, dy: 0 }), state);
  const moved = applyCommand(state, { type: "moveMany", ids: [2, 3], dx: 5, dy: 0 });
  assert.deepEqual([xy(moved, 2), xy(moved, 3)], [[2, 5], [9, 5]]);
});

test("moveMany skips locked elements and returns the same state when nothing can move", () => {
  const state = make(shelf(2, 2, 2, { locked: true }), shelf(3, 6, 2));
  const moved = applyCommand(state, { type: "moveMany", ids: [2, 3], dx: 1, dy: 0 });
  assert.deepEqual([xy(moved, 2), xy(moved, 3)], [[2, 2], [7, 2]]);
  const locked = make(shelf(2, 2, 2, { locked: true }));
  assert.equal(applyCommand(locked, { type: "moveMany", ids: [2], dx: 1, dy: 0 }), locked);
  assert.equal(applyCommand(state, { type: "moveMany", ids: [99], dx: 1, dy: 0 }), state);
});

test("moveMany moves beacons and clamps with rotated bounds", () => {
  const state = createEditorState(doc([{ id: 2, type: "beacon", x: 39, y: 5, beaconId: "B" }, { id: 3, type: "shelf", x: 10, y: 10, width: 6, height: 2, rotation: 90 }], { width: 40, height: 30 }));
  const moved = applyCommand(state, { type: "moveMany", ids: [2, 3], dx: 5, dy: -50 });
  assert.equal(xy(moved, 2)[0], 40, "beacon stops at the right grid edge");
  const rotated = elementBounds(state.document.elements[1]);
  assert.equal(xy(moved, 2)[1], 0, "the beacon at y 5 limits the upward move to the rotated shelf top");
  assert.equal(elementBounds(moved.document.elements[1]).top, rotated.top - 5, "the shelf moved by the same clamped delta");
});

test("align covers six modes with locked elements as reference only", () => {
  const rows = [shelf(2, 2, 2), shelf(3, 5, 6, { width: 5, height: 2 }), shelf(4, 9, 12)];
  const state = make(...rows);
  const ids = [2, 3, 4];
  const run = (mode: "left" | "centerX" | "right" | "top" | "centerY" | "bottom") => applyCommand(state, { type: "align", ids, mode });
  assert.deepEqual([2, 3, 4].map((id) => xy(run("left"), id)[0]), [2, 2, 2]);
  assert.deepEqual([2, 3, 4].map((id) => xy(run("right"), id)[0]), [9, 7, 9]);
  assert.deepEqual([2, 3, 4].map((id) => xy(run("centerX"), id)[0]), [5.5, 4.5, 5.5]);
  assert.deepEqual([2, 3, 4].map((id) => xy(run("top"), id)[1]), [2, 2, 2]);
  assert.deepEqual([2, 3, 4].map((id) => xy(run("bottom"), id)[1]), [12, 11, 12]);
  assert.deepEqual([2, 3, 4].map((id) => xy(run("centerY"), id)[1]), [7, 6.5, 7]);
  const left = run("left");
  assert.equal(left.past.length, 1);
  assert.deepEqual(undo(left).document, state.document);
  assert.deepEqual([2, 3, 4].map((id) => xy(left, id)[1]), [2, 6, 12], "other axis unchanged");
});

test("align uses rotated bounds and leaves rotation untouched", () => {
  const state = make(shelf(2, 2, 2, { width: 6, height: 2, rotation: 90 }), shelf(3, 10, 4));
  const aligned = applyCommand(state, { type: "align", ids: [2, 3], mode: "left" });
  const rotated = aligned.document.elements.find((e) => e.id === 2)!;
  const other = aligned.document.elements.find((e) => e.id === 3)!;
  assert.equal(rotated.rotation, 90);
  assert.equal(elementBounds(rotated).left, elementBounds(other).left);
  assert.equal(rotated.x, 2, "reference element already leftmost");
});

test("align treats locked elements as reference and ignores no-ops and small groups", () => {
  const state = make(shelf(2, 4, 2, { locked: true }), shelf(3, 9, 5));
  const aligned = applyCommand(state, { type: "align", ids: [2, 3], mode: "left" });
  assert.deepEqual([xy(aligned, 2), xy(aligned, 3)], [[4, 2], [4, 5]]);
  assert.equal(applyCommand(state, { type: "align", ids: [3], mode: "left" }), state);
  const equal = make(shelf(2, 4, 2), shelf(3, 4, 6));
  assert.equal(applyCommand(equal, { type: "align", ids: [2, 3], mode: "left" }), equal);
  assert.equal(equal.past.length, 0);
  const bothLocked = make(shelf(2, 4, 2, { locked: true }), shelf(3, 9, 5, { locked: true }));
  assert.equal(applyCommand(bothLocked, { type: "align", ids: [2, 3], mode: "left" }), bothLocked);
});

test("deleteMany removes unlocked elements in one step and skips locked ones", () => {
  const state = make(shelf(2, 2, 2), shelf(3, 6, 2, { locked: true }), shelf(4, 10, 2));
  const selected = selectMany(state, [2, 3, 4]);
  const next = applyCommand(selected, { type: "deleteMany", ids: [2, 3, 4] });
  assert.deepEqual(next.document.elements.map((e) => e.id), [1, 3]);
  assert.deepEqual(next.selectedIds, [3]);
  assert.equal(next.past.length, 1);
  assert.equal(undo(next).document.elements.length, 4);
  const onlyLocked = make(shelf(2, 2, 2, { locked: true }));
  assert.equal(applyCommand(onlyLocked, { type: "deleteMany", ids: [2] }), onlyLocked);
});

test("newElementIds are unique positive safe integers", () => {
  const document = doc([entrance()]);
  const ids = newElementIds(document, 200);
  assert.equal(new Set(ids).size, 200);
  assert.ok(ids.every((id) => Number.isSafeInteger(id) && id > 0 && id !== 1));
});

// --- prepareCopies -------------------------------------------------------------------------------------------

test("prepareCopies gives new unique unlocked ids and shifts per paste number", () => {
  const document = doc([entrance(), shelf(2, 2, 2, { locked: true, label: "A", color: "#112233", rotation: 0 }), shelf(3, 6, 2)]);
  const sources = [document.elements[1], document.elements[2]];
  const before = structuredClone(document);
  const first = prepareCopies(document, sources, 1);
  const third = prepareCopies(document, sources, 3);
  assert.equal(first.elements.length, 2);
  assert.ok(first.elements.every((e) => Number.isSafeInteger(e.id) && (e.id as number) > 0 && !document.elements.some((o) => o.id === e.id)));
  assert.equal(new Set(first.elements.map((e) => e.id)).size, 2);
  assert.ok(first.elements.every((e) => e.locked === false));
  assert.deepEqual(first.elements.map((e) => [e.x, e.y]), [[3, 3], [7, 3]]);
  assert.deepEqual(third.elements.map((e) => [e.x, e.y]), [[5, 5], [9, 5]]);
  assert.equal(first.elements[0].label, "A");
  assert.equal(first.elements[0].color, "#112233");
  assert.deepEqual(document, before, "documents and sources are not mutated");
});

test("prepareCopies keeps a group inside the grid at the border and at a corner", () => {
  const grid = { width: 20, height: 20 };
  const border = doc([{ id: 2, type: "shelf", x: 14, y: 5, width: 3, height: 1 }, { id: 3, type: "shelf", x: 17, y: 5, width: 3, height: 1 }], grid);
  const atRight = prepareCopies(border, border.elements, 1);
  assert.deepEqual(atRight.elements.map((e) => [e.x, e.y]), [[14, 6], [17, 6]], "x shift is clamped to 0, y keeps 1");
  const corner = doc([{ id: 2, type: "shelf", x: 14, y: 19, width: 3, height: 1 }, { id: 3, type: "shelf", x: 17, y: 19, width: 3, height: 1 }], grid);
  const atCorner = prepareCopies(corner, corner.elements, 1);
  assert.deepEqual(atCorner.elements.map((e) => [e.x, e.y]), [[14, 19], [17, 19]], "no shift possible: lands on the original");
});

test("prepareCopies skips and counts beacons", () => {
  const document = doc([entrance(), shelf(2, 2, 2), { id: 3, type: "beacon", x: 5, y: 5, beaconId: "B1", identityKey: "k" }]);
  const result = prepareCopies(document, document.elements.slice(1), 1);
  assert.equal(result.elements.length, 1);
  assert.equal(result.skippedBeacons, 1);
  assert.equal(prepareCopies(document, [document.elements[2]], 1).elements.length, 0);
});

test("prepareCopies allocates unique A<n> anchors across the batch", () => {
  const document = doc([entrance(), { id: 2, type: "anchor", x: 3, y: 3, width: 1, height: 1, anchorId: "A1" }, { id: 3, type: "anchor", x: 5, y: 3, width: 1, height: 1, anchorId: "A2" }, shelf(4, 8, 8)]);
  const result = prepareCopies(document, document.elements.slice(1), 1);
  assert.deepEqual(result.elements.filter((e) => e.type === "anchor").map((e) => e.anchorId), ["A3", "A4"]);
  const next = { ...document, elements: [...document.elements, ...result.elements] };
  assert.equal(issueCodes(next).includes("anchor-duplicate"), false);
});

test("prepareCopies drops product bindings and takes the lowest unused sections per code", () => {
  const document = doc([entrance(),
    shelf(2, 2, 2, { category: "510/1", meter: 1, layoutCode: "510/1/2/1", productPositions: ["510/1/2/1"] }),
    shelf(3, 6, 2, { category: "510/2", meter: 2 }),
    shelf(4, 10, 2, { category: "510/3", meter: 3 }),
    shelf(5, 14, 2, { category: "620/1", meter: 1 }),
    shelf(6, 18, 2),
  ]);
  const result = prepareCopies(document, document.elements.slice(1), 1);
  assert.deepEqual(result.elements.map((e) => e.category ?? null), ["510/4", "510/5", "510/6", "620/2", null]);
  assert.deepEqual(result.elements.map((e) => e.meter ?? null), [4, 5, 6, 2, null]);
  assert.equal("layoutCode" in result.elements[0], false);
  assert.equal("productPositions" in result.elements[0], false);
  assert.equal(document.elements[1].layoutCode, "510/1/2/1");
  const merged = { ...document, elements: [...document.elements, ...result.elements] };
  const codes = issueCodes(merged);
  for (const code of ["shelf-address-duplicate", "anchor-duplicate", "element-duplicate"]) assert.equal(codes.includes(code), false, code);
});

test("prepareCopies fills gaps in used sections", () => {
  const document = doc([entrance(), shelf(2, 2, 2, { category: "510/2", meter: 2 }), shelf(3, 6, 2, { category: "510/3", meter: 3 })]);
  const result = prepareCopies(document, [document.elements[2]], 1);
  assert.equal(result.elements[0].category, "510/1");
});
