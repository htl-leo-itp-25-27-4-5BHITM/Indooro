## Context

`sim-lab.yaml` has one job `pytest` (Python 3.12, `pytest tools/sim-lab/tests -q`, MODEL.md drift step). Its `paths:` cover `tools/sim-lab/**`, `spatial/vectors/**`, `channel/**`, `recording/schema/**` and two Java files. The planner under `scripts/beacon-planner/` (files: `candidates.py compare_grid.py coverage.py export_*.py fixtures layout.py outputs.py plan.py rule.py selection.py test_*.py`) is a producer for the corpus and a dependency of three test groups in that job (see proposal).

## Goals / Non-goals

Goal: a planner or coverage-rule change runs `sim-lab`. Non-goal: regenerating plans (EP-84), speeding anything up, new jobs.

## Decisions

**D1. Glob `scripts/beacon-planner/**`, not only `plan.py`.** The queue row said `plan.py`. Verified: `plan.py` lines 16-27 import `candidates, layout, outputs, rule, selection`; `selection.py` imports `coverage`; so editing any of them changes the output while a `plan.py`-only filter stays silent. Alternative: list the seven modules. Rejected: a new module would again be missed. The glob also covers `fixtures/vectors.json` (read by `test_coverage_vectors.py`) and the planner's own `test_*.py` (cost: a test-only planner edit runs `sim-lab`; accepted, these edits are rare, 2 commits in 30 days).

**D2. `benchmark.yaml` unchanged.** Its pull_request job chain is `replay-binary` (Swift 6.2 container, `timeout-minutes: 30`) then `pytest tools/sim-lab/tests/bench` and the smoke suite. Adding the planner path would start a Swift build for every planner change. The corpus test it would run (`tests/bench/test_corpus_families.py`) is already part of `sim-lab.yaml`'s `pytest tools/sim-lab/tests`. The `scoring` suite uses the committed `plans/gen-*-planner.csv`, which a planner edit does not change (only a deliberate regeneration with a corpus version bump does, and then `tools/sim-lab/**` triggers the benchmark). Alternative: add it anyway (queue row). Rejected for cost and no new detection.

**D3. Also `coverage-rule.json`.** `rule.py` loads it by default and `families.py` calls the planner with that default; `optimize/candidates.py:27` names it as `DEFAULT_RULE`. A rule change alters every `fam-*` plan. `extra-tests.yaml` lists it already (line 24, 53), `sim-lab.yaml` does not. `reachability-rule.json` is not read by the planner (no match in `scripts/beacon-planner`); left out, see the decision under open question 1.

**D4. A path test, not a doc note.** Precedent: `tests/storegen/test_parity_ci_paths.py` (line-based, no PyYAML). The test derives the two paths from the code constants, so renaming `PLANNER_REL` or `DEFAULT_RULE` without the filter fails. A path is covered if it equals an entry or lies under an entry ending in `/**`.

## Error cases and risks

- Over-triggering by `fixtures/` or `test_*.py` edits: accepted (D1).
- The test depends on the layout of `sim-lab.yaml` (`  push:` / `    paths:`); it fails with a message that names the missing event if the file is restructured.
- Merge conflict with EP-84/EP-94 on the same lines: only path lines; rebase.

## Open questions for the team

1. Decided (review): `reachability-rule.json` stays out. Evidence: `grep -rn reachability-rule tools/sim-lab scripts .github` finds only `tests/storegen/test_drift.py:16` (pins the Python copy of the rules to the file), a comment in `storegen/validate.py:25` and the Java `ReachabilityRule.java:24`; `scripts/beacon-planner` never reads it. It is a real but separate gap (a rule edit does not start the drift guard); it belongs to the storegen/EP-94 area, not to the beacon planner, so adding it would make this requirement mean something else. Found, not fixed: one more path line in `sim-lab.yaml`, a candidate for a later change.
2. Should `benchmark.yaml` get the planner path after all if the Swift build gets cheaper (EP-107)?
