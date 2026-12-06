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
3. **Load-aware budget helper `src/test/perfBudget.ts`.** `loadFactor()` runs a fixed synchronous CPU loop (about 20 ms alone) three times, takes the fastest, and returns `clamp(measured / REFERENCE_MS, 1, 5)`. `perfBudgetMs(baseMs)` returns `baseMs * loadFactor()`. A test calls it right before the timed section and asserts `dt < perfBudgetMs(3000)`. `REFERENCE_MS` is measured by the implementer alone on an idle machine (task 2.1) and written as a constant with the date. The clamp at 5 keeps a real regression of one order of magnitude visible: a 10-fold slowdown fails even at the maximum factor. Alternatives: raise the constants (rejected: arbitrary, still flaky at the next load level); `vitest --retry` (rejected: hides real flakes, retries cost time); assert scaling ratios (time for 2n versus n; rejected: noisy for ms-sized work); delete the timing tests (rejected: they guard the `Math.max` spread and O(n^2) regressions named in `review-fixes.test.ts`).
4. **Load reproduction as a script**, not a CI job: `npm run test:load` starts two `vitest run` processes at once and fails if either fails (`scripts` entry in `package.json`, a three-line Node script `scripts/test-load.mjs`). CI keeps its single run.
5. **Tests are changed before the helper is used** (tests first): task group 1 writes the failing-under-load evidence, group 2 the helper with its own tests.

## Error cases and risks

- Calibration under sustained heavy load gives a factor above 5: then the budget is capped and the test may still fail; this is the intended behaviour (machine too busy for a meaningful measurement). The failure message prints the factor and the budget.
- The factor is measured per test, not per file, so a short load spike during calibration but not during the run only makes the budget more generous.
- The inventory gate (`.github/test-inventory.json`) may need a count update; checked in task 4.3.
- Risk of a reviewer reading the helper as "raising limits": the proposal states the base numbers stay and the factor is 1 on an idle machine.

## Migration

None. Test-only change.

## Open questions for the team

1. Should the epoch cap become injectable (decision 2) to turn a 2.6 s test into a millisecond test? Needs a product API decision for `buildEpochs`.
2. Should CI use `--maxWorkers=2`? Not needed now (the CI job has not been red), so left out; revisit if the CI job turns red.
