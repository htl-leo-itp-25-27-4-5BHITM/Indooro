## 0. Preconditions

- [x] 0.1 Confirm the merged state: `git log --oneline origin/eng/integration | grep -E "EP-62|EP-83|EP-59|EP-25"` shows the merges, and `ls tools/sim-lab/indooro_sim/htmlreport tools/sim-lab/benchmark/corpus/families 2>&1 | head` shows the EP-62 and EP-83 files (EP-61 was dropped: nothing to wait for). If one is missing, stop and report.
- [x] 0.2 Confirm no open change edits the same files: `grep -rln "scripts/ci/check_simulated_outputs\|generated-outputs.json\|simulated-outputs.yaml" openspec/changes docs/engineering/backlog.yaml` (only this change); and lane `ci`: no other `ci` change is `in-progress` in `docs/engineering/backlog.yaml` (EP-94 group 4 and EP-119 edit other workflow files; wait if one is in progress).
- [x] 0.3 Create a pinned venv and record the start state in the PR: `python3.12 -m venv .venv && .venv/bin/pip install -c tools/sim-lab/constraints.txt -e "tools/sim-lab[dev,experiments]"`; then `.venv/bin/python tools/sim-lab/experiments/sprint_beacon_signal.py --out "$TMPDIR/r1"` (about 11 minutes) and quote that `sprint_simulation_results.json` differs from the committed file at `params.p1m_dbm` (-66.0 against -65.0).

## 1. Measure before building (record every number in the PR)

- [x] 1.1 With the python3.12 venv of 0.3 (CI uses 3.12; the planning measurements were made with 3.13), run the research script twice into two directories and compare: `cmp r1/sprint_simulation_results.json r2/sprint_simulation_results.json` and `cmp` each of the five PNGs. Record equal or different.
- [x] 1.2 Time the corpus commands: the three `simlab layoutgen` lines of `tools/sim-lab/benchmark/corpus/README.md` and `python3 -I scripts/beacon-planner/plan.py <layout> --out <dir>` for gen-a, gen-b, gen-c; compare each result byte for byte with the committed files (`cmp`). Record seconds and result.
- [x] 1.3 Run `simlab benchmark corpus verify-families` (expect "store families reproduce byte for byte", about 40 s) to confirm that family regeneration needs no new gate.
- [x] 1.4 Decide the PNG compare mode by the rule in design D4 item 4 using 1.1; write the decision and the numbers into the PR under "Deviations from spec/design" if it differs from `png`.

## 2. Tests first (checker and register)

- [x] 2.1 Create `scripts/ci/fixtures/simulated-outputs/gen.py` (stdlib, writes `{out}/a.json` with a fixed dict and `{out}/b.txt`) and `scripts/ci/test_check_simulated_outputs.py` (`unittest`, run by `unittest discover -s scripts/ci`, already in `.github/test-inventory.json`). Tests build a fake repository in a temporary directory with a fake register that uses the fixture generator. Expect all to fail (no checker yet).
- [x] 2.2 Tests for scenario "Unchanged repository": exit 0, every output reported equal.
- [x] 2.3 Mutation test for scenario "Edited committed output": copy the committed fake output, flip one character, expect exit 1 and the output to contain `DIFF`, the entry id, the path and the regeneration command.
- [x] 2.4 Tests for "Work tree untouched" (`git status --porcelain` of the fake repository is empty after a failing run), "JSON difference names the path" (`params.p1m_dbm` -66.0 against -65.0 in the message), "Label preserved", and the `png` mode with two tiny PNGs written by the test (skip with a message when numpy or matplotlib is missing, never silently pass).
- [x] 2.5 Tests for the register rules: unclaimed file under a root gives exit 3; `excluded` reason shorter than 20 characters gives exit 2; renamed `coveredBy` test gives exit 2; `floatTolerance` without `toleranceReason` gives exit 2; duplicate claim of one file gives exit 2.
- [x] 2.6 Test for "Unpinned numpy": run the checker with an environment hook (`--constraints <file>` pointing at a file that pins a different numpy) and expect exit 2, the text `environment not pinned: numpy`, and no output comparison.
- [x] 2.7 Tests for the workflow (`scenario "Path filter covers the register"` and "CI never regenerates in place"): parse `.github/workflows/simulated-outputs.yaml` with a small line parser (no new dependency), assert the `paths:` list covers every `pr` input and output of the real register including `scripts/beacon-planner/plan.py`, assert `timeout-minutes` values (at most 10 and at most 25), and assert the file does not contain `--regenerate`. Expect failure until group 4.
- [x] 2.8 Test on the real register: top-level keys of the committed `sprint_simulation_results.json` (not a regenerated one) are exactly the eight listed in the spec and contain no timestamp or absolute path (scenario "Output without wall-clock content"); every `covered` entry's test exists. Expect failure until group 3.

- [x] 2.9 Test for scenario "Parameters match the registry" in `tools/sim-lab/tests/test_research_results_current.py`: `json.load` the committed `sprint_simulation_results.json`, compare `params` with `SignalParams().__dict__` (every key and value). It fails until task 6.2; mark it `@pytest.mark.xfail(strict=True, reason="stale until task 6.2")` in the same commit and remove the marker in 6.2 (strict, so a refresh without removing the marker fails). Also in 6.2: assert `label` unchanged.

## 3. Register and checker

- [x] 3.1 Create `tools/sim-lab/generated-outputs.json` with the entries of design.md (research-sim `slow`; corpus-layouts and corpus-plans `pr`; corpus-families, storegen-fixtures, html-report-sample, docs-generated, plan-eval-goldens, channel-profile, spatial-vectors, planner-vectors, baseline `covered` with the exact test ids named in the proposal; research-uji, studies, ep17-samples `excluded` with reasons), the `roots` and `ignore` lists. Measured runtimes from group 1.
- [x] 3.2 Create `scripts/ci/check_simulated_outputs.py` (standard library; numpy and matplotlib imported lazily for `png`): `--tier`, `--list`, `--check-register`, `--regenerate <id>`, `--constraints`, exit codes 0, 1, 2, 3, temporary output directory, argv commands without a shell, first-difference reporting for `bytes` (offset and line), `json` (path and both values) and `png` (first differing pixel), version check against `constraints.txt` (D4.1).
- [x] 3.3 Run `python3 -I -m unittest discover -s scripts/ci -p 'test_check_simulated_outputs.py'`; groups 2.1 to 2.6 and 2.8 pass (2.9 stays xfail until 6.2) (2.7 waits for group 4).
- [x] 3.4 Run `.venv/bin/python scripts/ci/check_simulated_outputs.py --tier pr` and `--check-register` on the real repository: exit 0 and 0 (the `slow` tier is expected to exit 1 until group 6).

## 4. Workflow

- [x] 4.1 Create `.github/workflows/simulated-outputs.yaml` following `sim-lab.yaml` style (`permissions: contents: read`, concurrency, `ubuntu-24.04`, `actions/setup-python@v5` with 3.12, `pip install -c tools/sim-lab/constraints.txt -e "tools/sim-lab[dev,experiments]"`): job `fast` (tier `pr`, plus `--check-register`, `timeout-minutes: 10`) with the `paths:` taken from the register; job `slow` (tier `slow`, `timeout-minutes: 25`, `fetch-depth: 0`, first step decides from `git diff --name-only` and the label whether to run, `schedule` cron `47 2 * * *`, `workflow_dispatch`, `types: [opened, synchronize, reopened, labeled]`); both upload the regenerated files as an artefact on failure (`if: failure()`). Do not edit `ci.yaml` or `sim-lab.yaml`.
- [x] 4.2 Run `python3 -I -m unittest discover -s scripts/ci -p 'test_check_simulated_outputs.py'` (2.7 now passes) and `python3 -I scripts/ci/check_test_inventory.py` (no violation).
- [x] 4.3 Pin note: `uses:` versions as in `sim-lab.yaml`; no new action, no new dependency.

## 5. Documentation

- [x] 5.1 `tools/sim-lab/README.md`: one paragraph "Generated outputs and the regeneration gate" with the register path, the two tiers, the command to reproduce a failure locally and the sentence that every output is simulated.
- [x] 5.2 `docs/engineering/research/beacon-signal/RESULTS.md`: header gets "Regenerated <date> in CI (workflow `simulated-outputs`), pinned environment, simulated; no value measured by the team" (set the date in task 6.2).

## 6. Refresh of the stale research outputs and CI proof

- [ ] 6.1 Push the branch, open the draft PR, dispatch or label the slow job once with the committed (stale) files: expect it to fail with `params.p1m_dbm` in the log and the regenerated files in the artefact. Link the run in the PR (this is the "stale results are detected" proof).
- [ ] 6.2 Remove the xfail marker of 2.9. Commit the six regenerated files taken from that artefact (JSON and five PNGs) in a separate commit `chore(research): regenerate simulated beacon-signal results`; re-read section 2 of `RESULTS.md` against the new JSON and correct every changed number (list old and new values in the PR); add the date note from 5.2. Do not edit `SPRINT-BEACON-RESULTS.md`. `(Mensch: decide whether the delivered sprint report is updated, open question 1)`.
- [ ] 6.3 Run the slow job twice more (dispatch) and record: green both times, runtime of each, and whether JSON and PNG compared equal on the runner. If a PNG or float differs between runner runs, apply design D4 items 3 and 4 (exclude the five figures with the reason, keep the JSON) and say so in the PR.
- [ ] 6.4 Mutation proof in CI: on the branch, change one digit in `tools/sim-lab/benchmark/corpus/layouts/gen-a.json`, push, and quote the failing run of job `fast` (`DIFF corpus-layouts`, path, regeneration command); revert in the next commit and quote the green run. Do the same for one digit of `sprint_simulation_results.json` with the slow job (changed from a PNG byte of `sim_walk_map.png`: the figures are excluded, see 1.4 and 6.3).
- [ ] 6.5 Planner path gap proof: a no-op comment edit of `scripts/beacon-planner/plan.py` on the branch starts job `fast`; revert it.

## 7. Final verification

- [ ] 7.1 `python3 -I -m unittest discover -s scripts/ci` OK; `python3 -I scripts/ci/check_test_inventory.py` OK; `.venv/bin/pytest tools/sim-lab/tests -q` OK (no simulator code changed, must be unchanged).
- [ ] 7.2 `.venv/bin/python scripts/ci/check_simulated_outputs.py --tier all` exits 0 after 6.2 (about 12 minutes), and `--check-register` exits 0.
- [ ] 7.3 `npx -y @fission-ai/openspec@1.3.1 validate add-ci-gates-for-simulated-outputs --strict` and `validate --all --strict` pass.
- [ ] 7.4 CI of the PR is green: workflow `simulated-outputs` (both jobs), `sim-lab`, `docs-check`, `ci.yaml` suites; links in the PR "Verification". PR lists: the measured runtimes, the PNG decision, the register entries by tier, "Found, not fixed" (anything else stale), and the open questions of design.md.
