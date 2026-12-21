import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import type { LayoutElement } from "./model";
import { matchDraft, parsePlanReport } from "./planReport";
import {
  allViewStrings, comparisonLine, COVERAGE_ONLY_TEXT, criticalRows, FORBIDDEN_WORDS, hotCellRows, layerGeometry, matchLine,
  percent, REVIEW_FIRST_LINE, segmentRows, statusText, summaryRows
} from "./planReportView";

const read = (name: string) => readFileSync(new URL(`./fixtures/${name}`, import.meta.url), "utf8");
const model = parsePlanReport(read("plan-report-sample.json")).report!;
const planA = model.plans[0];
const strategyA = planA.strategies[0];
const grid = { width: 40, height: 60 };
const beacon = (id: number, minor: number, x: number, y: number): LayoutElement => ({ id, type: "beacon", beaconMinor: minor, x, y });
const draft = [beacon(1, 1, 10, 10), beacon(2, 2, 14.5, 12), beacon(3, 3, 30, 40)];

test("percent uses a decimal comma and one decimal at most", () => {
  assert.equal(percent(0.64), "64 %");
  assert.equal(percent(0.6449), "64,5 %");
});

test("summary rows: the headline is the worst world, nominal is its own row", () => {
  const rows = summaryRows(model, planA, strategyA);
  const headline = rows.find((r) => r.label.startsWith("Treffer im richtigen Gang, schlechtester Fall"))!;
  assert.match(headline.value, /^64 % \(schlechtester Fall: pessimistisch, Intervall 60 % bis 68 %, simuliert\)$/);
  assert.equal(rows.find((r) => r.label.startsWith("Treffer im richtigen Gang, nominal"))!.value, "82 %");
  assert.equal(rows.find((r) => r.label.startsWith("Fehl-Gang"))!.value, "21 %");
  assert.equal(rows.find((r) => r.label.startsWith("Hot-Spot-Zellen"))!.value, "3");
  assert.equal(rows.find((r) => r.label.startsWith("Kritische Beacons"))!.value, "2, 3");
  assert.ok(rows.every((r) => !/^(Modell|Regel)abdeckung/.test(r.label) || /Prognose|simuliert/.test(r.label)));
});

test("coverage-only report: coverage rows only and the fixed text", () => {
  const only = parsePlanReport(read("plan-report-coverage-only.json")).report!;
  const rows = summaryRows(only, only.plans[0], only.plans[0].strategies[0] ?? null);
  assert.ok(rows.length >= 3);
  assert.ok(rows.every((r) => !/Hot-Spot|Kritische|Treffer/.test(r.label)));
  assert.equal(COVERAGE_ONLY_TEXT, "Nur Abdeckung; kein Schätzer ausgeführt.");
});

test("match line texts", () => {
  const ok = matchDraft(grid, planA, { gridSize: grid, elements: draft });
  assert.deepEqual(matchLine(ok, grid, grid), { fits: true, text: "passt zum Entwurf" });
  const bad = matchDraft(grid, planA, { gridSize: { width: 30, height: 50 }, elements: [beacon(1, 1, 11, 10), beacon(2, 2, 14.5, 12), beacon(8, 8, 1, 1)] });
  const line = matchLine(bad, grid, { width: 30, height: 50 });
  assert.equal(line.fits, false);
  assert.match(line.text, /^weicht ab: Raster 40 × 60 im Bericht, 30 × 50 im Entwurf; 1 Beacon verschoben; 1 Beacon fehlt im Entwurf; 1 Beacon zusätzlich im Entwurf$/);
  const empty = matchLine(matchDraft(grid, planA, { gridSize: grid, elements: [] }), grid, grid);
  assert.match(empty.text, /Der Entwurf enthält keine Beacons/);
});

test("comparison line keeps 'nicht unterscheidbar'", () => {
  const b = model.plans[1];
  const line = comparisonLine(model, b.strategies[0])!;
  assert.match(line, /Vergleich mit plan-a \(simuliert\): −6 Prozentpunkte, Intervall −12 bis 1 Prozentpunkte; nicht unterscheidbar$/);
  assert.match(comparisonLine(model, strategyA)!, /Vergleichsplan/);
});

test("layer: three steps, hatch only on the top step, 0.20 listed but not drawn", () => {
  const geo = layerGeometry(strategyA, grid, draft);
  assert.deepEqual(geo.cells.map((c) => [c.x, c.y, c.step, c.hatched]), [[12, 11, 3, true], [13, 11, 2, false], [20, 30, 1, false]]);
  const rows = hotCellRows(strategyA);
  assert.equal(rows.length, 4);
  assert.equal(rows[3].drawn, false);
  assert.match(rows[3].text, /nicht eingezeichnet/);
  assert.match(rows[0].text, /^Zelle \(12, 11\), Gang A1: Fehl-Gang 90 % bei 40 Epochen \(simuliert\)$/);
});

test("layer: cells outside the draft grid are skipped and counted; rings only for beacons in the draft", () => {
  const geo = layerGeometry(strategyA, { width: 15, height: 60 }, draft);
  assert.equal(geo.outsideGrid, 1);
  assert.deepEqual(geo.cells.map((c) => c.x), [12, 13]);
  assert.deepEqual(geo.rings.map((r) => r.minor), [2, 3]);
  assert.deepEqual(layerGeometry(strategyA, grid, [beacon(2, 2, 5, 5)]).rings, [{ minor: 2, x: 5, y: 5 }]);
});

test("critical beacon rows: selectable or disabled", () => {
  const rows = criticalRows(strategyA, [beacon(7, 3, 1, 1)]);
  assert.deepEqual(rows, [
    { minor: 2, label: "Beacon 2: Beacon nicht im Entwurf", elementId: null },
    { minor: 3, label: "Beacon 3 auswählen", elementId: 7 }
  ]);
});

test("segment rows list the aisles", () => {
  assert.match(segmentRows(strategyA)[0].text, /^Gang A1: Fehl-Gang 78 % bei 65 Epochen \(simuliert\)$/);
});

test("status text announces the listed hot cells", () => {
  assert.equal(statusText(strategyA), "4 Hot-Spot-Zellen aufgelistet, 3 davon eingezeichnet (simuliert).");
});

test("no view string contains a verdict word; the first line carries the label", () => {
  assert.equal(REVIEW_FIRST_LINE, "Modellprognose, keine Messung. Kein Feldnachweis.");
  for (const plan of model.plans) {
    for (const s of plan.strategies) {
      for (const elements of [draft, []]) {
        const match = matchDraft(grid, plan, { gridSize: grid, elements });
        const texts = allViewStrings(model, plan, s, match, grid, elements);
        for (const text of texts) {
          for (const word of FORBIDDEN_WORDS) assert.ok(!new RegExp(`(^|[^\\p{L}])${word}`, "iu").test(text), `"${word}" in "${text}"`);
        }
      }
    }
  }
});
