import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import type { LayoutElement } from "./model";
import { matchDraft, parsePlanReport, PLAN_REPORT_MAX_BYTES } from "./planReport";

const read = (name: string) => readFileSync(new URL(`./fixtures/${name}`, import.meta.url), "utf8");
const sample = () => JSON.parse(read("plan-report-sample.json")) as Record<string, any>; // eslint-disable-line @typescript-eslint/no-explicit-any
const parse = (value: unknown) => parsePlanReport(JSON.stringify(value));

test("a valid sample is read with both plans, coverage joined by plan id and the strategy parts", () => {
  const out = parsePlanReport(read("plan-report-sample.json"));
  assert.deepEqual(out.errors, []);
  const report = out.report!;
  assert.equal(report.labelDe, "Modellprognose, keine Messung");
  assert.deepEqual(report.gridSize, { width: 40, height: 60 });
  assert.equal(report.coverageOnly, false);
  assert.deepEqual(report.plans.map((p) => p.id), ["plan-a", "plan-b"]);
  const a = report.plans[0];
  assert.equal(a.positions.length, 3);
  assert.equal(a.ruleCoverage, 0.62);
  assert.deepEqual(a.modelCoverage.map((m) => m.world), ["nominal", "pessimistic"]);
  const s = a.strategies[0];
  assert.equal(s.strategy, "trilateration");
  assert.equal(s.headline?.world, "pessimistic");
  assert.equal(s.headline?.aisleCorrect, 0.64);
  assert.equal(s.nominalAisleCorrect, 0.82);
  assert.equal(s.hotCells.length, 4);
  assert.deepEqual(s.criticalBeacons, [2, 3]);
  assert.equal(s.minAisleCorrectLoo, 0.41);
  assert.equal(report.plans[1].strategies[0].versusReference?.note, "not distinguishable");
  assert.equal(report.remainingFieldChecks.length, 6);
  assert.deepEqual(out.warnings, []);
});

test("a real EP-17 sample (no hot cells) and a coverage-only report are read", () => {
  const real = parsePlanReport(read("plan-report-ep17-sample.json"));
  assert.deepEqual(real.errors, []);
  assert.equal(real.report!.plans[0].strategies[0].hotCells.length, 0);
  assert.equal(real.report!.plans[0].strategies[0].hotspotCells, 0);
  const only = parsePlanReport(read("plan-report-coverage-only.json"));
  assert.deepEqual(only.errors, []);
  assert.equal(only.report!.coverageOnly, true);
  assert.deepEqual(only.report!.plans[0].strategies, []);
});

test("refusals: not JSON, too large, not an object", () => {
  assert.match(parsePlanReport("{nope").errors[0], /kein gültiges JSON/);
  assert.match(parsePlanReport("x".repeat(PLAN_REPORT_MAX_BYTES + 1)).errors[0], /größer als 5 MB/);
  assert.match(parsePlanReport("[]").errors[0], /JSON-Objekt/);
});

test("refusals: other schema version, not simulated, not advisory, wrong label", () => {
  const v2 = { ...sample(), schema: "indooro-plan-evaluation/2" };
  assert.equal(parse(v2).errors[0], "Dieses Berichtsformat (indooro-plan-evaluation/2) wird von dieser Editor-Version nicht gelesen.");
  for (const patch of [{ origin: "measured" }, { advisory: false }]) {
    const out = parse({ ...sample(), ...patch });
    assert.equal(out.report, null);
    assert.equal(out.errors[0], "Nur Berichte mit der Kennzeichnung ‚simuliert‘ werden angezeigt.");
  }
  assert.match(parse({ ...sample(), label: "Messung" }).errors[0], /Modellprognose, keine Messung/);
  assert.match(parse({ ...sample(), labelEn: "x" }).errors[0], /Kennzeichnung/);
});

test("a missing member is named by its JSON path", () => {
  const doc = sample();
  delete doc.plans[1].positions[2].x;
  const out = parse(doc);
  assert.equal(out.report, null);
  assert.ok(out.errors.some((e) => e.startsWith("plans[1].positions[2].x:")), out.errors.join("|"));
});

test("non-finite numbers, shares above 1 and non-integer cells are errors", () => {
  const nan = sample();
  nan.plans[0].positions[0].x = "NaN";
  assert.ok(parse(nan).errors.some((e) => e.startsWith("plans[0].positions[0].x")));
  const share = sample();
  share.hotspots[0].topCells[0].wrongAisleShare = 1.2;
  assert.ok(parse(share).errors.some((e) => /wrongAisleShare: Anteil/.test(e)));
  const cell = sample();
  cell.hotspots[0].topCells[0].x = 12.5;
  assert.ok(parse(cell).errors.some((e) => /topCells\[0\]\.x: ganze Zahl/.test(e)));
  const outside = sample();
  outside.hotspots[0].topCells[0].x = 45;
  assert.ok(parse(outside).errors.some((e) => /außerhalb des Berichtsgitters/.test(e)));
});

test("limits: 9 plans, 501 positions, 11 hot cells are errors", () => {
  const plans = sample();
  plans.plans = Array.from({ length: 9 }, (_, i) => ({ ...plans.plans[0], id: `p${i}` }));
  assert.ok(parse(plans).errors.some((e) => /^plans: höchstens 8/.test(e)));
  const positions = sample();
  positions.plans[0].positions = Array.from({ length: 501 }, (_, i) => ({ minor: i + 1, x: 1, y: 1, mount: "wall" }));
  assert.ok(parse(positions).errors.some((e) => /positions: höchstens 500/.test(e)));
  const hot = sample();
  hot.hotspots[0].topCells = Array.from({ length: 11 }, (_, i) => ({ x: i, y: 1, aisle: "A", n: 20, wrongAisleShare: 0.5 }));
  assert.ok(parse(hot).errors.some((e) => /topCells: höchstens 10/.test(e)));
});

test("hot cells with n below 10 are dropped with a warning; unknown members and long texts are handled", () => {
  const doc = sample();
  doc.hotspots[0].topCells.push({ x: 1, y: 1, aisle: "A9", n: 4, wrongAisleShare: 0.9 });
  doc.somethingNew = { a: 1 };
  doc.limits[0] = "L".repeat(700);
  const out = parse(doc);
  assert.deepEqual(out.errors, []);
  assert.equal(out.report!.plans[0].strategies[0].hotCells.length, 4);
  assert.match(out.warnings[0], /^1 Zelle mit weniger als 10 ausgewerteten Epochen wurde nicht übernommen/);
  assert.equal(out.report!.limits[0].length, 501);
  assert.ok(out.report!.limits[0].endsWith("…"));
});

test("an error does not return partial figures", () => {
  const doc = sample();
  doc.remainingFieldChecks = "no";
  const out = parse(doc);
  assert.equal(out.report, null);
  assert.ok(out.errors.length > 0);
});

const beacon = (id: number, minor: number | null, x: number, y: number): LayoutElement => ({ id, type: "beacon", beaconMinor: minor, x, y });
const planA = () => parsePlanReport(read("plan-report-sample.json")).report!.plans[0];
const grid = { width: 40, height: 60 };
const matching = () => [beacon(1, 1, 10, 10), beacon(2, 2, 14.5, 12), beacon(3, 3, 30, 40), { id: 9, type: "shelf", x: 1, y: 1 }];

test("matchDraft: matched", () => {
  const m = matchDraft(grid, planA(), { gridSize: grid, elements: matching() });
  assert.deepEqual([m.matched, m.moved, m.missingInDraft, m.extraInDraft, m.fits], [3, 0, 0, 0, true]);
});

test("matchDraft: tolerance 0.01 m, moved, missing, extra and unidentified beacons", () => {
  const near = matchDraft(grid, planA(), { gridSize: grid, elements: [beacon(1, 1, 10.01, 9.99), beacon(2, 2, 14.5, 12), beacon(3, 3, 30, 40)] });
  assert.equal(near.fits, true);
  const moved = matchDraft(grid, planA(), { gridSize: grid, elements: [beacon(1, 1, 10.02, 10), beacon(2, 2, 14.5, 12), beacon(3, 3, 30, 40)] });
  assert.deepEqual([moved.moved, moved.fits], [1, false]);
  const missing = matchDraft(grid, planA(), { gridSize: grid, elements: [beacon(1, 1, 10, 10), beacon(2, 2, 14.5, 12)] });
  assert.equal(missing.missingInDraft, 1);
  const extra = matchDraft(grid, planA(), { gridSize: grid, elements: [...matching(), beacon(5, 77, 3, 3), beacon(6, null, 4, 4)] });
  assert.equal(extra.extraInDraft, 2);
  const none = matchDraft(grid, planA(), { gridSize: grid, elements: [] });
  assert.deepEqual([none.draftHasNoBeacons, none.missingInDraft, none.fits], [true, 3, false]);
});

test("matchDraft: a different grid never fits", () => {
  const m = matchDraft(grid, planA(), { gridSize: { width: 30, height: 50 }, elements: matching() });
  assert.deepEqual([m.gridMatches, m.fits, m.matched], [false, false, 3]);
});

test("matchDraft sees a drag preview because it only reads the elements it is given", () => {
  const preview = matching().map((e) => (e.id === 2 ? { ...e, x: 15.5 } : e));
  assert.equal(matchDraft(grid, planA(), { gridSize: grid, elements: preview }).fits, false);
});
