// Load-aware budget for wall-clock assertions (EP-103, openspec change stabilize-beacon-lab-tests-under-load).
//
//   const t0 = performance.now(); ...work...; const dt = performance.now() - t0;
//   expect(dt, budgetNote(3000)).toBeLessThan(perfBudgetMs(3000));
//
// A fixed synchronous CPU loop is timed five times; the median result divided by REFERENCE_MS is the load
// factor, clamped to [1, MAX_FACTOR]. On an idle machine the factor is 1 and the budget is the base limit
// unchanged. The clamp bounds the slack at 5 times the base, so a slowdown of one order of magnitude still fails.
// Call it right before the timed section so the calibration does not count in the measured time.

/**
 * Duration in ms of `defaultLoop` on an idle machine.
 * Calibration 2026-12-06 on the build machine (4 cores, shared with about 5 other agents, load average 9 to 11, Node 22):
 * four runs of 20 loops gave medians 16.8, 18.5, 11.9 and 16.0 ms, fastest single loop 10.4 ms. The machine was never
 * idle, so 12 ms (the lowest median) is an upper bound of the idle value; a too-high reference only makes the budget
 * more generous at factor 1, never tighter. Timing figures of this kind are `simulated`, not team measurements.
 * Re-measure (median of 20 calls of `defaultLoop`) if `LOOP_ITERATIONS` changes.
 */
export const REFERENCE_MS = 12;
export const MAX_FACTOR = 5;
const SAMPLES = 5;

/** Fixed synchronous CPU work; returns its duration in ms. */
export function defaultLoop(): number {
  const t0 = performance.now();
  let x = 0;
  for (let i = 1; i <= LOOP_ITERATIONS; i++) x = (x + Math.sqrt(i) * Math.sin(i)) % 1000;
  sink = x; // keep the result observable so the loop is not optimised away
  return performance.now() - t0;
}
export const LOOP_ITERATIONS = 500_000;
let sink = 0;
export function _sink(): number {
  return sink;
}

/**
 * Median of five calibrations over the reference, clamped to [1, 5]. `measure` is injectable for tests.
 * Deviation from the design text ("fastest of three"): under heavy oversubscription the fastest of a few
 * short loops is often one that ran inside a single uninterrupted time slice and under-states the load
 * (seen 2026-12-06: factor 1.97 while the 200k import ran 4.8x slower); the median is more representative.
 */
export function loadFactor(measure: () => number = defaultLoop): number {
  const xs: number[] = [];
  for (let i = 0; i < SAMPLES; i++) xs.push(measure());
  xs.sort((a, b) => a - b);
  const f = xs[Math.floor(SAMPLES / 2)] / REFERENCE_MS;
  return Math.min(MAX_FACTOR, Math.max(1, Number.isFinite(f) ? f : MAX_FACTOR));
}

/** `baseMs` scaled by the load factor: base on an idle machine, at most 5 * base. */
export function perfBudgetMs(baseMs: number, measure?: () => number): number {
  return baseMs * loadFactor(measure);
}

/** Text for the assertion message, so a failure shows factor and budget. */
export function budgetNote(baseMs: number, measure?: () => number): string {
  const f = loadFactor(measure);
  return `load factor ${f.toFixed(2)}, budget ${Math.round(baseMs * f)} ms (base ${baseMs} ms)`;
}
