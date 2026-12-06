import assert from "node:assert/strict";
import test from "node:test";
import { compileLayerRules, DEFAULT_LAYER_RULES } from "./floorplanClassify";
import { buildProposals, elementToPolygon } from "./floorplanImport";
import { prepareApply, MAX_DOCUMENT_BYTES } from "./floorplanApply";
import { applyCommand, createEditorState, redo, undo, type LayoutDocument, type LayoutElement } from "./model";
import type { SvgShape } from "./floorplanSvg";
import { validateLayout } from "./validation";

const rules = compileLayerRules(DEFAULT_LAYER_RULES).rules;
const box = (layer: string, x: number, y: number, w: number, h: number): SvgShape => ({ tag: "rect", layer, points: [{ x, y }, { x: x + w, y }, { x: x + w, y: y + h }, { x, y: y + h }] });
const accepted = (shapes: SvgShape[]) => buildProposals(shapes, { metersPerUnit: 1, step: 1, rules }).proposals.filter((p) => p.accepted);
const doc = (elements: LayoutElement[] = [], width = 40, height = 60): LayoutDocument => ({ shopName: "Test", gridSize: { width, height }, elements });
const shelf = (id: number, x = 1, y = 1): LayoutElement => ({ id, type: "shelf", x, y, width: 2, height: 1 });

test("apply adds the accepted proposals with fresh ids and leaves existing elements untouched", () => {
  const existing = doc([shelf(1), { id: 2, type: "entrance", x: 5, y: 5, width: 3, height: 1 }]);
  const result = prepareApply(existing, accepted([box("Regale", 10, 10, 4, 1), box("Regale", 10, 20, 4, 1)]));
  assert.equal(result.ok, true);
  if (!result.ok) return;
  assert.equal(result.elements.length, 2);
  const ids = new Set([1, 2, ...result.elements.map((e) => e.id)]);
  assert.equal(ids.size, 4, "ids are fresh and unique");
  for (const element of result.elements) assert.ok(Number.isSafeInteger(element.id) && (element.id as number) > 0);
  assert.equal(result.gridSize, null, "grid does not grow");
  assert.deepEqual(result.elements.map((e) => e.type), ["shelf", "shelf"]);
});

test("a grid that must grow is reported with the new size", () => {
  const result = prepareApply(doc([], 10, 10), accepted([box("Regale", 0, 0, 4, 1), box("Regale", 30, 40.2, 4, 1)]));
  assert.equal(result.ok, true);
  if (result.ok) assert.deepEqual(result.gridSize, { width: 34, height: 41 });
});

test("the element limit is named and nothing is applied", () => {
  const many = Array.from({ length: 4900 }, (_, i) => shelf(i + 1, (i % 30) + 1, Math.floor(i / 30) % 50 + 1));
  const result = prepareApply(doc(many, 100, 100), accepted(Array.from({ length: 200 }, (_, i) => box("Regale", 0.0, i * 2, 4, 1))));
  assert.equal(result.ok, false);
  if (!result.ok) assert.match(result.reasons.join(" "), /5000/);
});

test("the estimated document size limit is enforced", () => {
  const bulky = doc([{ ...shelf(1), note: "x".repeat(MAX_DOCUMENT_BYTES) }]);
  const result = prepareApply(bulky, accepted([box("Regale", 10, 10, 4, 1), box("Regale", 10, 20, 4, 1)]));
  assert.equal(result.ok, false);
  if (!result.ok) assert.match(result.reasons.join(" "), /Größe|KB/);
});

test("rotated proposals whose unrotated rectangle leaves the grid are shifted inside and reported", () => {
  const rotated: SvgShape = { tag: "rect", layer: "Regale", points: elementToPolygon({ x: 0, y: 0, width: 8, height: 1, rotation: 40 }) };
  const result = prepareApply(doc([], 40, 40), accepted([rotated, box("Regale", 20, 20, 4, 1)]));
  assert.equal(result.ok, true);
  if (!result.ok) return;
  for (const element of result.elements) {
    assert.ok(element.x >= 0 && element.y >= 0 && element.x + (element.width ?? 0) <= (result.gridSize?.width ?? 40) + 1e-9);
  }
  const merged = { ...doc([], result.gridSize?.width ?? 40, result.gridSize?.height ?? 40), elements: result.elements };
  assert.equal(validateLayout(merged).filter((i) => i.code === "bounds").length, 0);
});

test("nothing accepted is refused", () => {
  const result = prepareApply(doc(), []);
  assert.equal(result.ok, false);
});

test("importElements is one undoable step that also restores the grid", () => {
  const base = doc([shelf(1)], 10, 10);
  let state = createEditorState(base);
  const elements: LayoutElement[] = [{ id: 11, type: "shelf", x: 20, y: 20, width: 4, height: 1, rotation: 30 }, { id: 12, type: "wall", x: 30, y: 2, width: 9, height: 0.5 }];
  state = applyCommand(state, { type: "importElements", elements, gridSize: { width: 40, height: 40 } });
  assert.equal(state.document.elements.length, 3);
  assert.deepEqual(state.document.gridSize, { width: 40, height: 40 });
  assert.deepEqual(state.document.elements[1], elements[0], "coordinates and rotation stay exact (no clamping, no snapping)");
  assert.equal(state.past.length, 1);
  state = undo(state);
  assert.deepEqual(state.document, base);
  state = redo(state);
  assert.equal(state.document.elements.length, 3);
});

test("importElements rejects the whole batch on a repeated id or the 5000 limit", () => {
  const state = createEditorState(doc([shelf(1)]));
  assert.equal(applyCommand(state, { type: "importElements", elements: [{ id: 1, type: "shelf", x: 2, y: 2, width: 1, height: 1 }] }), state);
  assert.equal(applyCommand(state, { type: "importElements", elements: [{ id: 5, type: "shelf", x: 2, y: 2, width: 1, height: 1 }, { id: 5, type: "shelf", x: 3, y: 3, width: 1, height: 1 }] }), state);
  assert.equal(applyCommand(state, { type: "importElements", elements: [] }), state);
  const big = Array.from({ length: 5000 }, (_, i) => ({ id: i + 100, type: "shelf", x: 1, y: 1, width: 1, height: 1 }));
  assert.equal(applyCommand(state, { type: "importElements", elements: big }), state);
});

test("only svg files are accepted; other formats name SVG as the supported one", async () => {
  const { checkPlanFile, UNSUPPORTED_FORMAT_MESSAGE, sha256Hex, importSourceFor } = await import("./floorplanApply");
  assert.equal(checkPlanFile("plan.svg", "image/svg+xml"), null);
  assert.equal(checkPlanFile("PLAN.SVG", ""), null);
  for (const name of ["plan.dxf", "plan.dwg", "plan.pdf", "plan.png", "plan.jpg", "plan.svgz", "plan"]) {
    assert.equal(checkPlanFile(name, ""), UNSUPPORTED_FORMAT_MESSAGE, name);
  }
  assert.match(UNSUPPORTED_FORMAT_MESSAGE, /SVG/);
  assert.equal(await sha256Hex(new TextEncoder().encode("abc")), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad");
  assert.match((await sha256Hex(new Uint8Array(0))), /^[0-9a-f]{64}$/);
  assert.equal(importSourceFor("SVG", "x".repeat(300), "a".repeat(64), 5, 3).fileName.length, 150);
});
