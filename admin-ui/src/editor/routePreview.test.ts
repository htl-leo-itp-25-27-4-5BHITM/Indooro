import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import type { LayoutDocument, LayoutElement } from "./model";
import { ROUTE_TURN_PENALTY_M, clearMissingEndpoints, computeRoutePreview, findRoute, gridFromDocument, resolveEndpoint, unreachableTargets, type RouteCell } from "./routePreview";

interface Vector {
  id: string;
  description: string;
  layout: Pick<LayoutDocument, "gridSize" | "elements">;
  start: RouteCell;
  end: RouteCell;
  expected: { status: string; lengthM?: number; turns?: number; cost?: number; path?: RouteCell[] };
}
const vectors = JSON.parse(readFileSync(new URL("./fixtures/route-preview-vectors.json", import.meta.url), "utf8")) as { schema: string; turnPenaltyM: number; cases: Vector[] };
const doc = (width: number, height: number, elements: LayoutElement[]): LayoutDocument => ({ shopName: "t", gridSize: { width, height }, elements });
const wall = (id: number, x: number, y: number, width = 1, height = 1): LayoutElement => ({ id, type: "wall", x, y, width, height });

test("fixture has the schema, the penalty and at least eight hand-derived cases with a description", () => {
  assert.equal(vectors.schema, "indooro-route-preview-vectors/1");
  assert.equal(vectors.turnPenaltyM, ROUTE_TURN_PENALTY_M);
  assert.equal(ROUTE_TURN_PENALTY_M, 1.5);
  assert.ok(vectors.cases.length >= 8);
  for (const c of vectors.cases) assert.ok(c.description.length > 20, c.id);
});

test("every fixture case gives the expected status, length, turns, cost and (when unique) path", () => {
  for (const c of vectors.cases) {
    const grid = gridFromDocument(c.layout);
    assert.ok(grid, `${c.id}: grid`);
    const result = findRoute(grid, c.start, c.end);
    assert.equal(result.status, c.expected.status, `${c.id}: status`);
    if (result.status !== "route") continue;
    assert.equal(result.lengthM, c.expected.lengthM, `${c.id}: length`);
    assert.equal(result.turns, c.expected.turns, `${c.id}: turns`);
    assert.equal(result.cost, c.expected.cost, `${c.id}: cost`);
    assert.equal(result.cells.length, result.lengthM + 1, `${c.id}: cells`);
    if (c.expected.path) assert.deepEqual(result.cells, c.expected.path, `${c.id}: path`);
  }
});

test("the same route comes out with the elements in reverse order, also on a tie", () => {
  for (const c of vectors.cases) {
    const a = findRoute(gridFromDocument(c.layout)!, c.start, c.end);
    const b = findRoute(gridFromDocument({ ...c.layout, elements: [...c.layout.elements].reverse() })!, c.start, c.end);
    assert.deepEqual(a, b, c.id);
  }
});

test("a route never crosses a blocked cell and never leaves the grid", () => {
  const layout = doc(9, 7, [wall(1, 3, 0, 1, 5), wall(2, 6, 2, 1, 5)]);
  const grid = gridFromDocument(layout)!;
  const result = findRoute(grid, [0, 0], [8, 6]);
  assert.equal(result.status, "route");
  if (result.status !== "route") return;
  for (const [x, y] of result.cells) assert.ok(grid.walkable(x, y) && x >= 0 && y >= 0 && x < 9 && y < 7);
  for (let i = 1; i < result.cells.length; i++) assert.equal(Math.abs(result.cells[i][0] - result.cells[i - 1][0]) + Math.abs(result.cells[i][1] - result.cells[i - 1][1]), 1);
});

test("cells outside the grid give no route", () => {
  const grid = gridFromDocument(doc(3, 3, []))!;
  assert.equal(findRoute(grid, [0, 0], [3, 0]).status, "no-route");
  assert.equal(findRoute(grid, [-1, 0], [1, 0]).status, "no-route");
});

const shop = (extra: LayoutElement[] = []): LayoutDocument => doc(12, 6, [
  { id: 1, type: "entrance", x: 0, y: 2, width: 1, height: 1 },
  { id: 2, type: "shelf", category: "110/1", layoutCode: "110/1/1/1", label: "Regal A", x: 4, y: 1, width: 3, height: 1 },
  { id: 3, type: "shelf", category: "120/1", layoutCode: "120/1/1/1", label: "Regal B", x: 4, y: 4, width: 3, height: 1 },
  ...extra,
]);

test("grid lists entrances and targets with element ids, labels and codes", () => {
  const grid = gridFromDocument(shop())!;
  assert.deepEqual(grid.entranceCells.map((e) => [e.elementId, e.cell]), [[1, [0, 2]]]);
  assert.deepEqual(grid.targets.map((t) => [t.elementId, t.label, t.layoutCode]), [[2, "Regal A", "110/1/1/1"], [3, "Regal B", "120/1/1/1"]]);
  assert.ok(grid.targets.every((t) => t.accessCell !== null && grid.walkable(t.accessCell[0], t.accessCell[1])));
});

test("grids above the cell limit or without size are not built", () => {
  assert.equal(gridFromDocument(doc(1001, 1000, [])), null);
  assert.equal(gridFromDocument(doc(0, 5, [])), null);
});

test("entrance and target endpoints resolve to their cells; a missing element and a missing cell say why", () => {
  const grid = gridFromDocument(shop([{ id: 9, type: "shelf", category: "130/1", x: 9, y: 0, width: 1, height: 1 }, wall(10, 8, 0), wall(11, 10, 0), wall(12, 9, 1)]))!;
  assert.deepEqual(resolveEndpoint(grid, { kind: "entrance", elementId: 1 }), { ok: true, cell: [0, 2] });
  const shelf = resolveEndpoint(grid, { kind: "target", elementId: 2 });
  assert.equal(shelf.ok, true);
  assert.deepEqual(resolveEndpoint(grid, { kind: "target", elementId: 9 }), { ok: false, reason: "no-access" });
  assert.deepEqual(resolveEndpoint(grid, { kind: "target", elementId: 777 }), { ok: false, reason: "missing" });
  assert.deepEqual(resolveEndpoint(grid, { kind: "entrance", elementId: 2 }), { ok: false, reason: "missing" });
});

test("an entrance more than 2.0 m from walkable ground has no cell", () => {
  const blocked = [wall(1, 0, 0, 6, 6)];
  const grid = gridFromDocument(doc(12, 6, [...blocked, { id: 5, type: "entrance", x: 1, y: 2, width: 1, height: 1 }]))!;
  assert.deepEqual(resolveEndpoint(grid, { kind: "entrance", elementId: 5 }), { ok: false, reason: "entrance-off-grid" });
});

test("a picked point snaps to the nearest cell centre within 2.0 m and not beyond", () => {
  const grid = gridFromDocument(doc(10, 4, [wall(1, 0, 0, 6, 4)]))!;
  assert.deepEqual(resolveEndpoint(grid, { kind: "point", x: 6.2, y: 1.1 }), { ok: true, cell: [6, 1] });
  // wall block occupies x 0..6; point at x=3 is 3.5 m from cell centre (6.5, ...) -> too far
  assert.deepEqual(resolveEndpoint(grid, { kind: "point", x: 3, y: 2 }), { ok: false, reason: "no-walkable-near" });
  // inside the wall but within 2.0 m of the first free centre (6.5, 2.5): distance from (5.0, 2.5) is 1.5
  assert.deepEqual(resolveEndpoint(grid, { kind: "point", x: 5, y: 2.5 }), { ok: true, cell: [6, 2] });
  assert.deepEqual(resolveEndpoint(grid, { kind: "point", x: Number.NaN, y: 1 }), { ok: false, reason: "no-walkable-near" });
});

test("a picked point halfway between two cell centres goes to the smaller node id", () => {
  const grid = gridFromDocument(doc(4, 4, []))!;
  // exactly on the corner of four cells: nodes 0 (0,0), 1 (1,0), 4 (0,1), 5 (1,1)
  assert.deepEqual(resolveEndpoint(grid, { kind: "point", x: 1, y: 1 }), { ok: true, cell: [0, 0] });
  assert.deepEqual(resolveEndpoint(grid, { kind: "point", x: 2, y: 1 }), { ok: true, cell: [1, 0] });
});

test("unreachable targets: cut-off shelf and shelf without access are listed, reachable ones not", () => {
  const layout = shop([wall(20, 8, 0, 1, 6), { id: 4, type: "shelf", category: "140/1", label: "Regal C", layoutCode: "140/1/1/1", x: 10, y: 2, width: 1, height: 1 },
    { id: 5, type: "shelf", category: "150/1", label: "Eingemauert", x: 1, y: 0, width: 1, height: 1 }, wall(21, 0, 0), wall(22, 2, 0), wall(23, 1, 1)]);
  const grid = gridFromDocument(layout)!;
  const entrance = resolveEndpoint(grid, { kind: "entrance", elementId: 1 });
  assert.ok(entrance.ok);
  const list = unreachableTargets(grid, (entrance as { cell: RouteCell }).cell);
  assert.deepEqual(list.map((t) => t.elementId), [4, 5]);
  assert.deepEqual(list.map((t) => t.label), ["Regal C", "Eingemauert"]);
  assert.ok(list.every((t) => t.bounds.maxX > t.bounds.minX));
});

test("everything reachable gives an empty list", () => {
  const grid = gridFromDocument(shop())!;
  assert.deepEqual(unreachableTargets(grid, [0, 2]), []);
});

test("computeRoutePreview: single entrance is the default start, route to a shelf has length and turns", () => {
  const result = computeRoutePreview(shop(), { start: null, end: { kind: "target", elementId: 2 } });
  assert.equal(result.computed, true);
  assert.equal(result.startIsDefault, true);
  assert.equal(result.route?.status, "route");
  if (result.route?.status !== "route") return;
  assert.ok(result.route.lengthM >= 4);
  assert.equal(result.route.cost, result.route.lengthM + ROUTE_TURN_PENALTY_M * result.route.turns);
  assert.deepEqual(result.unreachable, []);
  assert.equal(result.options.entrances.length, 1);
  assert.equal(result.options.targets.length, 2);
});

test("computeRoutePreview: several entrances need a choice, none gives no default", () => {
  const two = shop([{ id: 30, type: "entrance", x: 11, y: 2, width: 1, height: 1 }]);
  const r = computeRoutePreview(two, { start: null, end: { kind: "target", elementId: 2 } });
  assert.equal(r.startIsDefault, false);
  assert.equal(r.start, null);
  assert.equal(r.route, null);
  const none = computeRoutePreview(doc(5, 5, []), { start: null, end: null });
  assert.equal(none.start, null);
});

test("computeRoutePreview: closing the aisle changes the result to no route for the new geometry", () => {
  const open = computeRoutePreview(shop(), { start: null, end: { kind: "target", elementId: 2 } });
  assert.equal(open.route?.status, "route");
  const closed = computeRoutePreview(shop([wall(40, 2, 0, 1, 6)]), { start: null, end: { kind: "target", elementId: 2 } });
  assert.equal(closed.route?.status, "no-route");
  assert.equal(closed.unreachable.length, 2);
});

test("computeRoutePreview: same cell and unresolved endpoints", () => {
  const same = computeRoutePreview(shop(), { start: { kind: "point", x: 3.5, y: 3.5 }, end: { kind: "point", x: 3.4, y: 3.6 } });
  assert.equal(same.route?.status, "same-cell");
  const lost = computeRoutePreview(shop(), { start: null, end: { kind: "target", elementId: 999 } });
  assert.deepEqual(lost.end, { ok: false, reason: "missing" });
  assert.equal(lost.route, null);
});

test("computeRoutePreview: a grid above the limit is not computed (never no-route)", () => {
  const result = computeRoutePreview(doc(1001, 1000, [{ id: 1, type: "entrance", x: 0, y: 0 }]), { start: null, end: null });
  assert.equal(result.computed, false);
  assert.equal(result.route, null);
});

test("computeRoutePreview does not mutate its input", () => {
  const input = shop();
  const before = JSON.stringify(input);
  computeRoutePreview(input, { start: null, end: { kind: "target", elementId: 3 } });
  assert.equal(JSON.stringify(input), before);
});

test("clearMissingEndpoints drops endpoints whose element is gone and names them; points stay", () => {
  const elements = shop().elements;
  const kept = clearMissingEndpoints({ start: { kind: "entrance", elementId: 1 }, end: { kind: "target", elementId: 2 } }, elements);
  assert.deepEqual(kept.cleared, []);
  const gone = clearMissingEndpoints({ start: { kind: "entrance", elementId: 1 }, end: { kind: "target", elementId: 2 } }, elements.filter((e) => e.id !== 2));
  assert.deepEqual(gone.cleared, ["end"]);
  assert.equal(gone.endpoints.end, null);
  assert.deepEqual(gone.endpoints.start, { kind: "entrance", elementId: 1 });
  const point = clearMissingEndpoints({ start: { kind: "point", x: 1, y: 1 }, end: null }, []);
  assert.deepEqual(point.cleared, []);
});

test("a changed turn penalty makes fixture cases fail by id (the fixture pins the rule)", () => {
  const failing = vectors.cases.filter((c) => {
    const r = findRoute(gridFromDocument(c.layout)!, c.start, c.end, 0.5);
    return r.status === "route" && r.cost !== c.expected.cost;
  });
  assert.ok(failing.length >= 3, failing.map((c) => c.id).join(","));
});
