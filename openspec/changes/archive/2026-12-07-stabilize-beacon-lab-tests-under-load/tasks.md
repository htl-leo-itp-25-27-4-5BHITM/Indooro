## 0. Preconditions

- [x] 0.1 Confirm the state: `cd tools/beacon-lab && npm ci --no-audit --no-fund && npm test` (expect about 919 tests; record count and duration in the PR). Check lane order: `grep -n "in-progress" docs/engineering/backlog.yaml | grep "lane: beaconlab"`; another beaconlab change in progress: wait or rebase (EP-101 touches `pipeline.test.ts`, `import.test.ts`).
- [x] 0.2 Reproduce under load and quote the output in the PR: run two `npx vitest run --reporter=json --outputFile=/tmp/l1.json` and `/tmp/l2.json` at the same time; list failures. Expected on a 4-core machine: the epoch cap test (default 5000 ms timeout) and the 200k CSV test (`< 3000`). If nothing fails, record that and still do groups 1 to 3 only for tests over 1000 ms alone.
- [x] 0.3 Read `.github/test-inventory.json` entry `beacon-lab-unit` (prefix `tools/beacon-lab/src/`, no counts) and run `python3 -I scripts/ci/check_test_inventory.py` now as baseline (exit 0 expected); checker is `scripts/ci/check_test_inventory.py`, run in CI by `.github/workflows/extra-tests.yaml`.
- [x] 0.4 Create branch `eng/stabilize-beacon-lab-tests-under-load` from `eng/integration`.

## 1. Evidence and audit tooling first

- [x] 1.1 Add `tools/beacon-lab/scripts/slow-tests.mjs`: runs `vitest run --reporter=json`, then lists every test with duration over 1000 ms whose source file does not give it an explicit timeout (a `, <number>)` last argument of `it(`/`test(` or `{ timeout: ... }`); prints name, file, duration; exit 1 if any. Add `"test:slow": "node scripts/slow-tests.mjs"` to `package.json`.
- [x] 1.2 Add `tools/beacon-lab/scripts/test-load.mjs`: spawns two `npx vitest run` processes at once, waits for both, exits non-zero if either fails; add `"test:load": "node scripts/test-load.mjs"`.
- [x] 1.3 Run `npm run test:slow` now; expected to list the epoch cap test and the 200k estimates test. Quote the output (it is the failing test of this change).

## 2. Load-aware budget helper

- [x] 2.1 Write `tools/beacon-lab/src/test/perfBudget.test.ts` first (fails until 2.2): idle returns the base; factor 3 returns 3 times the base; factor 20 and factor 100 are clamped to 5; a calibration below the reference returns the base; a duration of ten times the alone duration of the 200k CSV test (19 000 ms) is not below `perfBudgetMs(3000)` at factor 1 and not below it at factor 5 either (15 000); takes the injected calibration function so the test needs no real timing.
- [x] 2.2 Write `tools/beacon-lab/src/test/perfBudget.ts`: `loadFactor(measure = defaultLoop)`, `perfBudgetMs(baseMs, measure?)`, constant `REFERENCE_MS` measured alone on an idle machine (run the loop 20 times, take the median; comment with date and machine). Message helper `budgetNote()` returning `factor` and `budget` for the assertion message.
- [x] 2.3 Run `npm test -- perfBudget` until green.

## 3. Fix the affected tests (assertions unchanged)

- [x] 3.1 `src/integration/review-fixes.test.ts` "warns when the epoch cap truncates a run" (line 59): add `, 30_000` as test timeout, comment: 2.6 s alone on 2026-12-06, 500 000 epochs.
- [x] 3.2 Same file "computeErrorMetrics handles 200k estimates" (line 46): add `, 15_000`.
- [x] 3.3 `src/data/import.test.ts` line 228: `expect(dt).toBeLessThan(perfBudgetMs(3000))`; `src/positioning/pipeline.test.ts` line 318: `perfBudgetMs(2000)`; `src/planning/planning.test.ts` line 152: `perfBudgetMs(2000)`; `src/positioning/epochs.test.ts` line 86: `perfBudgetMs(500)`; `src/data/synthetic.test.ts` line 243: `perfBudgetMs(300)`. Keep the base numbers unless the alone duration measured in 0.1/1.3 is above 70 percent of the base (expected for `synthetic.test.ts` line 243 and possibly `pipeline.test.ts` line 318): then raise that base once to about 3 times the alone duration and record old base, new base, alone duration in `TESTING.md` (task 4.1). Do not touch any other assertion in these tests.
- [x] 3.4 Re-run `npm run test:slow` (exit 0 expected) and the full `npm test` alone.

## 4. Documentation and gates

- [x] 4.1 `tools/beacon-lab/docs/TESTING.md`: section "Tests under load": the two mechanisms, the rule (timeout about 10 times duration alone), `test:slow`, `test:load`, `perfBudgetMs`, with the measured table of this change labelled `simulated` timing figures.
- [x] 4.2 Run `python3 -I scripts/ci/check_test_inventory.py` and `python3 -I scripts/ci/test_check_test_inventory.py` again (exit 0 expected, no inventory edit: prefix-based, no counts). Edit `.github/test-inventory.json` only if the checker reports a violation.
- [x] 4.3 In `TESTING.md` add the table "what each wall-clock guard still detects" (base, alone duration, idle detection ratio base/alone, max-load ratio 5*base/alone) from the numbers of task 3.3.
- [x] 4.4 Check that the workflow `.github/workflows/beacon-lab.yaml` needs no edit (it runs `npm test` once).

## 5. Verification

- [x] 5.1 `cd tools/beacon-lab && npm run typecheck && npm test` green alone.
- [x] 5.2 `npm run test:load` green three times in a row; quote output in the PR.
- [x] 5.3 `npm run test:slow` exit 0.
- [x] 5.4 `npx -y @fission-ai/openspec@1.3.1 validate --all --strict` passes.
- [x] 5.5 PR to `eng/integration`; wait for the workflow `Positioning Lab` to be green. _Positioning Lab green on a2b8da21 (PR #423: lab, test, e2e)._
