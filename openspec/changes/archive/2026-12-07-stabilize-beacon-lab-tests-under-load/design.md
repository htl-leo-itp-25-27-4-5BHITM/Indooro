## Context

Two mechanisms cause the red runs (evidence in `proposal.md`):

A. A real but slow test relies on the Vitest default test timeout (5000 ms). Alone it uses about half of it; a 2 to 3 times slower CPU, which a shared runner or a second parallel run gives, exceeds it.

B. Tests assert on wall-clock time (`performance.now()` or `Date.now()` difference below a constant). Their comments already say "order-of-magnitude check" and "parallel test load varies" (`pipeline.test.ts` line 302), so the intent is a regression guard, not a hard real-time limit. The constants have no load margin.

Vitest runs test files in parallel workers (default: one per core), so a 4-core machine already runs about 3 to 4 files at once and any second process doubles the load.

## Goals / Non-Goals

Goals: the suite is green when a second copy of itself runs on the same machine; slow tests are named and carry reasoned timeouts; wall-clock guards keep detecting an order-of-magnitude regression.

Non-Goals: speeding up the code, changing worker counts, changing what the tests assert about behaviour, changing the `testTimeout` default for all tests.

## Decisions

1. **Per-test timeout instead of a global one.** The existing suite already does it (`}, 30000)` in `StatisticsPage.test.tsx`, `PlanningPage.test.tsx`, `diagnostics.test.ts`). Rule written into `TESTING.md`: timeout = about 10 times the duration alone, rounded; a test over 1000 ms alone without a timeout is a defect. Epoch cap test: 2613 ms alone, so 30 000 ms. 200k estimates test: 1226 ms alone, so 15 000 ms (same as the 200k CSV test). Alternative rejected: global `testTimeout: 30000` in `vite.config.ts`; it would also hide a real hang for 30 s in the other 900 tests.
2. **Alternative for the epoch cap test: make the cap injectable** (`buildEpochs(..., maxEpochs)`), so the test needs 5 epochs and runs in milliseconds. Not chosen: it adds production API only for a test and the test's purpose is the real cap 500 000. Listed as an open question.
3. **Load-aware budget helper `src/test/perfBudget.ts`.** `loadFactor()` runs a fixed synchronous CPU loop (about 20 ms alone) three times, takes the fastest, and returns `clamp(measured / REFERENCE_MS, 1, 5)`. `perfBudgetMs(baseMs)` returns `baseMs * loadFactor()`. A test calls it right before the timed section and asserts `dt < perfBudgetMs(3000)`. `REFERENCE_MS` is measured by the implementer alone on an idle machine (task 2.1) and written as a constant with the date. The clamp at 5 bounds the slack: the budget never exceeds 5 times the base limit. Honest statement of what is still detected (alone durations measured 2026-12-06 on the shared planning machine, `simulated` timing; the implementer re-measures in task 2.1): on an idle machine (factor 1) a test fails when it needs more than its base limit, i.e. a slowdown above base/alone (import 3000/1918 = 1.6x, pipeline 2000/943 to 1453 = 1.4 to 2.1x, planning 2000/495 = 4x, epochs 500/280 = 1.8x, synthetic 300/about 250 = 1.2x); at the maximum factor 5 a test fails only above 5*base/alone (import 7.8x, pipeline 6.9 to 10.6x, planning 20x, epochs 8.9x, synthetic about 6x). So an order-of-magnitude regression is caught on an idle machine and on CI, and not guaranteed under maximum load; the clamp is what keeps it from becoming never. The base numbers stay; where alone duration is already above 70 percent of the base (synthetic.test.ts line 243, pipeline.test.ts line 318 on a slow machine) the implementer may raise the base once, to about 3 times the alone duration, and writes old base, new base and alone duration into `TESTING.md` (a reviewed number, not a silent one). Alternatives: raise the constants (rejected: arbitrary, still flaky at the next load level); `vitest --retry` (rejected: hides real flakes, retries cost time); assert scaling ratios (time for 2n versus n; rejected: noisy for ms-sized work); delete the timing tests (rejected: they guard the `Math.max` spread and O(n^2) regressions named in `review-fixes.test.ts`).
4. **Load reproduction as a script**, not a CI job: `npm run test:load` starts two `vitest run` processes at once and fails if either fails (`scripts` entry in `package.json`, a three-line Node script `scripts/test-load.mjs`). CI keeps its single run.
5. **Tests are changed before the helper is used** (tests first): task group 1 writes the failing-under-load evidence, group 2 the helper with its own tests.

## Error cases and risks

- Calibration under sustained heavy load gives a factor above 5: then the budget is capped and the test may still fail; this is the intended behaviour (machine too busy for a meaningful measurement). The failure message prints the factor and the budget.
- The factor is measured per test, not per file, so a short load spike during calibration but not during the run only makes the budget more generous.
- The inventory gate (`.github/test-inventory.json`) is prefix-based and has no counts; the new test file is covered by the existing `tools/beacon-lab/src/` prefix. Task 4.2 runs `python3 -I scripts/ci/check_test_inventory.py` to confirm.
- The calibration loop (about 20 ms) is a proxy: it can miss a load spike that starts after it. The budget is then too tight and the test fails; the message prints factor and budget so the failure is diagnosable, and `test:load` three times in a row (task 5.2) is the acceptance evidence. Retries stay out.
- The audit script `test:slow` finds timeouts by reading the test source (a trailing numeric argument or `{ timeout }`); it is a static check and cannot see a timeout set by `vi.setConfig`. The spec says "longer than 1000 ms when run alone" while a full run measures wall-clock time under whatever load the machine has (about 100 ms tests exceed 1000 ms on a loaded shared machine, so the first version never exited 0 there). The audit therefore treats a measured duration over the threshold as a candidate only, re-runs each candidate alone and divides its duration by the load factor of decision 3 (clamped 1 to 5, the larger of the factor before and after the re-run); only a test still over the threshold is reported. No spec change: this implements "alone" as an estimate. The suite uses none; the script header states the limit.
- Risk of a reviewer reading the helper as "raising limits": the proposal states the base numbers stay and the factor is 1 on an idle machine.

## Migration

None. Test-only change.

## Open questions for the team

1. Should the epoch cap become injectable (decision 2) to turn a 2.6 s test into a millisecond test? Needs a product API decision for `buildEpochs`.
2. Should CI use `--maxWorkers=2`? Not needed now (the CI job has not been red), so left out; revisit if the CI job turns red.
