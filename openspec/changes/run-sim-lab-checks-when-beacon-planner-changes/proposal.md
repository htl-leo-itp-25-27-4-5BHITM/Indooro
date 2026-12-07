## Why

The committed benchmark corpus and several sim-lab tests are products or consumers of the beacon planner, but a planner change does not start the workflow that runs them. Evidence, verified 2026-12-07:

- `tools/sim-lab/indooro_sim/bench/families.py:39` (`PLANNER_REL = "scripts/beacon-planner/plan.py"`) runs the planner for every store family; `tools/sim-lab/tests/bench/test_corpus_families.py:155` (`test_committed_families_audit_and_verify`, marker `corpus`) regenerates the `fam-*` plans and fails if they differ from the committed ones.
- Other tests in `pytest tools/sim-lab/tests` (the only test step of `sim-lab.yaml`) read the planner: `tests/plan_eval/test_cli.py:198` runs `scripts/beacon-planner/plan.py` as a subprocess and imports its modules (line 175), `tests/plan_eval/test_coverage_vectors.py:12` reads `scripts/beacon-planner/fixtures/vectors.json`, `tests/optimize/test_candidates.py` and `indooro_sim/optimize/candidates.py:24,27` load `scripts/beacon-planner/` and `backend/indooro_server/src/main/resources/readiness/coverage-rule.json`.
- `.github/workflows/sim-lab.yaml` `paths:` (push lines 9-16, pull_request lines 18-25) lists neither `scripts/beacon-planner/**` nor `coverage-rule.json`. `plan.py` is not a self-contained file: it imports `candidates`, `layout`, `outputs`, `rule`, `selection` (and `coverage` through `selection`) from its own folder, and `rule.py` defaults to `coverage-rule.json`. So a change in any of them can break those tests without a run.
- `grep -ln "beacon-planner" .github/workflows/*` finds `plan-eval.yaml` (runs only `tests/plan_eval`), `extra-tests.yaml` (runs the planner's own tests) and `spatial-model.yaml` (`layout.py` only). None runs `tests/bench` or `tests/optimize`; the `corpus` test is red-able only through `sim-lab.yaml`.

Boundary to EP-84 (`add-ci-gates-for-simulated-outputs`, ready): EP-84 adds its own workflow `simulated-outputs.yaml` whose fast job includes `scripts/beacon-planner/plan.py` and regenerates the `gen-a/b/c` plans byte for byte. It does not touch `sim-lab.yaml` ("Do not edit `ci.yaml` or `sim-lab.yaml`", its task 4.1), does not cover the `fam-*` plans (they stay with `test_committed_families_audit_and_verify`, register entry `covered`), `test_cli.py`, `test_coverage_vectors.py` or `test_candidates.py`. This change closes exactly that remaining gap, so it is not a task of EP-84.

- Folded in from EP-148 (`run-drift-guard-when-reachability-rule-changes`, dropped as too small for its own change): `tools/sim-lab/tests/storegen/test_drift.py:16` (`RULE`) pins `MIN_ISOLATED_REGION_CELLS` of `indooro_sim/storegen/validate.py:25` to `backend/indooro_server/src/main/resources/readiness/reachability-rule.json` (line 43), but that file is in no `paths:` list of `sim-lab.yaml`, so a rule edit does not start the drift guard. `grep -rn reachability-rule .github tools backend --include=*.py --include=*.yaml --include=*.java` finds no other workflow test that reads it (the Java `ReachabilityRule.java:24` loads it inside the backend build, which has its own workflow).

## What Changes

- `.github/workflows/sim-lab.yaml`: add `'scripts/beacon-planner/**'`, `'backend/indooro_server/src/main/resources/readiness/coverage-rule.json'` and `'backend/indooro_server/src/main/resources/readiness/reachability-rule.json'` to both `paths:` lists (push on main/master and pull_request). Nothing else in the file.
- New test `tools/sim-lab/tests/test_planner_ci_paths.py` (line-based parsing like `tests/storegen/test_parity_ci_paths.py`, no PyYAML): reads `PLANNER_REL` from `indooro_sim.bench.families` and `DEFAULT_RULE` from `indooro_sim.optimize.candidates`, and asserts that both `paths:` lists of `sim-lab.yaml` cover them, plus the literal `reachability-rule.json` path (checked to exist and to be the file named by `RULE` in `tests/storegen/test_drift.py`), so moving the planner or the rule without the filter fails.
- `benchmark.yaml` is deliberately NOT changed (see design D2).

## Capabilities

### Modified Capabilities

- `beacon-placement-planning`: ADDED requirement "Planner changes run the simulation-lab checks that consume the planner".

## Impact

- Files: `.github/workflows/sim-lab.yaml` (3 lines per list, 6 lines), new `tools/sim-lab/tests/test_planner_ci_paths.py` (about 40 lines). About 45 changed lines. Cloud class 1 (a Linux pytest).
- Dependencies: EP-83 (merged, source of the corpus families); soft EP-84 (separate workflow, no file overlap), EP-94 (also edits path lines of `sim-lab.yaml`, merged; lane `ci` claim as in `backlog.yaml` lanes notes).
- Shared file that can conflict: `.github/workflows/sim-lab.yaml` (only path lines; rebase trivially).
- Actions budget: a run of `sim-lab` (job `pytest`, `timeout-minutes: 15`) is added for each pull request that touches `scripts/beacon-planner/**` or `coverage-rule.json`. `git log --since=7.days --oneline -- scripts/beacon-planner` gives 1 commit (30 days: 2; with `coverage-rule.json` also 2), that is about 1 extra run per week on a pull request, about 2 more per month on pushes to main/master, plus one per further push to such a pull request (concurrency cancels the older run). Those pull requests already run `extra-tests`, `plan-eval` and `spatial-model`. Repository is public, so no minutes cost. No new workflow, no schedule.
- Not in the change: `benchmark.yaml` (Swift build job, see D2), `plan-eval.yaml`, regeneration of `gen-*` plans (EP-84), any planner or corpus change, widening to `spatial/**` (`plan.py` does not import it; `spatial-model.yaml` already watches `layout.py`).
