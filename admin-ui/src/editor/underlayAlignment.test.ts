import assert from "node:assert/strict";
import { describe, it } from "node:test";
import { alignFromReferences, gridOfPixel, pixelOfGrid, RESIDUAL_WARN_M, type AlignmentParams } from "./underlayAlignment";

const size = { widthPx: 1000, heightPx: 600 };
const near = (a: { x: number; y: number }, b: { x: number; y: number }, eps = 1e-4) => {
  assert.ok(Math.abs(a.x - b.x) < eps, `x ${a.x} vs ${b.x}`);
  assert.ok(Math.abs(a.y - b.y) < eps, `y ${a.y} vs ${b.y}`);
};

describe("alignFromReferences", () => {
  it("places an unrotated plan (0 degree scenario)", () => {
    const r = alignFromReferences([
      { pixel: { x: 100, y: 100 }, grid: { x: 10, y: 20 } },
      { pixel: { x: 900, y: 100 }, grid: { x: 50, y: 20 } },
    ], size);
    assert.equal(r.scaleMPerPx, 0.05);
    assert.equal(r.rotationDeg, 0);
    assert.equal(r.residualM, null);
    near(gridOfPixel(r, size, { x: 100, y: 100 }), { x: 10, y: 20 });
    near(gridOfPixel(r, size, { x: 900, y: 100 }), { x: 50, y: 20 });
  });

  it("computes a 90 degree clockwise rotation", () => {
    const r = alignFromReferences([
      { pixel: { x: 0, y: 0 }, grid: { x: 0, y: 0 } },
      { pixel: { x: 100, y: 0 }, grid: { x: 0, y: 10 } },
    ], size);
    assert.equal(r.scaleMPerPx, 0.1);
    assert.equal(r.rotationDeg, 90);
    near(gridOfPixel(r, size, { x: 100, y: 0 }), { x: 0, y: 10 });
    near(gridOfPixel(r, size, { x: 0, y: 0 }), { x: 0, y: 0 });
  });

  it("round-trips 200 seeded random transforms", () => {
    let seed = 12345;
    const rnd = () => { seed = (seed * 1664525 + 1013904223) % 4294967296; return seed / 4294967296; };
    for (let i = 0; i < 200; i++) {
      const s = 0.01 + rnd() * 0.2;
      const truth: AlignmentParams = { scaleMPerPx: s, rotationDeg: -179 + rnd() * 358, offsetXM: rnd() * 100, offsetYM: rnd() * 100 };
      const sz = { widthPx: 200 + Math.floor(rnd() * 2000), heightPx: 200 + Math.floor(rnd() * 2000) };
      const p1 = { x: rnd() * sz.widthPx, y: rnd() * sz.heightPx };
      let p2 = { x: rnd() * sz.widthPx, y: rnd() * sz.heightPx };
      if (Math.hypot(p2.x - p1.x, p2.y - p1.y) < 150) p2 = { x: (p1.x + 400) % sz.widthPx, y: (p1.y + 300) % sz.heightPx };
      const g1 = gridOfPixel(truth, sz, p1);
      const g2 = gridOfPixel(truth, sz, p2);
      const mid = { x: (gridOfPixel(truth, sz, p1).x + gridOfPixel(truth, sz, p2).x) / 2, y: (gridOfPixel(truth, sz, p1).y + gridOfPixel(truth, sz, p2).y) / 2 };
      truth.offsetXM += 500 - mid.x; truth.offsetYM += 500 - mid.y;
      const pairs = [p1, p2].map((pixel) => ({ pixel, grid: gridOfPixel(truth, sz, pixel) }));
      const r = alignFromReferences(pairs, sz);
      assert.ok(Math.abs(r.scaleMPerPx - truth.scaleMPerPx) < 1e-9);
      let dTheta = Math.abs(r.rotationDeg - truth.rotationDeg);
      dTheta = Math.min(dTheta, 360 - dTheta);
      assert.ok(dTheta < 1e-3);
      for (const pair of pairs) near(gridOfPixel(r, sz, pair.pixel), pair.grid, 1e-3);
    }
  });

  it("recovers parameters within 1e-6 before rounding effects (exact unit case)", () => {
    const truth: AlignmentParams = { scaleMPerPx: 0.0625, rotationDeg: 30, offsetXM: 112.5, offsetYM: 77.25 };
    const pairs = [{ x: 50, y: 40 }, { x: 800, y: 500 }].map((pixel) => ({ pixel, grid: gridOfPixel(truth, size, pixel) }));
    const r = alignFromReferences(pairs, size);
    assert.ok(Math.abs(r.scaleMPerPx - truth.scaleMPerPx) < 1e-6);
    assert.ok(Math.abs(r.rotationDeg - truth.rotationDeg) < 1e-4);
    assert.ok(Math.abs(r.offsetXM - truth.offsetXM) < 1e-4);
    assert.ok(Math.abs(r.offsetYM - truth.offsetYM) < 1e-4);
  });

  it("inverse maps grid back to pixel", () => {
    const params: AlignmentParams = { scaleMPerPx: 0.07, rotationDeg: -40, offsetXM: 3, offsetYM: 9 };
    const p = { x: 321, y: 123 };
    near(pixelOfGrid(params, size, gridOfPixel(params, size, p)), p, 1e-9);
  });

  const base = [
    { pixel: { x: 100, y: 100 }, grid: { x: 10, y: 20 } },
    { pixel: { x: 900, y: 100 }, grid: { x: 50, y: 20 } },
  ];

  it("reports the third point residual (0 and 1.2 m)", () => {
    const exact = alignFromReferences([...base, { pixel: { x: 500, y: 300 }, grid: { x: 30, y: 30 } }], size);
    assert.ok(exact.residualM < 0.01);
    const off = alignFromReferences([...base, { pixel: { x: 500, y: 300 }, grid: { x: 31.2, y: 30 } }], size);
    assert.ok(Math.abs(off.residualM! - 1.2) < 1e-6);
    assert.ok(off.residualM! > RESIDUAL_WARN_M);
  });

  it("rejects invalid input with German messages", () => {
    const p = (px: number, py: number, gx: number, gy: number) => ({ pixel: { x: px, y: py }, grid: { x: gx, y: gy } });
    assert.throws(() => alignFromReferences([p(10, 10, 5, 5), p(10.5, 10, 20, 5)], size), { message: new RegExp("mindestens 1 Pixel") });
    assert.throws(() => alignFromReferences([p(10, 10, 5, 5), p(200, 10, 5.4, 5)], size), { message: new RegExp("Referenzpunkte müssen mindestens 1 m auseinander liegen") });
    assert.throws(() => alignFromReferences([p(10, 10, 5, 5), p(200, 10, Number.NaN, 5)], size), { message: new RegExp("müssen Zahlen sein") });
    assert.throws(() => alignFromReferences([p(10, 10, 5, 5), p(200, 10, 1001, 5)], size), { message: new RegExp("zwischen 0 und 1000 m") });
    assert.throws(() => alignFromReferences([p(10, 10, -1, 5), p(200, 10, 20, 5)], size), { message: new RegExp("zwischen 0 und 1000 m") });
    assert.throws(() => alignFromReferences([p(10, 10, 5, 5), p(1001, 10, 20, 5)], size), { message: new RegExp("außerhalb des Bildes") });
    assert.throws(() => alignFromReferences([p(10, 10, 5, 5)], size), { message: new RegExp("Zwei Referenzpunkte") });
  });

  it("rejects a scale that rounds to zero", () => {
    assert.throws(() => alignFromReferences([
      { pixel: { x: 0, y: 0 }, grid: { x: 0, y: 0 } },
      { pixel: { x: 1e11, y: 0 }, grid: { x: 1, y: 0 } },
    ], { widthPx: 1e12, heightPx: 10 }), /zu klein/);
  });

  it("rounds to 10/6/4 decimals", () => {
    const r = alignFromReferences([
      { pixel: { x: 0, y: 0 }, grid: { x: 1.123456789, y: 2 } },
      { pixel: { x: 300, y: 0 }, grid: { x: 11.987654321, y: 5.1 } },
    ], size);
    const decimals = (v: number) => (String(v).split(".")[1] ?? "").length;
    assert.ok(decimals(r.scaleMPerPx) <= 10);
    assert.ok(decimals(r.offsetXM) <= 6);
    assert.ok(decimals(r.offsetYM) <= 6);
    assert.ok(decimals(r.rotationDeg) <= 4);
  });

  it("normalises theta at +/-180", () => {
    const flip = alignFromReferences([
      { pixel: { x: 0, y: 0 }, grid: { x: 20, y: 10 } },
      { pixel: { x: 100, y: 0 }, grid: { x: 10, y: 10 } },
    ], size);
    assert.equal(flip.rotationDeg, 180);
    const back = alignFromReferences([
      { pixel: { x: 0, y: 0 }, grid: { x: 20, y: 10 } },
      { pixel: { x: 100, y: 0 }, grid: { x: 10, y: 10 - 1e-9 } },
    ], size);
    assert.ok(back.rotationDeg > -180);
    assert.ok(back.rotationDeg <= 180);
  });
});
