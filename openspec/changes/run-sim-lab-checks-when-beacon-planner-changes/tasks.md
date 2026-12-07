## 0. Preconditions

- [ ] 0.1 Re-verify the start state: `grep -n "beacon-planner\|coverage-rule" .github/workflows/sim-lab.yaml` finds nothing; `grep -n "PLANNER_REL =" tools/sim-lab/indooro_sim/bench/families.py` and `grep -n "DEFAULT_RULE =" tools/sim-lab/indooro_sim/optimize/candidates.py` show the two constants. If `sim-lab.yaml` changed (EP-84 must not edit it), adapt the line positions only.
- [ ] 0.2 Record the Actions estimate in the PR: `git log --since=7.days --oneline -- scripts/beacon-planner backend/indooro_server/src/main/resources/readiness/coverage-rule.json backend/indooro_server/src/main/resources/readiness/reachability-rule.json | wc -l`.

## 1. Test first

- [ ] 1.1 Create `tools/sim-lab/tests/test_planner_ci_paths.py` (line-based parser as in `tests/storegen/test_parity_ci_paths.py`, no PyYAML; reuse its `_block_paths` idea, copy the 20 lines, do not import from another test module; import `REPO_ROOT` with `from conftest import REPO_ROOT` as the other top-level tests do, e.g. `tests/test_channel_vectors.py:17`, because `tests/` has no `__init__.py`; the relative `.conftest` import of `storegen/` does not work there): `covered(path, entries)` is true for an exact entry or an entry ending in `/**` that is a prefix. Tests: (a) for `push` and `pull_request`, `PLANNER_REL` (from `indooro_sim.bench.families`), `scripts/beacon-planner/selection.py` and the repo-relative `DEFAULT_RULE` (from `indooro_sim.optimize.candidates`, via `relative_to(REPO_ROOT)`) and the literal `backend/indooro_server/src/main/resources/readiness/reachability-rule.json` (test also asserts that file exists and that `tests/storegen/test_drift.py` text contains `readiness/reachability-rule.json`, so the entry cannot go stale) are covered; (b) negative control: `covered` on a text without the entry reports the path (scenario "Filter removed").
- [ ] 1.2 `cd tools/sim-lab && pytest tests/test_planner_ci_paths.py -q` is red on the current workflow (quote the failure).

## 2. Workflow

- [ ] 2.1 `.github/workflows/sim-lab.yaml`: add `- 'scripts/beacon-planner/**'` and `- 'backend/indooro_server/src/main/resources/readiness/coverage-rule.json'` and `- 'backend/indooro_server/src/main/resources/readiness/reachability-rule.json'` to the `push` and the `pull_request` `paths:` lists (before the `.github/workflows/sim-lab.yaml` line). Nothing else. Do not touch `benchmark.yaml`.

## 3. Verification

- [ ] 3.1 `pip install -c tools/sim-lab/constraints.txt -e "tools/sim-lab[dev]"` then `pytest tools/sim-lab/tests/test_planner_ci_paths.py -q` green; `pytest tools/sim-lab/tests -q` green and unchanged otherwise.
- [ ] 3.2 `python3 -I scripts/ci/check_test_inventory.py` and `python3 -I -m unittest discover -s scripts/ci` OK (the new test file lies under the registered prefix `tools/sim-lab/tests/`).
- [ ] 3.3 In the PR: the workflow `sim-lab` starts on this pull request (the file itself is in its filter); a pull request that only edits a comment in `scripts/beacon-planner/selection.py` would start it too (reasoned from the filter; do not push a no-op edit unless the team asks).
- [ ] 3.4 `npx -y @fission-ai/openspec@1.3.1 validate --all --strict` passes. PR text: the Actions estimate of 0.2, "Found, not fixed" and the open questions of design.md.
