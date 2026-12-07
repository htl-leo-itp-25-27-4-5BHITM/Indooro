// Robust wall-clock assertions for unit tests (same approach as EP-103 tools/beacon-lab/src/test/perfBudget.ts and PR #428;
// copied on purpose, no cross-package import). Budgets are never raised: on an idle machine the factor is 1 and the limit is
// the base limit unchanged.
//
// Two tools:
//  - medianMs(fn): for cheap operations (a few ms). Warm-up runs, then the median of several timed runs; a single GC pause or
//    scheduling blip cannot decide the test, a real slowdown shifts the median.
//  - perfBudgetMs(baseMs): for "does not hang" guards around one expensive call (hundreds of ms) that cannot be repeated
//    cheaply. A fixed CPU loop is timed five times, the median divided by REFERENCE_MS is the load factor, clamped to
//    [1, MAX_FACTOR]. Call it right before the timed section.
//
// Detection: a slowdown by factor s over the alone duration is caught when s * alone > budget. With the clamp the budget is at
// most 5 * base, so a slowdown of one order of magnitude (10x over a base limit) still fails even at maximum load.

/**
 * Duration in ms of `defaultLoop` when the machine is not busy. Calibration 2026-12-06 on the build machine (4 cores shared
 * with other agents, load average above 20, Node 22): medians of 20 calls were 14 to 24 ms (fastest single call 10 ms), so 12 ms is about the idle
 * value, certainly not below it; a too-high reference only makes the budget more generous at factor 1, never tighter. Timing figures of this
 * kind are `simulated`, not team measurements. Re-measure if LOOP_ITERATIONS changes.
 */
export const REFERENCE_MS = 12;
export const MAX_FACTOR = 5;
export const LOOP_ITERATIONS = 500_000;
const SAMPLES = 5;
let sink = 0;

/** Fixed synchronous CPU work; returns its duration in ms. */
export function defaultLoop(): number {
  const t0 = performance.now();
  let x = 0;
  for (let i = 1; i <= LOOP_ITERATIONS; i++) x = (x + Math.sqrt(i) * Math.sin(i)) % 1000;
  sink = x; // keep the result observable so the loop is not optimised away
  return performance.now() - t0;
}

/** Median of five calibrations over REFERENCE_MS, clamped to [1, MAX_FACTOR]. `measure` is injectable for tests. */
export function loadFactor(measure: () => number = defaultLoop): number {
  const xs: number[] = [];
  for (let i = 0; i < SAMPLES; i++) xs.push(measure());
  xs.sort((a, b) => a - b);
  const f = xs[Math.floor(SAMPLES / 2)] / REFERENCE_MS;
  return Math.min(MAX_FACTOR, Math.max(1, Number.isFinite(f) ? f : MAX_FACTOR));
}

/** `baseMs` scaled by the load factor: the base on an idle machine, at most MAX_FACTOR * base. */
export function perfBudgetMs(baseMs: number, measure?: () => number): number {
  return baseMs * loadFactor(measure);
}

/** Text for an assertion message, so a failure shows factor and budget. */
export function budgetNote(baseMs: number, budgetMs: number): string {
  return `load factor ${(budgetMs / baseMs).toFixed(2)}, budget ${Math.round(budgetMs)} ms (base ${baseMs} ms)`;
}

/** Median of `runs` timed calls of `fn` after `warmup` untimed calls, with the sorted samples for the failure message. */
export function medianMs(fn: () => void, warmup = 20, runs = 9): { median: number; note: string } {
  for (let i = 0; i < warmup; i++) fn();
  const samples: number[] = [];
  for (let i = 0; i < runs; i++) {
    const t0 = performance.now();
    fn();
    samples.push(performance.now() - t0);
  }
  samples.sort((a, b) => a - b);
  return { median: samples[Math.floor(samples.length / 2)], note: `median of ${runs} warm runs; samples ms: ${samples.map((s) => s.toFixed(1)).join(" ")}` };
}

export function _sink(): number {
  return sink;
}
