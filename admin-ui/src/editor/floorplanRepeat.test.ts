import assert from "node:assert/strict";
import test from "node:test";
import { repeatAlongLine } from "./floorplanRepeat";

const near = (a: number, b: number, eps = 1e-9) => assert.ok(Math.abs(a - b) <= eps, `${a} != ${b}`);
const A = { x: 2, y: 5 };

test("12 m line with 2.4 m modules gives 5 proposals of width 2.4", () => {
  const r = repeatAlongLine(A, { x: 14, y: 5 }, { length: 2.4, depth: 1, gap: 0 });
  assert.equal(r.ok, true);
  if (!r.ok) return;
  assert.equal(r.modules.length, 5);
  for (const [i, m] of r.modules.entries()) {
    near(m.rect.width, 2.4); near(m.rect.height, 1); assert.equal(m.rect.rotation, 0);
    near(m.rect.x + m.rect.width / 2, 2 + 2.4 * i + 1.2); near(m.rect.y + m.rect.height / 2, 5);
    assert.equal(m.kind, "shelf");
  }
});

test("a gap shortens the count: floor((|AB| + g) / (L + g))", () => {
  const r = repeatAlongLine(A, { x: 14, y: 5 }, { length: 2, depth: 1, gap: 0.5 });
  assert.ok(r.ok);
  if (r.ok) {
    assert.equal(r.modules.length, Math.floor((12 + 0.5) / 2.5));
    near(r.modules[1].rect.x + 1, 2 + 2.5 + 1);
  }
});

test("a rotated line rotates the modules about their centres on the line", () => {
  const r = repeatAlongLine({ x: 0, y: 0 }, { x: 6, y: 6 }, { length: 2, depth: 1, gap: 0 });
  assert.ok(r.ok);
  if (!r.ok) return;
  const length = Math.hypot(6, 6);
  assert.equal(r.modules.length, Math.floor(length / 2));
  for (const m of r.modules) near(m.rect.rotation, 45);
  const c = r.modules[0];
  near(c.rect.x + c.rect.width / 2, Math.cos(Math.PI / 4)); near(c.rect.y + c.rect.height / 2, Math.sin(Math.PI / 4));
});

test("direction angles are normalised like decision 4: (-45, 45] with swapped sides for steep lines", () => {
  const vertical = repeatAlongLine({ x: 5, y: 0 }, { x: 5, y: 10 }, { length: 2, depth: 1, gap: 0 });
  assert.ok(vertical.ok);
  if (vertical.ok) {
    assert.equal(vertical.modules.length, 5);
    for (const m of vertical.modules) { near(m.rect.width, 1); near(m.rect.height, 2); assert.equal(m.rect.rotation, 0); }
    near(vertical.modules[0].rect.y + 1, 1); near(vertical.modules[0].rect.x + 0.5, 5);
  }
  const backwards = repeatAlongLine({ x: 14, y: 5 }, A, { length: 2.4, depth: 1, gap: 0 });
  assert.ok(backwards.ok);
  if (backwards.ok) {
    assert.equal(backwards.modules.length, 5);
    for (const m of backwards.modules) { near(m.rect.width, 2.4); assert.equal(m.rect.rotation, 0); }
    near(backwards.modules[0].rect.x + 1.2, 14 - 1.2);
  }
  const steep = repeatAlongLine({ x: 0, y: 0 }, { x: 4, y: 12 }, { length: 2, depth: 1, gap: 0 });
  assert.ok(steep.ok);
  if (steep.ok) for (const m of steep.modules) assert.ok(m.rect.rotation > -45 && m.rect.rotation <= 45);
});

test("201 modules are refused with the limit named, 200 are fine", () => {
  const tooMany = repeatAlongLine({ x: 0, y: 0 }, { x: 201 * 0.3, y: 0 }, { length: 0.3, depth: 0.3, gap: 0 });
  assert.equal(tooMany.ok, false);
  if (!tooMany.ok) assert.match(tooMany.message, /200/);
  const fine = repeatAlongLine({ x: 0, y: 0 }, { x: 200 * 0.3 + 1e-9, y: 0 }, { length: 0.3, depth: 0.3, gap: 0 });
  assert.ok(fine.ok);
  if (fine.ok) assert.equal(fine.modules.length, 200);
});

test("invalid inputs are refused with a message and create nothing", () => {
  const ok = { length: 2, depth: 1, gap: 0 };
  assert.equal(repeatAlongLine(A, A, ok).ok, false, "identical points");
  assert.equal(repeatAlongLine(A, { x: 1000, y: 5 }, { ...ok, length: 0.2 }).ok, false);
  assert.equal(repeatAlongLine(A, { x: 14, y: 5 }, { ...ok, length: 0.29 }).ok, false);
  assert.equal(repeatAlongLine(A, { x: 14, y: 5 }, { ...ok, length: 10.1 }).ok, false);
  assert.equal(repeatAlongLine(A, { x: 14, y: 5 }, { ...ok, depth: 0.29 }).ok, false);
  assert.equal(repeatAlongLine(A, { x: 14, y: 5 }, { ...ok, depth: 3.1 }).ok, false);
  assert.equal(repeatAlongLine(A, { x: 14, y: 5 }, { ...ok, gap: -0.1 }).ok, false);
  assert.equal(repeatAlongLine(A, { x: 14, y: 5 }, { ...ok, gap: 2.1 }).ok, false);
  assert.equal(repeatAlongLine(A, { x: 14, y: 5 }, { ...ok, length: NaN }).ok, false);
  const none = repeatAlongLine(A, { x: 3, y: 5 }, { length: 2, depth: 1, gap: 0 });
  assert.equal(none.ok, false, "line shorter than one module");
});

test("repeat proposals go through the same snapping and review model", async () => {
  const { repeatProposals } = await import("./floorplanRepeat");
  const r = repeatAlongLine({ x: 2.2, y: 5.1 }, { x: 14.2, y: 5.1 }, { length: 2.4, depth: 0.6, gap: 0 });
  assert.ok(r.ok);
  if (!r.ok) return;
  const snapped = repeatProposals(r.modules, 1);
  assert.equal(snapped.proposals.length, 5);
  assert.ok(snapped.proposals.every((p) => p.accepted && p.kind === "shelf" && p.rect && Number.isInteger(p.rect.x) && p.rect.height === 1));
  const exact = repeatProposals(r.modules, 0);
  assert.equal(exact.proposals[0].rect!.width, 2.4);
  assert.deepEqual(exact.proposals.map((p) => p.id).sort(), [0, 1, 2, 3, 4]);
});
