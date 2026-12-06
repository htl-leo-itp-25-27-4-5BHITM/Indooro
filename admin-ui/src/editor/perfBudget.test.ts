import assert from "node:assert/strict";
import test from "node:test";
import { MAX_FACTOR, REFERENCE_MS, budgetNote, loadFactor, medianMs, perfBudgetMs } from "./perfBudget";

test("an idle machine gives factor 1 and the unchanged base budget", () => {
  assert.equal(loadFactor(() => REFERENCE_MS / 2), 1);
  assert.equal(perfBudgetMs(1000, () => REFERENCE_MS), 1000);
});

test("load scales the budget proportionally", () => {
  assert.equal(perfBudgetMs(1000, () => REFERENCE_MS * 3), 3000);
});

test("the factor is clamped to MAX_FACTOR, so an order of magnitude slowdown still exceeds the budget", () => {
  assert.equal(loadFactor(() => REFERENCE_MS * 100), MAX_FACTOR);
  const budget = perfBudgetMs(1000, () => REFERENCE_MS * 100);
  assert.equal(budget, 5000);
  assert.ok(10 * 1000 > budget);
});

test("the median of five calibrations ignores one lucky fast and one slow sample", () => {
  const values = [1, 100, REFERENCE_MS * 2, REFERENCE_MS * 2, 100];
  let i = 0;
  assert.equal(loadFactor(() => values[i++]), 2 * 1);
  assert.equal(loadFactor(() => Number.NaN), MAX_FACTOR);
});

test("budgetNote shows factor and budget", () => {
  assert.match(budgetNote(1000, 2500), /load factor 2\.50, budget 2500 ms \(base 1000 ms\)/);
});

test("medianMs warms up, ignores one outlier and reports the samples", () => {
  let calls = 0;
  const { median, note } = medianMs(() => { calls++; if (calls === 25) { const end = performance.now() + 30; while (performance.now() < end); } }, 20, 9);
  assert.equal(calls, 29);
  assert.ok(median < 30, note);
  assert.match(note, /median of 9 warm runs/);
});

test("medianMs reports a consistent slowdown", () => {
  const { median } = medianMs(() => { const end = performance.now() + 20; while (performance.now() < end); }, 1, 3);
  assert.ok(median >= 19);
});
