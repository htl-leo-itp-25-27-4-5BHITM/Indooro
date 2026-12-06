import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { parseXml } from "./floorplanXml";
import { composeTransforms, type Matrix, parsePathData, parseSvgPlan, parseTransformList, type SvgPlan } from "./floorplanSvg";

const fixture = (name: string) => readFileSync(new URL(`./fixtures/plans/${name}`, import.meta.url), "utf8");
function plan(text: string): SvgPlan {
  const xml = parseXml(text);
  assert.equal(xml.ok, true);
  if (!xml.ok) throw new Error("xml");
  const result = parseSvgPlan(xml.root);
  assert.equal(result.ok, true, result.ok ? "" : result.error.message);
  if (!result.ok) throw new Error("svg");
  return result.plan;
}
const svg = (body: string, attrs = `width="100mm" height="50mm" viewBox="0 0 100 50"`) => `<svg xmlns="http://www.w3.org/2000/svg" xmlns:inkscape="i" ${attrs}>${body}</svg>`;
const count = (p: SvgPlan, code: string, detail?: string) => p.diagnostics.filter((d) => d.code === code && (detail === undefined || d.detail === detail)).reduce((sum, d) => sum + d.count, 0);
const near = (a: number, b: number, eps = 1e-9) => assert.ok(Math.abs(a - b) < eps, `${a} != ${b}`);

test("reads the root size attributes and viewBox", () => {
  const p = plan(svg("", `width="32000mm" height="25000mm" viewBox="0 0 32000 25000"`));
  assert.deepEqual(p.root, { width: "32000mm", height: "25000mm", viewBox: [0, 0, 32000, 25000] });
  assert.equal(plan(svg("", `width="1"`)).root.viewBox, null);
});

test("extracts rect, polygon, closed polyline and path shapes", () => {
  const p = plan(svg(`
    <rect x="1" y="2" width="3" height="4"/>
    <polygon points="0,0 10,0 10,5 0,5"/>
    <polyline points="0,0 10,0 10,5 0,5 0,0"/>
    <path d="M 0 0 H 10 V 5 H 0 Z"/>
    <path d="m 0 0 l 10 0 l 0 5 l -10 0 z"/>
    <path d="M0,0 10,0 10,5 0,5 0,0"/>`));
  assert.equal(p.shapes.length, 6);
  assert.deepEqual(p.shapes[0].points, [{ x: 1, y: 2 }, { x: 4, y: 2 }, { x: 4, y: 6 }, { x: 1, y: 6 }]);
  for (const shape of p.shapes.slice(1)) assert.deepEqual(shape.points, [{ x: 0, y: 0 }, { x: 10, y: 0 }, { x: 10, y: 5 }, { x: 0, y: 5 }]);
  assert.equal(p.shapes[0].tag, "rect");
});

test("open polylines and open subpaths are not shapes; lines are counted", () => {
  const p = plan(svg(`<polyline points="0,0 10,0 10,5"/><path d="M 0 0 L 5 5"/><line x1="0" y1="0" x2="1" y2="1"/><line x1="0" y1="0" x2="1" y2="1"/>`));
  assert.equal(p.shapes.length, 0);
  assert.equal(count(p, "OPEN_SHAPE"), 2);
  assert.equal(count(p, "LINE_NOT_IMPORTED"), 2);
});

test("unsupported elements, path commands and transforms are listed with counts", () => {
  const p = plan(fixture("with-curves.svg"));
  assert.equal(p.shapes.length, 2);
  assert.equal(count(p, "UNSUPPORTED_PATH_COMMAND", "C"), 1);
  assert.equal(count(p, "UNSUPPORTED_PATH_COMMAND", "Q"), 1);
  assert.equal(count(p, "UNSUPPORTED_ELEMENT", "circle"), 1);
  const use = plan(fixture("with-use.svg"));
  assert.equal(use.shapes.length, 1, "use and symbol content is not imported");
  assert.equal(count(use, "UNSUPPORTED_ELEMENT", "use"), 2);
  assert.equal(count(use, "UNSUPPORTED_ELEMENT", "defs"), 1);
  const skew = plan(svg(`<g transform="skewX(10)"><rect width="1" height="1"/><rect width="2" height="2"/></g><rect transform="skewY(5)" width="1" height="1"/><rect width="9" height="9"/>`));
  assert.equal(skew.shapes.length, 1);
  assert.equal(count(skew, "UNSUPPORTED_TRANSFORM"), 3);
  for (const bad of ["image", "text", "clipPath", "mask", "ellipse"]) {
    assert.equal(count(plan(svg(`<${bad}/>`)), "UNSUPPORTED_ELEMENT", bad), 1, bad);
  }
});

test("never fetches href values", () => {
  const original = globalThis.fetch;
  globalThis.fetch = (() => { throw new Error("fetch called"); }) as typeof fetch;
  try {
    const p = plan(fixture("hostile-use-href.svg"));
    assert.equal(p.shapes.length, 1);
    assert.equal(count(p, "UNSUPPORTED_ELEMENT", "use"), 1);
    assert.equal(count(p, "UNSUPPORTED_ELEMENT", "image"), 1);
  } finally {
    globalThis.fetch = original;
  }
});

test("hidden elements hide their subtree", () => {
  const p = plan(fixture("hidden-layer.svg"));
  assert.equal(p.shapes.length, 1);
  assert.equal(p.shapes[0].layer, "Regale");
  assert.equal(count(p, "HIDDEN_ELEMENT"), 3);
  assert.equal(plan(svg(`<rect width="1" height="1" display="none"/><rect width="1" height="1" style="DISPLAY : none"/><rect width="1" height="1" style="fill:red"/>`)).shapes.length, 1);
});

test("transform parsing and composition", () => {
  const translate = parseTransformList("translate(10 20)");
  assert.deepEqual(translate, [1, 0, 0, 1, 10, 20]);
  assert.deepEqual(parseTransformList("translate(5)"), [1, 0, 0, 1, 5, 0]);
  assert.deepEqual(parseTransformList("scale(2)"), [2, 0, 0, 2, 0, 0]);
  assert.deepEqual(parseTransformList("scale(2,3)"), [2, 0, 0, 3, 0, 0]);
  assert.deepEqual(parseTransformList("matrix(1 2 3 4 5 6)"), [1, 2, 3, 4, 5, 6]);
  const rotated = parseTransformList("rotate(90 10 10)") as Matrix;
  {
    // (20,10) rotated clockwise (y down) by 90 degrees about (10,10) ends at (10,20)
    const x = rotated[0] * 20 + rotated[2] * 10 + rotated[4];
    const y = rotated[1] * 20 + rotated[3] * 10 + rotated[5];
    near(x, 10); near(y, 20);
  }
  assert.equal(parseTransformList("skewX(5)"), "unsupported");
  assert.equal(parseTransformList("translate(1 2) skewY(1)"), "unsupported");
  assert.equal(parseTransformList("bogus(1)"), "unsupported");
  assert.equal(parseTransformList("translate(NaN)"), "unsupported");
  assert.equal(parseTransformList(""), null);
  // list order: translate then scale means scale is applied first to the point
  const list = parseTransformList("translate(10 0) scale(2)") as Matrix;
  assert.deepEqual(list, composeTransforms([1, 0, 0, 1, 10, 0], [2, 0, 0, 2, 0, 0]));
  assert.equal(list[0] * 3 + list[4], 16);
});

test("transforms compose down the tree", () => {
  const p = plan(svg(`<g transform="translate(10 20)"><g transform="scale(2)"><rect x="1" y="1" width="2" height="3"/></g></g>`));
  assert.deepEqual(p.shapes[0].points, [{ x: 12, y: 22 }, { x: 16, y: 22 }, { x: 16, y: 28 }, { x: 12, y: 28 }]);
});

test("rotated rect fixture is transformed about its centre", () => {
  const p = plan(fixture("rotated-30.svg"));
  assert.equal(p.shapes.length, 1);
  const [a, b] = p.shapes[0].points;
  near(Math.atan2(b.y - a.y, b.x - a.x) * 180 / Math.PI, 30, 1e-6);
});

test("layer name: nearest group with inkscape:label, data-layer or id", () => {
  const p = plan(svg(`
    <g id="outer" inkscape:label="Regale"><g><rect width="1" height="1"/></g></g>
    <g id="Wände"><rect width="1" height="1"/></g>
    <g data-layer="Kassen" id="x"><rect width="1" height="1"/></g>
    <rect width="1" height="1"/>
    <g inkscape:label="A"><g inkscape:label="B"><rect width="1" height="1"/></g></g>`));
  assert.deepEqual(p.shapes.map((s) => s.layer), ["Regale", "Wände", "Kassen", "", "B"]);
});

test("invalid numbers drop the shape and are counted", () => {
  const p = plan(fixture("hostile-nan.svg"));
  assert.equal(p.shapes.length, 1);
  assert.ok(count(p, "INVALID_NUMBER") >= 2);
  assert.equal(count(plan(svg(`<rect x="1e999" width="1" height="1"/><rect width="0" height="1"/><rect width="-1" height="1"/>`)), "INVALID_NUMBER"), 3);
});

test("path data parser: implicit repeats, relative commands, compact numbers", () => {
  const r = parsePathData("M0 0 10 0 10 5 0 5z");
  assert.equal(r.unsupported.length, 0);
  assert.equal(r.subpaths.length, 1);
  assert.equal(r.subpaths[0].closed, true);
  assert.equal(r.subpaths[0].points.length, 4);
  const compact = parsePathData("M1-2L3.5.5-4e1 6");
  assert.deepEqual(compact.subpaths[0].points, [{ x: 1, y: -2 }, { x: 3.5, y: 0.5 }, { x: -40, y: 6 }]);
  const hv = parsePathData("m 1 1 h 2 v 3 H 0 V 0 z");
  assert.deepEqual(hv.subpaths[0].points, [{ x: 1, y: 1 }, { x: 3, y: 1 }, { x: 3, y: 4 }, { x: 0, y: 4 }, { x: 0, y: 0 }]);
  assert.equal(parsePathData("M 0 0 A 1 1 0 0 1 2 2 Z").unsupported[0], "A");
  assert.equal(parsePathData("M 0 NaN L 1 1").invalid, true);
  assert.equal(parsePathData("L 1 1").invalid, true, "missing initial moveto");
});

test("limits: path commands and candidate shapes", () => {
  const manyCommands = `<path d="M 0 0 ${"L1 1".repeat(200_001)}Z"/>`;
  const xml = parseXml(svg(manyCommands));
  assert.equal(xml.ok, true);
  if (xml.ok) {
    const result = parseSvgPlan(xml.root);
    assert.equal(result.ok, false);
    assert.equal(result.ok ? "" : result.error.code, "TOO_MANY_PATH_COMMANDS");
  }
  const manyShapes = `<rect width="1" height="1"/>`.repeat(20_001);
  const shapes = parseXml(svg(manyShapes));
  assert.equal(shapes.ok, true);
  if (shapes.ok) {
    const result = parseSvgPlan(shapes.root);
    assert.equal(result.ok ? "" : result.error.code, "TOO_MANY_SHAPES");
  }
});

test("the root must be an svg element", () => {
  const xml = parseXml(`<html/>`);
  assert.equal(xml.ok, true);
  if (xml.ok) {
    const result = parseSvgPlan(xml.root);
    assert.equal(result.ok ? "" : result.error.code, "NOT_SVG");
  }
});

test("generated plans yield the expected shape counts", () => {
  assert.equal(plan(fixture("spar-markt.svg")).shapes.length, 126);
  assert.equal(plan(fixture("demo.svg")).shapes.length, 7);
  assert.equal(plan(fixture("default-layout.svg")).shapes.length, 55);
});
