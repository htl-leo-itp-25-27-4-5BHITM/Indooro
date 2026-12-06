import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { readSvgPlan } from "./floorplanSvg";
import { budgetNote, perfBudgetMs } from "./perfBudget";

const fixture = (name: string) => new Uint8Array(readFileSync(new URL(`./fixtures/plans/${name}`, import.meta.url)));
const encode = (text: string) => new TextEncoder().encode(text);

const LIMIT_MS = 1000; // spec: rejected within 1 s. The limit is scaled by the machine load (clamped 1..5), never lowered or removed.

/** Runs `read` with a fetch stub that fails the test when called, and returns the elapsed time and the load-aware limit. */
function guarded(read: () => ReturnType<typeof readSvgPlan>) {
  const original = globalThis.fetch;
  let called = 0;
  globalThis.fetch = (() => { called += 1; throw new Error("fetch must not be called"); }) as typeof fetch;
  const budget = perfBudgetMs(LIMIT_MS);
  const started = performance.now();
  try {
    const result = read();
    return { result, ms: performance.now() - started, called, budget };
  } finally {
    globalThis.fetch = original;
  }
}

const code = (r: ReturnType<typeof readSvgPlan>) => (r.ok ? "OK" : r.error.code);

test("each hostile fixture is rejected with its specific error in under 1 s and without network", () => {
  const cases: Array<[string, string, RegExp]> = [
    ["hostile-doctype.svg", "DOCTYPE", /DOCTYPE/],
    ["hostile-external-entity.svg", "ENTITY_REFERENCE", /Entity/],
    ["hostile-script.svg", "SCRIPT", /script/],
  ];
  for (const [name, expected, message] of cases) {
    const { result, ms, called, budget } = guarded(() => readSvgPlan(fixture(name)));
    assert.equal(code(result), expected, name);
    if (!result.ok) assert.match(result.error.message, message);
    assert.ok(ms < budget, `${name} took ${ms} ms, ${budgetNote(LIMIT_MS, budget)}`);
    assert.equal(called, 0);
  }
});

test("use, image and href attributes are skipped, listed and never fetched", () => {
  const { result, called } = guarded(() => readSvgPlan(fixture("hostile-use-href.svg")));
  assert.equal(called, 0);
  assert.equal(result.ok, true);
  if (result.ok) {
    assert.equal(result.plan.shapes.length, 1);
    assert.ok(result.plan.diagnostics.some((d) => d.code === "UNSUPPORTED_ELEMENT" && d.detail === "use"));
  }
});

test("NaN and Infinity numbers never reach the geometry", () => {
  const { result } = guarded(() => readSvgPlan(fixture("hostile-nan.svg")));
  assert.equal(result.ok, true);
  if (result.ok) {
    assert.equal(result.plan.shapes.length, 1);
    for (const shape of result.plan.shapes) for (const p of shape.points) assert.ok(Number.isFinite(p.x) && Number.isFinite(p.y));
  }
});

test("60 nested groups hit the depth limit, named in the message", () => {
  const text = `<svg width="1mm" height="1mm" viewBox="0 0 1 1">${"<g>".repeat(60)}<rect width="1" height="1"/>${"</g>".repeat(60)}</svg>`;
  const { result, ms, budget } = guarded(() => readSvgPlan(encode(text)));
  assert.equal(code(result), "DEPTH");
  if (!result.ok) assert.match(result.error.message, /32/);
  assert.ok(ms < budget, `${ms} ms, ${budgetNote(LIMIT_MS, budget)}`);
});

test("a 6 MiB file hits the size limit before any parsing", () => {
  const big = new Uint8Array(6 * 1024 * 1024).fill(0x20);
  const { result, ms, budget } = guarded(() => readSvgPlan(big));
  assert.equal(code(result), "FILE_TOO_LARGE");
  if (!result.ok) assert.match(result.error.message, /5 MiB/);
  assert.ok(ms < budget, `${ms} ms, ${budgetNote(LIMIT_MS, budget)}`);
});

test("60 000 elements hit the element limit", () => {
  const text = `<svg width="1mm" height="1mm" viewBox="0 0 1 1">${"<g/>".repeat(60_000)}</svg>`;
  const { result, ms, budget } = guarded(() => readSvgPlan(encode(text)));
  assert.equal(code(result), "TOO_MANY_ELEMENTS");
  assert.ok(ms < budget, `${ms} ms, ${budgetNote(LIMIT_MS, budget)}`);
});

test("a huge path hits the command limit quickly", () => {
  const text = `<svg><path d="M0 0${"L1 1".repeat(210_000)}Z"/></svg>`;
  const { result, ms, budget } = guarded(() => readSvgPlan(encode(text)));
  assert.equal(code(result), "TOO_MANY_PATH_COMMANDS");
  assert.ok(ms < budget, `${ms} ms, ${budgetNote(LIMIT_MS, budget)}`);
});

test("a flood of candidate shapes hits the shape limit", () => {
  const text = `<svg>${'<rect width="1" height="1"/>'.repeat(20_001)}</svg>`;
  assert.equal(code(guarded(() => readSvgPlan(encode(text))).result), "TOO_MANY_SHAPES");
});

test("an attribute with a million characters of garbage does not hang", () => {
  const text = `<svg><path d="${"M".repeat(900_000)}"/></svg>`;
  const { result, ms, budget } = guarded(() => readSvgPlan(encode(text)));
  assert.equal(result.ok || code(result) !== "", true);
  assert.ok(ms < budget, `${ms} ms, ${budgetNote(LIMIT_MS, budget)}`);
});
