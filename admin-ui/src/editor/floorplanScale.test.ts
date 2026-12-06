import assert from "node:assert/strict";
import test from "node:test";
import { alignAngle, calibrate, calibrationResidual, declaredScale, extentOf, extentStatus, gridSizeFor, scalePoints, translatePoints } from "./floorplanScale";

const near = (a: number, b: number, eps = 1e-9) => assert.ok(Math.abs(a - b) <= eps, `${a} != ${b}`);
const root = (width: string | null, height: string | null, viewBox: [number, number, number, number] | null) => ({ width, height, viewBox });

test("declared millimetres give metres per user unit", () => {
  const result = declaredScale(root("32000mm", "25000mm", [0, 0, 32000, 25000]));
  assert.equal(result.ok, true);
  if (result.ok) { near(result.metersPerUnit, 0.001); assert.equal(result.unit, "mm"); near(result.widthM, 32); near(result.heightM, 25); }
});

test("cm, m and in are trusted; viewBox may rescale", () => {
  const cm = declaredScale(root("3200cm", "2500cm", [0, 0, 640, 500]));
  assert.ok(cm.ok); if (cm.ok) near(cm.metersPerUnit, 0.05);
  const m = declaredScale(root("32m", "25 m", [0, 0, 32, 25]));
  assert.ok(m.ok); if (m.ok) near(m.metersPerUnit, 1);
  const inch = declaredScale(root("10in", "5in", [0, 0, 100, 50]));
  assert.ok(inch.ok); if (inch.ok) near(inch.metersPerUnit, 0.00254);
});

test("px, pt, pc, unitless, relative and missing values are not trusted", () => {
  for (const unit of ["px", "pt", "pc", "", "em", "%"]) {
    const result = declaredScale(root(`800${unit}`, `600${unit}`, [0, 0, 800, 600]));
    assert.equal(result.ok, false, unit);
    if (!result.ok) assert.equal(result.reason, "UNTRUSTED_UNIT");
  }
  assert.equal(declaredScale(root("800mm", "600mm", null)).ok, false);
  assert.equal(declaredScale(root(null, null, [0, 0, 1, 1])).ok, false);
  assert.equal(declaredScale(root("0mm", "600mm", [0, 0, 1, 1])).ok, false);
  assert.equal(declaredScale(root("NaNmm", "600mm", [0, 0, 1, 1])).ok, false);
});

test("a non-uniform declared size is not trusted", () => {
  const result = declaredScale(root("1000mm", "1000mm", [0, 0, 1000, 500]));
  assert.equal(result.ok, false);
  if (!result.ok) assert.equal(result.reason, "ASPECT_MISMATCH");
});

test("two-point calibration: distance divided by drawn length", () => {
  const result = calibrate({ x: 0, y: 0 }, { x: 400, y: 300 }, 20);
  assert.ok(result.ok); if (result.ok) near(result.metersPerUnit, 20 / 500);
});

test("calibration rejects identical points and distances outside 0.5 to 500 m", () => {
  const same = calibrate({ x: 5, y: 5 }, { x: 5, y: 5 }, 20);
  assert.equal(same.ok, false); if (!same.ok) assert.match(same.message, /Punkt/);
  assert.equal(calibrate({ x: 0, y: 0 }, { x: 5e-7, y: 0 }, 20).ok, false);
  assert.equal(calibrate({ x: 0, y: 0 }, { x: 10, y: 0 }, 0.49).ok, false);
  assert.equal(calibrate({ x: 0, y: 0 }, { x: 10, y: 0 }, 500.1).ok, false);
  assert.equal(calibrate({ x: 0, y: 0 }, { x: 10, y: 0 }, NaN).ok, false);
  assert.equal(calibrate({ x: 0, y: 0 }, { x: 10, y: 0 }, 0.5).ok, true);
  assert.equal(calibrate({ x: 0, y: 0 }, { x: 10, y: 0 }, 500).ok, true);
});

test("a second distance shows the residual error", () => {
  near(calibrationResidual(0.05, { x: 0, y: 0 }, { x: 100, y: 0 }, 5.25), 0.25 / 5.25);
  near(calibrationResidual(0.05, { x: 0, y: 0 }, { x: 100, y: 0 }, 5), 0);
});

test("extent, status and translation to the origin", () => {
  const points = [[{ x: 10, y: 20 }, { x: 42, y: 20 }, { x: 42, y: 45 }, { x: 10, y: 45 }]];
  const extent = extentOf(points);
  assert.deepEqual(extent, { minX: 10, minY: 20, widthM: 32, heightM: 25 });
  const moved = translatePoints(points, extent);
  assert.deepEqual(moved[0][0], { x: 0, y: 0 });
  assert.deepEqual(moved[0][2], { x: 32, y: 25 });
  assert.equal(extentOf([]), null);
});

test("extent limits: below 5 m or above 1000 m blocks, above 200 m warns", () => {
  assert.equal(extentStatus({ minX: 0, minY: 0, widthM: 32, heightM: 25 }), "ok");
  assert.equal(extentStatus({ minX: 0, minY: 0, widthM: 5, heightM: 5 }), "ok");
  assert.equal(extentStatus({ minX: 0, minY: 0, widthM: 4.9, heightM: 25 }), "block");
  assert.equal(extentStatus({ minX: 0, minY: 0, widthM: 32, heightM: 1000.5 }), "block");
  assert.equal(extentStatus({ minX: 0, minY: 0, widthM: 250, heightM: 30 }), "warn");
  assert.equal(extentStatus({ minX: 0, minY: 0, widthM: 1000, heightM: 30 }), "warn");
});

test("grid size rounds the bounding box up to whole metres", () => {
  assert.deepEqual(gridSizeFor({ minX: 0, minY: 0, widthM: 32, heightM: 25 }), { width: 32, height: 25 });
  assert.deepEqual(gridSizeFor({ minX: 0, minY: 0, widthM: 32.0000000001, heightM: 24.2 }), { width: 32, height: 25 });
  assert.deepEqual(gridSizeFor({ minX: 0, minY: 0, widthM: 32.3, heightM: 25 }), { width: 33, height: 25 });
});

test("scaling and optional alignment to a calibration segment", () => {
  const scaled = scalePoints([[{ x: 1000, y: 2000 }]], 0.001);
  assert.deepEqual(scaled[0][0], { x: 1, y: 2 });
  // a segment from (0,0) to (10,10) is turned onto the horizontal axis (clockwise on screen is positive)
  const angle = alignAngle({ x: 0, y: 0 }, { x: 10, y: 10 });
  near(angle, -45);
  const aligned = scalePoints([[{ x: 10, y: 10 }]], 1, { angleDeg: angle, pivot: { x: 0, y: 0 } });
  near(aligned[0][0].x, Math.hypot(10, 10), 1e-9); near(aligned[0][0].y, 0, 1e-9);
});
