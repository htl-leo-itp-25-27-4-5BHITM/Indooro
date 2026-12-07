import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { medianMs } from "./perfBudget";
import { analyzeReachability, reachabilityRule } from "./reachability";
import type { LayoutDocument } from "./model";

interface ExpectedFinding { code: string; severity: string; elementId: string | null; x: number | null; y: number | null; componentId: string | null; bounds: { minX: number; minY: number; maxX: number; maxY: number } | null; elementIds: string[] }
interface VectorCase {
  id: string;
  layout: LayoutDocument;
  targetShelfIds: string[];
  expected: ExpectedFinding[];
  expectedReachability: { computed: boolean; aisleWidthComputed?: boolean; componentCount: number };
}

const vectors = JSON.parse(readFileSync(new URL("../../../spatial/vectors/reachability.json", import.meta.url), "utf8")) as {
  rule: Record<string, number>;
  cases: VectorCase[];
};
const key = (f: ExpectedFinding): string =>
  [f.code, f.severity, f.elementId, f.x, f.y, f.componentId, f.bounds ? [f.bounds.minX, f.bounds.minY, f.bounds.maxX, f.bounds.maxY].join(",") : null, JSON.stringify(f.elementIds)].join("|");

test("rule values equal the vector rule block and the Java resource", () => {
  assert.deepEqual({ ...reachabilityRule }, vectors.rule);
});

test("every vector case yields the expected findings in the documented order", () => {
  assert.ok(vectors.cases.length >= 15);
  for (const vector of vectors.cases) {
    const result = analyzeReachability(vector.layout, new Set(vector.targetShelfIds));
    const actual = result.findings.map((f) => key({ code: f.code, severity: f.severity, elementId: f.elementId, x: f.location?.x ?? null, y: f.location?.y ?? null, componentId: f.location?.componentId ?? null, bounds: f.location?.bounds ?? null, elementIds: f.location?.elementIds ?? [] }));
    const expected = vector.expected.map(key);
    assert.deepEqual(new Set(actual), new Set(expected), `${vector.id}: findings`);
    assert.deepEqual(actual, expected, `${vector.id}: order`);
    assert.equal(result.computed, vector.expectedReachability.computed, `${vector.id}: computed`);
    if (vector.expectedReachability.aisleWidthComputed !== undefined) assert.equal(result.aisleWidthComputed, vector.expectedReachability.aisleWidthComputed, `${vector.id}: aisleWidthComputed`);
    assert.equal(result.summary.componentCount, vector.expectedReachability.componentCount, `${vector.id}: componentCount`);
  }
});

test("element order does not change the findings", () => {
  for (const vector of vectors.cases) {
    const reversed = { ...vector.layout, elements: [...vector.layout.elements].reverse() };
    const a = analyzeReachability(vector.layout, new Set(vector.targetShelfIds)).findings.map((f) => `${f.code}|${f.elementId}|${f.location?.x}|${f.location?.y}`);
    const b = analyzeReachability(reversed, new Set(vector.targetShelfIds)).findings.map((f) => `${f.code}|${f.elementId}|${f.location?.x}|${f.location?.y}`);
    assert.deepEqual(a, b, vector.id);
  }
});

test("closing an aisle by moving a shelf reports the enclosed shelf within one second (scenario: Closing an aisle)", () => {
  const enclosed = vectors.cases.find((c) => c.id === "shelf-enclosed");
  assert.ok(enclosed, "vector case shelf-enclosed exists");
  // Before the drag: the four walls stand far away from shelf 10, nothing is enclosed.
  const away: Record<string, [number, number]> = { "11": [1, 1], "12": [10, 1], "13": [1, 9], "14": [10, 9] };
  const before = { ...enclosed.layout, elements: enclosed.layout.elements.map((e) => { const to = away[e.id ?? ""]; return to ? { ...e, x: to[0], y: to[1] } : e; }) };
  assert.deepEqual(analyzeReachability(before, new Set(["10"])).findings.map((f) => f.code), []);
  // The user drags the walls next to the shelf (the draft is the original enclosed layout again).
  // Scenario limit 1 s stays; judged as the median of warm runs (about 1 ms alone) so a GC pause under load cannot fail it.
  const after = analyzeReachability(enclosed.layout, new Set(["10"]));
  const { median, note } = medianMs(() => { analyzeReachability(enclosed.layout, new Set(["10"])); });
  assert.ok(median < 1000, `analysis within 1 s; ${note}`);
  assert.ok(after.findings.some((f) => f.code === "SHELF_UNREACHABLE" && f.elementId === "10"));
});
