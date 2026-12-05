import assert from "node:assert/strict";
import test from "node:test";
import { elementBounds } from "./geometry";
import { elementToPolygon, shapeToRect, type Rectangle } from "./floorplanImport";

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
