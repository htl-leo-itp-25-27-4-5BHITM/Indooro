## Why

The Positioning Lab suite (`tools/beacon-lab`, Vitest, CI workflow `.github/workflows/beacon-lab.yaml`) is not stable when the machine is busy. The course check of 2026-12-06 (`docs/engineering/routine/COURSE-CHECK.md` section 3) recorded: 714 tests, 3 timeouts under load, 42/42 green alone. A false red costs a rerun and trains the team to ignore red. The cause was verified, not assumed. Measurements below are command output of 2026-12-06 on the planning machine (4 cores, shared with other agents), Node 22, Vitest 3.2.4; all are `simulated` timing figures, not team measurements.

Reproduction: `cd tools/beacon-lab && npm ci && npm test`.

| Run | Result |
|---|---|
| alone, run 1 | 1 failed, 918 passed (919), 60.3 s: `src/integration/review-fixes.test.ts > robustness > warns when the epoch cap truncates a run` hit the default 5000 ms test timeout (machine was shared at that moment) |
| alone, run 2 | 919 passed, 45.3 s |
| two `vitest run` in parallel (start 14:06 UTC) | each: 2 failed, 917 passed |

The suite has grown from 714 to 919 tests since the course check, so the failure set differs; the mechanism is the same. Failures under load, identical in both parallel runs:

1. `src/integration/review-fixes.test.ts` "warns when the epoch cap truncates a run" (line 59): no explicit timeout, so the Vitest default of 5000 ms applies. It computes `MAX_EPOCHS` (500 000) epochs (`stepSec: 0.001`, `src/positioning/epochs.ts` line 5). Alone it takes 2613 ms (Vitest JSON reporter), under load 6130 ms and 7344 ms. Not a hang, a real 2.6 s test with a limit only 1.9 times higher.
2. `src/data/import.test.ts` "parses a large file (200k rows) in reasonable time" (line 218): `expect(dt).toBeLessThan(3000)` is a wall-clock assertion. Alone 1918 ms test duration, under load 3852 ms and 3733 ms measured inside the test. The test timeout (15 000 ms) was fine; the assertion failed.

Further tests with the same two weaknesses, not failing yet but close: `src/positioning/pipeline.test.ts` line 318 (`< 2000`, 943 ms alone, 2171 ms under load in one run, so it passed only by luck), `src/planning/planning.test.ts` line 152 (`< 2000`), `src/positioning/epochs.test.ts` line 86 (`< 500`), `src/data/synthetic.test.ts` line 243 (`< 300`, test duration 1887 ms under load), and `review-fixes.test.ts` line 46 "handles 200k estimates" (1226 ms alone, default 5000 ms). The page tests (`StatisticsPage`, `PlanningPage`, `BeaconDiagnosticsPage`) already carry explicit 20 000 to 40 000 ms timeouts and passed with 8026 ms under load. No shared temp files and no fixed ports were found in `src/**/*.test.ts` (grep for `listen(`, `tmpdir`, fixed paths); the CLI smoke test spawns `tsx` with its own 70 000 ms timeout and passed under load (2205 ms).

## What Changes

- Tests first: a small measurement script lists every test whose duration exceeds 1000 ms alone and has no explicit timeout; the result is checked in as a table in `tools/beacon-lab/docs/TESTING.md`.
- Per-test timeouts, each justified by the measured duration (about 10 times the duration alone, same style as the existing `}, 30000)` tests), for exactly the slow tests without one: the epoch cap test and the 200k estimates test. No global `testTimeout` raise.
- The five wall-clock assertions become load-aware: a new test helper `src/test/perfBudget.ts` scales the budget by a measured CPU load factor (clamped), so the assertion keeps its meaning on an idle machine (factor 1, base limit unchanged) and the maximum slack is bounded at 5 times the base limit (what that still detects per test is tabulated in `design.md` decision 3) but a busy machine does not fail it.
- A regression test for the helper and a documented way to reproduce load (`npm run test:load`, two parallel runs) so the next planner can check the claim.
- Test assertions about behaviour are unchanged. Product code (`src/**` outside tests) is not changed.

## Capabilities

### Modified Capabilities
- `positioning-lab`: ADDED requirement "Lab test suite stays green under parallel machine load" (the capability lives in the unarchived changes `add-positioning-lab`, `extend-positioning-lab-for-benchmarks`, `add-positioning-lab-headless-cli`; same situation as EP-101).

## Impact

- Files: `tools/beacon-lab/src/integration/review-fixes.test.ts`, `src/data/import.test.ts`, `src/positioning/pipeline.test.ts`, `src/planning/planning.test.ts`, `src/positioning/epochs.test.ts`, `src/data/synthetic.test.ts`, new `src/test/perfBudget.ts` and `src/test/perfBudget.test.ts`, `tools/beacon-lab/package.json` (script `test:load`), `tools/beacon-lab/docs/TESTING.md`. About 150 to 300 changed lines. Cloud class 1 (Linux only).
- Dependencies: none (`depends_on: []`). Soft: EP-101 (`evaluate-continuous-truth-in-positioning-lab`) also edits `pipeline.test.ts` and `import.test.ts`; whoever merges second rebases (different hunks). The lane `beaconlab` allows one change in progress at a time.
- Shared gates: CI workflow `Positioning Lab` (`.github/workflows/beacon-lab.yaml`, job `test`, `timeout-minutes: 15`) runs this suite and stays unchanged; its paths include `tools/beacon-lab/**`, so the PR triggers it. `.github/test-inventory.json` (checker `scripts/ci/check_test_inventory.py`, run by `.github/workflows/extra-tests.yaml`) maps test files to suites by path prefix, not by count: entry `beacon-lab-unit` has prefix `tools/beacon-lab/src/` and command `npm test`. The new `src/test/perfBudget.test.ts` falls under that prefix, and `scripts/*.mjs` do not match the test-file patterns, so no inventory edit is expected; the implementer runs the checker (tasks 0.3 and 4.2) to confirm. Not touched: admin-ui bundle budget, contract ledger, Flyway, visual baselines.
- Not in the change: faster product code (the 500 000 epoch computation and the CSV parser are not optimised), the Playwright e2e suite (`tools/beacon-lab/e2e`), Vitest pool or worker settings in CI, retries (`retry` would hide real flakes), other suites (admin-ui, backend).
