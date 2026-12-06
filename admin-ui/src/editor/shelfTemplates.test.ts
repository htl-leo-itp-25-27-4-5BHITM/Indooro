import assert from "node:assert/strict";
import test from "node:test";
import { buildShelfRow, SHELF_TEMPLATES, type ShelfTemplateParams } from "./shelfTemplates";
import type { LayoutDocument, LayoutElement } from "./model";
import { validateLayout } from "./validation";

const entrance = (): LayoutElement => ({ id: 1, type: "entrance", x: 0, y: 0, width: 2, height: 1 });
const doc = (elements: LayoutElement[] = [], gridSize = { width: 40, height: 60 }): LayoutDocument => ({ shopName: "Vorlage", gridSize, elements });
const params = (extra: Partial<ShelfTemplateParams> = {}): ShelfTemplateParams => ({ id: "wall", count: 4, length: 3, depth: 1, orientation: "horizontal", code: "", firstSection: null, ...extra });
const centre = { x: 20, y: 30 };
const ok = (document: LayoutDocument, p: ShelfTemplateParams, c = centre) => {
  const result = buildShelfRow(document, p, c);
  assert.equal(result.ok, true, result.ok ? "" : result.error);
  return result.ok ? result.elements : [];
};
const fail = (document: LayoutDocument, p: ShelfTemplateParams) => {
  const result = buildShelfRow(document, p, centre);
  assert.equal(result.ok, false);
  return result.ok ? "" : result.error;
};

test("wall shelf with numbering", () => {
  const elements = ok(doc(), params({ code: "510" }));
  assert.equal(elements.length, 4);
  assert.ok(elements.every((e) => e.type === "shelf" && e.width === 3 && e.height === 1 && e.rotation === 0));
  assert.deepEqual(elements.map((e) => e.x), [elements[0].x, elements[0].x + 3, elements[0].x + 6, elements[0].x + 9]);
  assert.equal(new Set(elements.map((e) => e.y)).size, 1);
  assert.deepEqual(elements.map((e) => e.category), ["510/1", "510/2", "510/3", "510/4"]);
  assert.deepEqual(elements.map((e) => e.meter), [1, 2, 3, 4]);
});

test("gondola numbering runs across both rows", () => {
  const elements = ok(doc(), params({ id: "gondola", count: 3, code: "520", firstSection: 5 }));
  assert.equal(elements.length, 6);
  assert.deepEqual(elements.map((e) => e.category), ["520/5", "520/6", "520/7", "520/8", "520/9", "520/10"]);
  const [row0, row1] = [elements.slice(0, 3), elements.slice(3)];
  assert.ok(row1.every((e, i) => e.y === row0[i].y + 1 && e.x === row0[i].x));
});

test("used sections are skipped", () => {
  const document = doc([entrance(), { id: 2, type: "shelf", x: 1, y: 5, width: 3, height: 1, category: "510/2", meter: 2 }, { id: 3, type: "shelf", x: 5, y: 5, width: 3, height: 1, category: "510/3", meter: 3 }, { id: 4, type: "shelf", x: 9, y: 5, width: 3, height: 1, category: "620/1", meter: 1 }]);
  assert.deepEqual(ok(document, params({ count: 3, code: "510" })).map((e) => e.category), ["510/1", "510/4", "510/5"]);
  assert.deepEqual(ok(document, params({ count: 2, code: "510", firstSection: 2 })).map((e) => e.category), ["510/4", "510/5"]);
});

test("vertical orientation stacks along y", () => {
  const elements = ok(doc(), params({ count: 2, orientation: "vertical" }));
  assert.ok(elements.every((e) => e.width === 1 && e.height === 3 && e.rotation === 0));
  assert.equal(elements[1].y, elements[0].y + 3);
  assert.equal(elements[1].x, elements[0].x);
  const gondola = ok(doc(), params({ id: "gondola", count: 2, orientation: "vertical" }));
  assert.equal(gondola[2]?.x, gondola[0].x + 1);
});

test("cooler has no address", () => {
  const elements = ok(doc(), params({ id: "cooler", code: "510" }));
  assert.ok(elements.every((e) => e.type === "cooler" && !("category" in e) && !("meter" in e)));
});

test("no code writes no category or meter", () => {
  const elements = ok(doc(), params());
  assert.ok(elements.every((e) => !("category" in e) && !("meter" in e)));
});

test("footprint, count and parameter bounds", () => {
  assert.match(fail(doc([], { width: 15, height: 20 }), params({ count: 8 })), /passt nicht in das Layout/);
  assert.match(fail(doc(), params({ id: "gondola", count: 31 })), /60/);
  assert.equal(ok(doc(), params({ id: "gondola", count: 30, length: 1 })).length, 60);
  assert.equal(ok(doc(), params({ count: 60, length: 0.5 })).length, 60);
  fail(doc(), params({ count: 0 }));
  fail(doc(), params({ count: 1.5 }));
  fail(doc(), params({ length: 0.4 }));
  fail(doc(), params({ length: 10.5 }));
  fail(doc(), params({ depth: 0.4 }));
  fail(doc(), params({ depth: 3.5 }));
  ok(doc(), params({ length: 0.5, depth: 0.5 }));
  ok(doc(), params({ length: 10, depth: 3 }));
});

test("category code patterns", () => {
  for (const code of ["0510", "12345", "abc", "05", "-1", "5 1"]) fail(doc(), params({ code }));
  for (const code of ["1", "9999", "510"]) ok(doc(), params({ code }));
  fail(doc(), params({ code: "0510", id: "cooler" }));
});

test("section above 999 is rejected", () => {
  assert.match(fail(doc(), params({ code: "510", firstSection: 1000 })), /999/);
  assert.match(fail(doc(), params({ code: "510", firstSection: 998, count: 3 })), /999/);
  assert.equal(ok(doc(), params({ code: "510", firstSection: 997, count: 3 })).length, 3);
  fail(doc(), params({ code: "510", firstSection: 0 }));
});

test("centre placement rounds to whole metres and shifts into the grid", () => {
  const centred = ok(doc(), params({ count: 4 }), { x: 20, y: 30 });
  assert.deepEqual([centred[0].x, centred[0].y], [14, 30]);
  const corner = ok(doc(), params({ count: 4 }), { x: 1, y: 0.2 });
  assert.deepEqual([corner[0].x, corner[0].y], [0, 0]);
  const far = ok(doc(), params({ count: 4 }), { x: 100, y: 100 });
  assert.deepEqual([far[3].x + (far[3].width ?? 0), far[3].y + (far[3].height ?? 0)], [40, 60]);
  const odd = ok(doc(), params({ count: 3 }), { x: 20.4, y: 30.6 });
  assert.ok(Number.isInteger(odd[0].x) && Number.isInteger(odd[0].y));
});

test("deterministic apart from ids, and every result validates without errors", () => {
  const document = doc([entrance()]);
  for (const template of SHELF_TEMPLATES) {
    for (const orientation of ["horizontal", "vertical"] as const) {
      const p = params({ id: template.id, orientation, code: template.type === "shelf" ? "510" : "", count: 5 });
      const first = ok(document, p);
      const second = ok(document, p);
      const strip = (items: LayoutElement[]) => items.map(({ id: _id, ...rest }) => { void _id; return rest; });
      assert.deepEqual(strip(first), strip(second));
      assert.ok(first.every((e) => Number.isSafeInteger(e.id) && (e.id as number) > 0));
      assert.equal(new Set(first.map((e) => e.id)).size, first.length);
      const issues = validateLayout({ ...document, elements: [...document.elements, ...first] }).filter((issue) => issue.severity === "error");
      assert.deepEqual(issues, []);
    }
  }
});

test("defaults are documented as editor defaults", () => {
  assert.deepEqual(SHELF_TEMPLATES.map((t) => t.label), ["Gondel (zweiseitig)", "Wandregal", "Kühlregal"]);
  assert.ok(SHELF_TEMPLATES.every((t) => t.defaults.count === 4 && t.defaults.length === 3 && t.defaults.depth === 1));
});
