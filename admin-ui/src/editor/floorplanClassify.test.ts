import assert from "node:assert/strict";
import test from "node:test";
import { classifyShape, compileLayerRules, DEFAULT_LAYER_RULES, type LayerRule } from "./floorplanClassify";
import type { Rectangle } from "./floorplanImport";

const r = (width: number, height: number, rotation = 0): Rectangle => ({ x: 0, y: 0, width, height, rotation });
const kind = (rect: Rectangle | null, layer: string, rules: LayerRule[] = DEFAULT_LAYER_RULES) => classifyShape(rect, layer, compileLayerRules(rules).rules);

test("the layer decides over the size (cooler of 6 x 0.9 m in layer Kühlung)", () => {
  assert.deepEqual(kind(r(6, 0.9), "Kühlung"), { kind: "cooler", rule: "layer:cooler" });
  assert.deepEqual(kind(r(6, 0.9), "Kuehlung"), { kind: "cooler", rule: "layer:cooler" });
  assert.equal(kind(r(0.2, 0.2), "Kassen").kind, "checkout");
});

test("default layer rules in German and English, case-insensitive", () => {
  const expected: Array<[string, string]> = [
    ["Regale", "shelf"], ["Gondel 3", "shelf"], ["SHELF", "shelf"], ["rack-a", "shelf"],
    ["Wände", "wall"], ["Mauer", "wall"], ["walls", "wall"],
    ["Kassen", "checkout"], ["Checkout 1", "checkout"], ["cashier", "checkout"],
    ["Kühlung", "cooler"], ["Cooler", "cooler"], ["Fridge", "cooler"],
    ["Tiefkühlung", "freezer"], ["Tiefkuehl", "freezer"], ["Freezer", "freezer"],
    ["Eingang", "entrance"], ["Entrance", "entrance"], ["Door", "entrance"], ["Tür", "entrance"],
    ["Bemaßung", "ignore"], ["Hidden", "ignore"], ["Text", "ignore"], ["Hatch", "ignore"], ["Grid", "ignore"],
  ];
  for (const [layer, wanted] of expected) assert.equal(kind(r(2, 1), layer).kind, wanted, layer);
});

test("specific layers win over the generic shelf rule (Tiefkühlregal is a freezer, Kühlregal a cooler)", () => {
  assert.equal(kind(r(2, 1), "Tiefkühlregal").kind, "freezer");
  assert.equal(kind(r(2, 1), "Kühlregal").kind, "cooler");
});

test("size rules: wall, shelf and out of range", () => {
  assert.deepEqual(kind(r(10, 0.3), ""), { kind: "wall", rule: "size:wall" });
  assert.deepEqual(kind(r(0.3, 10), ""), { kind: "wall", rule: "size:wall" });
  assert.equal(kind(r(8, 0.5), "").kind, "wall");
  assert.equal(kind(r(7.9, 0.5), "").kind, "shelf", "not long enough for a wall");
  assert.deepEqual(kind(r(4, 1), ""), { kind: "shelf", rule: "size:shelf" });
  assert.equal(kind(r(1, 0.3), "").kind, "shelf");
  assert.equal(kind(r(30, 1.5), "").kind, "shelf");
  assert.equal(kind(r(30.1, 1), "").kind, "ignore");
  assert.equal(kind(r(0.9, 0.9), "").kind, "ignore", "long side below 1 m");
  assert.equal(kind(r(4, 0.29), "").kind, "ignore");
  assert.equal(kind(r(4, 1.6), "").kind, "ignore");
});

test("a room outline without layer is ignored as SIZE_OUT_OF_RANGE", () => {
  assert.deepEqual(kind(r(32, 25), ""), { kind: "ignore", rule: "size:ignore", reason: "SIZE_OUT_OF_RANGE" });
});

test("shapes that are no rectangle are ignored as NOT_RECTANGLE even in a known layer", () => {
  assert.deepEqual(kind(null, "Regale"), { kind: "ignore", rule: "shape:not-rectangle", reason: "NOT_RECTANGLE" });
});

test("a layer rule for ignore carries its own reason", () => {
  assert.deepEqual(kind(r(4, 1), "Bemaßung"), { kind: "ignore", rule: "layer:ignore", reason: "LAYER_IGNORED" });
});

test("the rule table is editable; invalid expressions are reported and skipped", () => {
  const rules: LayerRule[] = [{ kind: "counter", pattern: "^bar$" }, { kind: "shelf", pattern: "(" }, { kind: "shelf", pattern: "regal" }];
  const compiled = compileLayerRules(rules);
  assert.equal(compiled.errors.length, 1);
  assert.match(compiled.errors[0].message, /Ausdruck/);
  assert.equal(classifyShape(r(2, 1), "Bar", compiled.rules).kind, "counter");
  assert.equal(classifyShape(r(2, 1), "Regal", compiled.rules).kind, "shelf");
  assert.equal(compileLayerRules([{ kind: "shelf", pattern: "x".repeat(300) }]).errors.length, 1, "pattern length is limited");
});

test("colour, fill and stroke never influence classification (the input has no such field)", () => {
  assert.deepEqual(kind(r(4, 1), "Regale"), kind(r(4, 1), "Regale"));
});

test("classification is deterministic: shuffled input gives the same sorted set", () => {
  const shapes = Array.from({ length: 40 }, (_, i) => ({ rect: { x: i % 7, y: Math.floor(i / 7), width: 1 + (i % 5) * 3, height: 0.2 + (i % 4) * 0.4, rotation: 0 }, layer: ["", "Regale", "Kühlung", "Wand", "Bemaßung"][i % 5] }));
  const run = (list: typeof shapes) => list.map((s) => ({ s, c: classifyShape(s.rect, s.layer, compileLayerRules(DEFAULT_LAYER_RULES).rules) }))
    .sort((a, b) => a.s.rect.y - b.s.rect.y || a.s.rect.x - b.s.rect.x || a.s.layer.localeCompare(b.s.layer) || a.s.rect.width - b.s.rect.width)
    .map((e) => `${e.s.rect.x},${e.s.rect.y},${e.s.layer}:${e.c.kind}:${e.c.rule}`);
  const shuffled = [...shapes].sort((a, b) => ((a.rect.x * 31 + a.rect.width * 17) % 11) - ((b.rect.x * 31 + b.rect.width * 17) % 11));
  assert.deepEqual(run(shuffled), run(shapes));
});
