import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { compileLayerRules, DEFAULT_LAYER_RULES } from "./floorplanClassify";
import { buildProposals, type SnapStep } from "./floorplanImport";
import { declaredScale } from "./floorplanScale";
import { readSvgPlan } from "./floorplanSvg";
import type { LayoutDocument } from "./model";

const root = new URL("../../../", import.meta.url);
const PLANS = [
  { svg: "spar-markt.svg", layout: "docs/pilot-readiness/kit/spar-markt/spar-markt-layout.json" },
  { svg: "default-layout.svg", layout: "backend/indooro_server/src/main/resources/default-layout.json" },
  { svg: "demo.svg", layout: "docs/pilot-readiness/kit/demo/demo-layout.json" },
] as const;
const PLAN_TYPES = ["shelf", "wall", "checkout", "entrance", "cooler", "freezer", "counter"];
const rules = compileLayerRules(DEFAULT_LAYER_RULES).rules;

function roundTrip(plan: (typeof PLANS)[number], step: SnapStep) {
  const result = readSvgPlan(new Uint8Array(readFileSync(new URL(`./fixtures/plans/${plan.svg}`, import.meta.url))));
  assert.equal(result.ok, true);
  if (!result.ok) throw new Error("unreadable");
  const scale = declaredScale(result.plan.root);
  assert.equal(scale.ok, true);
  if (!scale.ok) throw new Error("no scale");
  const set = buildProposals(result.plan.shapes, { metersPerUnit: scale.metersPerUnit, step, rules });
  const layout = JSON.parse(readFileSync(new URL(plan.layout, root), "utf8")) as LayoutDocument;
  const original = layout.elements.filter((element) => PLAN_TYPES.includes(element.type) && Number(element.width) > 0 && Number(element.height) > 0);
  return { set, layout, original, scale };
}

const countBy = (kinds: string[]) => kinds.reduce<Record<string, number>>((acc, kind) => ({ ...acc, [kind]: (acc[kind] ?? 0) + 1 }), {});

// Recorded numbers (default settings, step 1 m): the plans use integer metre coordinates, so nothing moves.
const EXPECTED = {
  "spar-markt.svg": { counts: { shelf: 120, wall: 5, entrance: 1 }, maxDisplacement: 0 },
  "default-layout.svg": { counts: { shelf: 48, checkout: 6, entrance: 1 }, maxDisplacement: 0 },
  "demo.svg": { counts: { shelf: 6, entrance: 1 }, maxDisplacement: 0 },
} as const;

for (const plan of PLANS) {
  test(`round trip ${plan.svg}: every element is reproduced within one snap step, counts per kind are equal`, () => {
    const { set, original, scale, layout } = roundTrip(plan, 1);
    assert.equal(scale.ok && scale.widthM, layout.gridSize.width);
    assert.equal(scale.ok && scale.heightM, layout.gridSize.height);
    const accepted = set.proposals.filter((p) => p.accepted);
    assert.deepEqual(countBy(accepted.map((p) => p.kind)), countBy(original.map((e) => e.type)));
    assert.deepEqual(countBy(accepted.map((p) => p.kind)), EXPECTED[plan.svg].counts);
    assert.equal(set.proposals.filter((p) => !p.accepted).length, 0, "no proposal is ignored");
    // The plan's extent is the bounding box of the elements, not of the grid: shift by the extent origin.
    const dx = set.extent!.minX;
    const dy = set.extent!.minY;
    const remaining = original.map((element) => ({ ...element, x: element.x - dx, y: element.y - dy }));
    let maxDisplacement = 0;
    for (const proposal of accepted) {
      const rect = proposal.rect!;
      let best = -1;
      let bestDistance = Infinity;
      remaining.forEach((element, index) => {
        if (element.type !== proposal.kind) return;
        const distance = Math.max(Math.abs(element.x - rect.x), Math.abs(element.y - rect.y), Math.abs(Number(element.width) - rect.width), Math.abs(Number(element.height) - rect.height));
        if (distance < bestDistance) { bestDistance = distance; best = index; }
      });
      assert.ok(best >= 0, `no source element for ${proposal.kind}`);
      assert.ok(bestDistance <= 1, `within one snap step, got ${bestDistance}`);
      maxDisplacement = Math.max(maxDisplacement, bestDistance);
      remaining.splice(best, 1);
    }
    assert.equal(remaining.length, 0, "every source element was matched exactly once");
    assert.equal(maxDisplacement, EXPECTED[plan.svg].maxDisplacement);
  });
}

test("round trip with 0.5 m and with snapping off reproduces the same counts", () => {
  for (const plan of PLANS) {
    for (const step of [0.5, 0] as const) {
      const { set, original } = roundTrip(plan, step);
      assert.equal(set.proposals.filter((p) => p.accepted).length, original.length, `${plan.svg} at step ${step}`);
    }
  }
});

test("the 6 x 10 m demo plan is below the 5 m plan-size rule once its entrance and shelves are measured (blocked until the scale is changed)", () => {
  const { set } = roundTrip(PLANS[2], 1);
  assert.deepEqual(set.extent, { minX: 1, minY: 0, widthM: 4, heightM: 10 });
  assert.equal(set.extentStatus, "block");
  assert.equal(roundTrip(PLANS[0], 1).set.extentStatus, "ok");
  assert.equal(roundTrip(PLANS[1], 1).set.extentStatus, "ok");
});
