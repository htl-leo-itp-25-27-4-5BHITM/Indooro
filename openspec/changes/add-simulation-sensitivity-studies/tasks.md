## 0. Preconditions

- [x] 0.1 Confirm `add-simulation-lab-core` (EP-08) is merged: `pip install -c tools/sim-lab/constraints.txt -e "tools/sim-lab[dev]" && simlab describe scenarios --format json` lists the 13 catalogue scenarios including `standing`, `straight`, `aisle-change`, `pause`; `simlab describe params --format json` contains `p1m_dbm`, `adv_interval_s`, `sigma_shadow_db`, `sigma_fast_db`; `ls tools/sim-lab/scenarios/worlds` lists `nominal`, `pessimistic`, `optimistic`.
- [x] 0.2 Confirm `add-positioning-benchmark-harness` (EP-09) is merged: `ls tools/sim-lab/indooro_sim/bench tools/sim-lab/benchmark` shows `runner.py`, `replay_adapter.py`, `metrics.py`, `stats.py`, `corpus.py`, `corpus.json`, `estimator-defaults.json`, and `tools/sim-lab/tests/bench/stub_replay.py` exists. Write the exact function names and signatures used by tasks 2 to 4 (`compute_run_metrics`, bootstrap, `strip_for_estimator`, corpus hash, epoch grid) into the PR description and adapt `design.md` D5 to D7 where they differ.
- [x] 0.3 Confirm seeds: `grep -n '"seeds"' tools/sim-lab/benchmark/corpus.json` shows none in 2001 to 2999. If EP-09 changed the seed ranges, adapt the reserved range in `design.md` D3 and the spec before coding.
- [x] 0.4 `unify-ble-channel-model` (EP-25) is merged: re-read `channel/README.md` (term and parameter names, `SignalParams` snake case names are kept); adjust `factors.py` targets only.
- [x] 0.5 Record the starting state: `git log -1 --format=%H`, `ls tools/sim-lab/indooro_sim/sensitivity tools/sim-lab/studies 2>&1` (expected: absent), `python3 --version`, `pytest tools/sim-lab/tests -q` result.
- [x] 0.6 Create branch `eng/add-simulation-sensitivity-studies`; run `npx -y @fission-ai/openspec@1.3.1 validate add-simulation-sensitivity-studies --strict`.

## 1. Study format and factor registry (tests first)

- [x] 1.1 Write `tools/sim-lab/tests/sensitivity/test_factors.py`: mapping of each factor to scenario overrides (including TX power `follows` and `stale`, density to grid spacing), valid ranges, and the registry check that every `registryRef` exists in `simlab describe params --format json`. Expect failure until 1.3.
- [x] 1.2 Write `tools/sim-lab/studies/schema/indooro-sensitivity-study-1.schema.json` and samples in `tools/sim-lab/studies/schema/samples/valid/` (OAT study, pair grid study) and `.../invalid/` (unknown key, unknown factor, two levels only, ten levels, unsorted levels, base level missing, three-factor grid, seed 5, seed 3000, no seeds); `tests/sensitivity/test_study_schema.py` validates every sample with `jsonschema`.
- [x] 1.3 Implement `indooro_sim/sensitivity/factors.py` (D2) and `indooro_sim/sensitivity/study.py` (load, validate beyond the schema, collect all violations, hash of canonical JSON); make 1.1 and 1.2 pass.
- [x] 1.4 Test `tests/sensitivity/test_study_validation.py` for the three scenarios of the requirement "A study file defines the sweep and is validated before any run" and for the seed-range scenario.

## 2. Design expansion and radio metrics

- [x] 2.1 Write `tests/sensitivity/test_design.py`: OAT expansion with shared base point (3 factors x 5 levels x 2 seeds x 1 layout x 1 scenario = 26 recordings), pair grid expansion, deterministic order, budget check with `--max-runs`.
- [x] 2.2 Implement `indooro_sim/sensitivity/design.py` (D4) until 2.1 passes.
- [x] 2.3 Write hand-made recordings under `tests/sensitivity/fixtures/` (three beacons in epochs 6 to 10, one in 11 to 15; a silent one) and `tests/sensitivity/test_radio_metrics.py` with the expected `heardMedian`, `heard3Share`, `heardZeroShare` for warm-up 5 s and freshness 2.0 s.
- [x] 2.4 Implement `indooro_sim/sensitivity/radio_metrics.py` (D5) using the epoch grid function of EP-09 (do not re-implement it); make 2.3 pass.

## 3. Runner and aggregation

- [x] 3.1 Write `tests/sensitivity/test_runner.py` with the EP-09 stub replay binary: blind input (stub saw zero `truth` lines), failed recording gives exit 3 naming factor, level, layout, scenario, seed and strategy, `--no-replay` produces radio metrics only, missing binary without `--no-replay` gives exit 2, recording with origin other than `simulated` is refused.
- [x] 3.2 Implement `indooro_sim/sensitivity/runner.py`: scenario construction per point (factor overrides applied to the base scenario copy, never to the catalogue file), recording generation into `$SIMLAB_WORK`, blind replay through the EP-09 adapter, metrics, process pool with sorted output (D9).
- [x] 3.3 Write `tests/sensitivity/test_aggregate.py`: per-level statistics, bootstrap reproducibility with `bootstrapSeed`, paired differences, independent bootstrap for `beaconSpacingM`, `exploratory` for n < 10, `rangeEffect`, `monotone` classes (increasing, decreasing, non-monotone, flat), ranking with ranges, the three scenarios of the aggregation requirement.
- [x] 3.4 Implement `indooro_sim/sensitivity/aggregate.py` (D6) until 3.3 passes.
- [x] 3.5 Write `studies/schema/indooro-sensitivity-result-1.schema.json` with a valid sample produced by the stub run and invalid samples (missing label, origin `measured`, missing `layoutCount`); `tests/sensitivity/test_result_schema.py`.

## 4. CLI, report, labels, isolation

- [x] 4.1 Add the group `simlab sensitivity list|validate|run|report` in `indooro_sim/cli.py` with the exit codes of D1 (new subcommand group only; do not touch `generate` or `benchmark`). Test: `--help` output, exit codes 0, 2, 3, `list` shows the committed studies.
- [x] 4.2 Write `tests/sensitivity/test_report.py`: banner with label and local-response sentence, single-layout sentence, evidence class per varied parameter, ranking table with ranges, four aisle shares together, no words "recommend" or "verdict" outside the fixed exclusion sentence, CSV first line is the label comment.
- [x] 4.3 Implement `indooro_sim/sensitivity/report.py` (D7) and the `levels.csv` writer until 4.2 passes; the report text is English like the other documents under `tools/sim-lab/docs`.
- [x] 4.4 Write `tests/sensitivity/test_isolation.py`: no import of `bench.regression` or `bench.baseline` in `indooro_sim/sensitivity/` (AST scan), run with a read-only `benchmark/baseline.json`, `simlab benchmark check` rejects a study result with exit 2, determinism across `--jobs 1` and `--jobs 4`.
- [x] 4.5 Add the informational estimator-default note (D7) reading `benchmark/estimator-defaults.json`; test with a fixture where a level equals the default and one where none does.

## 5. Committed studies and model self-checks

- [x] 5.1 Write `tools/sim-lab/studies/{density,tx-power,adv-interval,noise,overview,density-x-txpower}.json` with layouts `builtin:demo-supermarket` and `builtin:testroom`, scenarios `standing`, `straight`, `aisle-change`, `pause`, base world `nominal`, 10 seeds from 2001, strategy list from the EP-09 corpus default, levels inside the registry `low` and `high` of EP-08; base levels equal to the nominal world. Validate all with `simlab sensitivity validate`.
- [x] 5.2 Write `tests/sensitivity/test_model_plausibility.py` (no Swift): on `demo-supermarket`, 5 seeds, scenario `straight`, `heard3Share` is non-increasing as `beaconSpacingM` grows over `[4, 6, 8, 12, 16]` and as `txPowerShiftDb` falls over `[0, -6, -12, -18]`, and `heardZeroShare` is at least 0.9 at -18 dB or the range limit is lowered with a note. These are model checks; a failure points to a simulator or factor defect.
- [x] 5.3 Run `simlab sensitivity run tools/sim-lab/studies/density.json --no-replay --out $SIMLAB_WORK/density` and `overview.json --no-replay`; record the recording counts and runtimes in `docs/SENSITIVITY.md`; confirm `overview.json` stays within the default budget of 2000 or set the study's seeds or levels so that it does.
- [x] 5.4 If a replay binary is available (`INDOORO_REPLAY_BIN`), run `density.json` once with the real strategies and add the integration test `tests/sensitivity/test_real_replay.py` (skipped without the variable).

## 6. Documentation

- [x] 6.1 Write `tools/sim-lab/docs/SENSITIVITY.md`: purpose, factors with units and ranges and their evidence class, the TX power mapping assumption and the `stale` variant, how to write a study, how to read the report (local response, range effect depends on range, no targets), what the tool does not show, boundary to `benchmark` and `plan-eval`, commands.
- [x] 6.2 Add one paragraph with the commands to `tools/sim-lab/README.md` and a "see also" line to `docs/MODEL.md` (if EP-08 created it) pointing to `SENSITIVITY.md`.
- [x] 6.3 Add the study ids to the output of `simlab describe` only if EP-08's command supports a plug-in section; otherwise skip and note it in the PR.

## 7. Verification and hand-over

- [x] 7.1 `pytest tools/sim-lab/tests -q` green without Swift; `pytest tools/sim-lab/tests/sensitivity -q` green with the stub replay.
- [x] 7.2 `simlab sensitivity validate tools/sim-lab/studies/*.json` exits 0; the same command on every file in `studies/schema/samples/invalid/` exits 2.
- [x] 7.3 `simlab benchmark audit --suite scoring` and `simlab benchmark check` still behave as before (no shared file was edited); `git diff --stat origin/eng/integration -- tools/sim-lab/benchmark tools/sim-lab/indooro_sim/bench` is empty.
- [x] 7.4 `npx -y @fission-ai/openspec@1.3.1 validate add-simulation-sensitivity-studies --strict` and `validate --all --strict` pass.
- [x] 7.5 Tick finished checkboxes; write the PR status note: recording counts and runtimes per study, adapter assumptions confirmed or changed, open questions touched (TX mapping, global methods); small logical commits.
