import assert from "node:assert/strict";
import test from "node:test";
import { elementBounds } from "./geometry";
import { buildProposals, elementToPolygon, proposalToElement, shapeToRect, snapRectangle, snapStats, withKind, type Rectangle, type SnapStep } from "./floorplanImport";
import { compileLayerRules, DEFAULT_LAYER_RULES } from "./floorplanClassify";
import type { SvgShape } from "./floorplanSvg";

const near = (a: number, b: number, eps = 1e-6) => assert.ok(Math.abs(a - b) <= eps, `${a} != ${b}`);
const rect = (points: Array<[number, number]>): Rectangle => {
  const result = shapeToRect(points.map(([x, y]) => ({ x, y })));
  assert.equal(result.ok, true, JSON.stringify(result));
  if (!result.ok) throw new Error("not a rectangle");
  return result.rect;
};

test("axis aligned rectangle keeps position and size", () => {
  const r = rect([[2, 3], [6, 3], [6, 4], [2, 4]]);
  assert.deepEqual({ x: r.x, y: r.y, width: r.width, height: r.height, rotation: r.rotation }, { x: 2, y: 3, width: 4, height: 1, rotation: 0 });
});

test("winding order does not matter", () => {
  const r = rect([[2, 3], [2, 4], [6, 4], [6, 3]]);
  assert.deepEqual({ x: r.x, y: r.y, width: r.width, height: r.height, rotation: r.rotation }, { x: 2, y: 3, width: 4, height: 1, rotation: 0 });
});

test("a rectangle rotated by 30 degrees yields width, height and rotation 30", () => {
  const source = { x: 10, y: 5, width: 4, height: 1, rotation: 30 };
  const r = rect(elementToPolygon(source).map((p) => [p.x, p.y] as [number, number]));
  near(r.x, 10); near(r.y, 5); near(r.width, 4); near(r.height, 1); near(r.rotation, 30);
});

test("a rectangle turned by 90 degrees swaps width and height and is axis aligned", () => {
  const r = rect(elementToPolygon({ x: 10, y: 5, width: 4, height: 1, rotation: 90 }).map((p) => [p.x, p.y] as [number, number]));
  near(r.width, 1); near(r.height, 4); assert.equal(r.rotation, 0);
  // centre of the original is (12, 5.5); the swapped rectangle has the same centre
  near(r.x + r.width / 2, 12); near(r.y + r.height / 2, 5.5);
});

test("rotation round trip is consistent with elementBounds and the sign convention (clockwise, y down)", () => {
  for (const rotation of [-44, -30, -10, 10, 30, 44, 45, 60, 135, 200, -120]) {
    const source = { x: 7, y: 9, width: 3.5, height: 0.8, rotation };
    const polygon = elementToPolygon(source);
    const bounds = elementBounds({ type: "shelf", ...source });
    near(Math.min(...polygon.map((p) => p.x)), bounds.left); near(Math.max(...polygon.map((p) => p.x)), bounds.right);
    near(Math.min(...polygon.map((p) => p.y)), bounds.top); near(Math.max(...polygon.map((p) => p.y)), bounds.bottom);
    const back = rect(polygon.map((p) => [p.x, p.y] as [number, number]));
    const again = elementBounds({ type: "shelf", ...back });
    near(again.left, bounds.left); near(again.right, bounds.right); near(again.top, bounds.top); near(again.bottom, bounds.bottom);
    assert.ok(back.rotation > -45 - 1e-9 && back.rotation <= 45 + 1e-9, `rotation ${back.rotation} in (-45, 45]`);
  }
  // a positive rotation turns the right end of the shelf downwards (clockwise on screen, y down)
  const [, right] = elementToPolygon({ x: 0, y: 0, width: 4, height: 1, rotation: 30 });
  assert.ok(right.y > 0.5, "top right corner moves down");
});

test("rotations below 0.5 degrees count as axis aligned", () => {
  const r = rect(elementToPolygon({ x: 1, y: 1, width: 4, height: 1, rotation: 0.3 }).map((p) => [p.x, p.y] as [number, number]));
  assert.equal(r.rotation, 0);
  near(r.width, 4); near(r.height, 1);
});

test("skewed shapes, triangles and pentagons are not rectangles", () => {
  assert.deepEqual(shapeToRect([{ x: 0, y: 0 }, { x: 4, y: 0 }, { x: 5, y: 1 }, { x: 1, y: 1 }]), { ok: false, reason: "NOT_RECTANGLE" });
  assert.equal(shapeToRect([{ x: 0, y: 0 }, { x: 4, y: 0 }, { x: 0, y: 1 }]).ok, false);
  assert.equal(shapeToRect([{ x: 0, y: 0 }, { x: 4, y: 0 }, { x: 4, y: 1 }, { x: 2, y: 2 }, { x: 0, y: 1 }]).ok, false);
});

test("tolerance edges: 1 degree for the angles, larger of 1 % and 0.02 m for opposite edges", () => {
  const angle = (deg: number) => {
    const t = deg * Math.PI / 180;
    // second edge leaves the first at 90 + deg degrees; fourth edge closes the parallelogram
    const dx = Math.cos(Math.PI / 2 + t); const dy = Math.sin(Math.PI / 2 + t);
    return [{ x: 0, y: 0 }, { x: 10, y: 0 }, { x: 10 + dx, y: dy }, { x: dx, y: dy }];
  };
  assert.equal(shapeToRect(angle(0.9)).ok, true);
  assert.equal(shapeToRect(angle(1.2)).ok, false);
  // opposite edges differ in length only with slightly skewed angles; the absolute 0.02 m applies to short edges
  assert.equal(shapeToRect([{ x: 0, y: 0 }, { x: 10, y: 0 }, { x: 10, y: 1 }, { x: 0, y: 1.015 }]).ok, true, "0.015 m difference is within tolerance");
  assert.equal(shapeToRect([{ x: 0, y: 0 }, { x: 10, y: 0 }, { x: 10, y: 1 }, { x: 0, y: 1.03 }]).ok, false, "0.03 m difference is outside");
  // long edges: 1 % of 200 m is 2 m
  assert.equal(shapeToRect([{ x: 0, y: 0 }, { x: 200, y: 0 }, { x: 200, y: 5 }, { x: 0, y: 5 }]).ok, true);
});

test("degenerate rectangles are rejected", () => {
  assert.equal(shapeToRect([{ x: 0, y: 0 }, { x: 0, y: 0 }, { x: 0, y: 0 }, { x: 0, y: 0 }]).ok, false);
});

const R = (x: number, y: number, width: number, height: number, rotation = 0): Rectangle => ({ x, y, width, height, rotation });

test("snapping rounds every edge half up to the step", () => {
  const out = snapRectangle(R(1.4, 2.5, 3.2, 0.4), 1);
  assert.deepEqual(out.rect, R(1, 3, 4, 1));
  assert.equal(snapRectangle(R(0.5, 0.5, 2, 2), 1).rect.x, 1, "0.5 rounds up");
  assert.deepEqual(snapRectangle(R(1.3, 1.1, 2.2, 1.9), 0.5).rect, R(1.5, 1, 2, 2));
  assert.deepEqual(snapRectangle(R(1.13, 1.37, 2.2, 1.4), 0.25).rect, R(1.25, 1.25, 2, 1.5));
});

test("a shelf of 0.6 m depth gets 1 m at step 1 and is flagged when moved by more than half a step", () => {
  const out = snapRectangle(R(2, 3.1, 4, 0.6), 1);
  assert.equal(out.rect.height, 1);
  near(out.displacement, 0.3);
});

test("a side below one step becomes one step and is flagged", () => {
  const out = snapRectangle(R(1.6, 1.6, 0.1, 3), 1);
  assert.equal(out.rect.width, 1);
  assert.equal(out.rect.x, 2);
  const set = buildProposals([{ tag: "rect", layer: "Regale", points: [{ x: 1.6, y: 1.6 }, { x: 1.7, y: 1.6 }, { x: 1.7, y: 4.6 }, { x: 1.6, y: 4.6 }] }, { tag: "rect", layer: "Regale", points: [{ x: 10, y: 1.6 }, { x: 14, y: 1.6 }, { x: 14, y: 2.6 }, { x: 10, y: 2.6 }] }], settings(1));
  assert.ok(set.proposals.some((p) => p.flags.includes("SNAP_LARGE")));
});

test("snapping off leaves the scaled coordinates untouched", () => {
  const out = snapRectangle(R(1.37, 2.61, 3.333, 0.6), 0);
  assert.deepEqual(out.rect, R(1.37, 2.61, 3.333, 0.6));
  assert.equal(out.displacement, 0);
});

test("rotated shapes keep exact size and rotation; the centre snaps only on request", () => {
  const rotated = R(1.37, 2.11, 4, 1, 30);
  assert.deepEqual(snapRectangle(rotated, 1).rect, rotated);
  const centre = snapRectangle(rotated, 1, true);
  near(centre.rect.x + 2, Math.round(1.37 + 2)); near(centre.rect.y + 0.5, Math.round(2.11 + 0.5));
  assert.equal(centre.rect.width, 4); assert.equal(centre.rect.rotation, 30);
  assert.deepEqual(snapRectangle(rotated, 0.25, true).rect, rotated, "centre snapping needs a step of at least 0.5");
});

test("rotations within 2 degrees of a multiple of 90 are normalised", () => {
  assert.equal(snapRectangle(R(0, 0, 4, 1, 1.5), 1).rect.rotation, 0);
  assert.equal(snapRectangle(R(0, 0, 4, 1, -2), 1).rect.rotation, 0);
  assert.equal(snapRectangle(R(0, 0, 4, 1, 2.5), 1).rect.rotation, 2.5);
  assert.equal(snapRectangle(R(0.3, 0.3, 4, 1, 1.5), 0).rect.rotation, 0);
});

const rules = compileLayerRules(DEFAULT_LAYER_RULES).rules;
const settings = (step: SnapStep) => ({ metersPerUnit: 1, step, rules });
const box = (layer: string, x: number, y: number, w: number, h: number): SvgShape => ({ tag: "rect", layer, points: [{ x, y }, { x: x + w, y }, { x: x + w, y: y + h }, { x, y: y + h }] });

test("proposals: origin at the minimum of the non-ignored shapes, outline ignored, statistics", () => {
  const set = buildProposals([box("", 100, 200, 32, 25), box("Regale", 105, 203.2, 4, 1), box("Regale", 110, 210.4, 4, 0.6), box("Wand", 100, 200, 32, 0.3)], settings(1));
  assert.equal(set.proposals.length, 4);
  const outline = set.proposals.find((p) => p.layer === "" )!;
  assert.equal(outline.kind, "ignore");
  assert.equal(outline.reason, "SIZE_OUT_OF_RANGE");
  assert.equal(outline.accepted, false);
  assert.deepEqual(set.extent, { minX: 100, minY: 200, widthM: 32, heightM: 11 });
  const shelf = set.proposals.find((p) => p.layer === "Regale" && p.raw!.width === 4 && p.raw!.height === 1)!;
  near(shelf.raw!.x, 5); near(shelf.raw!.y, 3.2);
  assert.deepEqual(shelf.rect, R(5, 3, 4, 1));
  const stats = snapStats(set.proposals);
  assert.ok(stats.max > 0 && stats.mean > 0 && stats.mean <= stats.max);
  assert.equal(set.gridSize!.width, 32);
});

test("proposals are deterministic and sorted by position regardless of input order", () => {
  const shapes = [box("Regale", 5, 9, 4, 1), box("Regale", 1, 2, 4, 1), box("Regale", 9, 2, 4, 1), box("Kassen", 1, 20, 3, 2)];
  const forward = buildProposals(shapes, settings(1));
  const backward = buildProposals([...shapes].reverse(), settings(1));
  const view = (set: typeof forward) => set.proposals.map((p) => `${p.kind}@${p.rect!.x},${p.rect!.y}`);
  assert.deepEqual(view(backward), view(forward));
  assert.deepEqual(view(forward), ["shelf@0,0", "shelf@8,0", "shelf@4,7", "checkout@0,18"]);
});

test("non-rectangles are proposals of kind ignore with reason NOT_RECTANGLE and can be forced by the operator", () => {
  const triangle: SvgShape = { tag: "polygon", layer: "Regale", points: [{ x: 0, y: 0 }, { x: 4, y: 0 }, { x: 0, y: 1 }] };
  const set = buildProposals([box("Regale", 10, 10, 4, 1), triangle], settings(1));
  const bad = set.proposals.find((p) => p.reason === "NOT_RECTANGLE")!;
  assert.equal(bad.kind, "ignore");
  assert.equal(bad.rect, null);
  assert.equal(bad.accepted, false);
  const forced = withKind(bad, "shelf", { step: 1 });
  assert.equal(forced.kind, "shelf"); assert.equal(forced.rule, "manual"); assert.equal(forced.accepted, true);
  assert.ok(forced.rect && forced.rect.width >= 4);
});

test("an empty plan has no extent", () => {
  const set = buildProposals([box("", 0, 0, 32, 25)], settings(1));
  assert.equal(set.extent, null);
  assert.equal(set.extentStatus, "empty");
  assert.equal(set.gridSize, null);
});

test("proposalToElement keeps category, meter and label unset and uses the editor defaults", () => {
  const set = buildProposals([box("Regale", 0, 0, 4, 1), box("Regale", 10, 10, 4, 1)], settings(1));
  const element = proposalToElement(set.proposals[0], 42);
  assert.deepEqual(element, { id: 42, type: "shelf", x: 0, y: 0, width: 4, height: 1, accessAngle: 90 });
  const rotated = buildProposals([{ tag: "rect", layer: "Regale", points: elementToPolygon({ x: 3, y: 3, width: 4, height: 1, rotation: 30 }) }, box("Regale", 20, 20, 4, 1)], settings(1));
  assert.ok(Math.abs((proposalToElement(rotated.proposals.find((p) => p.raw!.rotation !== 0)!, 1).rotation ?? 0) - 30) < 1e-6);
  assert.throws(() => proposalToElement({ ...set.proposals[0], kind: "ignore" }, 1));
});
