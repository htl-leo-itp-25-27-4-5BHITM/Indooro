## 0. Preconditions

- [x] 0.1 Confirm `add-simulation-lab-core` is merged: `pip install -c tools/sim-lab/constraints.txt -e "tools/sim-lab[dev]" && simlab describe scenarios` lists the 13 catalogue scenarios.
- [x] 0.2 Confirm `port-navigation-core-to-linux` and `add-positioning-strategy-interface` are merged: `ls openspec/specs | grep -i -E "positioning|spatial"`, then in a `swift:6.x` container `swift build -c release --product indooro-replay` (command as documented by the merged EP-05) and `.build/release/indooro-replay --help`. If any step fails, stop and report BLOCKER.
- [x] 0.3 Confirm `extend-recording-format-provenance` and `define-spatial-store-model` are merged: `ls recording/schema/indooro-recording-3.schema.json spatial/vectors/*.json`.
- [x] 0.4 Record the starting state: `git log -1 --format=%H`, `ls tools/sim-lab/benchmark 2>&1` (expected: absent), `python3 --version`.
- [x] 0.5 Read the merged `indooro-replay` documentation and write down in the PR description the exact flags, `--version` behaviour, strategy ids, and the field names of `indooro-position-comparison/2` that the adapter will use (design D3); adjust D3 assumptions in this change's `design.md` if they differ.
- [x] 0.6 Create branch `eng/add-positioning-benchmark-harness`; run `npx -y @fission-ai/openspec@1.3.1 validate add-positioning-benchmark-harness --strict`.

## 1. Metric core (tests first, no Swift)

- [x] 1.1 Create `tools/sim-lab/benchmark/vectors/metrics/*.json` with hand-made truth and estimate tracks and expected values for every metric of design D4 (aisle partition with failures, invalid points in silence, calibration, jumps including across outages, jitter windows, no-fix run, recovery time, truth outside aisle); each vector states the layout it uses (small inline layout with two parallel aisles).
- [x] 1.2 Write `tests/bench/test_metric_vectors.py` that loads the vectors and calls `indooro_sim.bench.metrics.compute_run_metrics`; expect failure until 1.3.
- [x] 1.3 Implement `indooro_sim/bench/metrics.py` per D4 (epoch grid, zero-order hold, truth interpolation, aisle labels from `indooro_sim.spatial`, partition, along/cross error, jump, jitter, TTFF on raw ticks, recovery); make the vector test pass; add a test that the per-epoch records returned by `compute_run_metrics` sum to the run's epoch counts.
- [x] 1.4 Implement `indooro_sim/bench/stats.py` (per-cell summary, percentile bootstrap with `bootstrapSeed`, stratified aggregate bootstrap, paired differences, `exploratory` flag) with `tests/bench/test_stats.py` (known small inputs, reproducible intervals, equal-weight aggregation for non-percentiles, pooled percentiles and paired whole-run resampling).
- [x] 1.5 Mark `indooro_sim/metrics.py` (prototype) as superseded in its docstring; do not delete it (experiments import it).

## 2. Corpus, layouts, plans

- [x] 2.1 Implement `indooro_sim/bench/layoutgen.py` and the CLI `simlab layoutgen` (D5) with validation through `indooro_sim.spatial`; tests: determinism, aisle width and shelf depth ranges, rejection of an enclosed shelf row.
- [x] 2.2 Generate `gen-a` (seed 9001, 2 m aisles) and `gen-b` (seed 9002, 1.6 m aisles, one more cross aisle) and `gen-c` (seed 9003, a different aisle count) with `simlab layoutgen`; commit them to `tools/sim-lab/benchmark/corpus/layouts/`; run `python3 -I scripts/beacon-planner/plan.py <layout> --out <tmp>` for each layout and commit the resulting `beacons-plan.csv` as `corpus/plans/<layout>-planner.csv`; write `corpus/README.md` with the exact commands.
- [x] 2.3 Add the held-out world files `benchmark/worlds/heldout-1.json` and `heldout-2.json` (values inside the registry ranges of `MODEL.md`, different from `nominal` and `pessimistic` for `p1m_dbm`, `path_loss_n`, `shelf_loss_db_per_m`, `device.offsetDb`) and set each scoring scenario's `family`.
- [x] 2.4 Write `benchmark/corpus.json` (suites `smoke`, `tuning`, `scoring`, `bootstrapSeed`, `warmupS`) and `indooro_sim/bench/corpus.py` (load, validate, expand to runs, corpus hash over manifest and referenced files); `tests/bench/test_corpus.py`: hash stability, hash changes with a plan edit, suites disjoint, scoring has >= 10 seeds per cell and three structurally distinct layouts including a scoring-only holdout.
- [x] 2.5 Add `tools/sim-lab/.work/` to `.gitignore`.

## 3. Runner, adapter, audit

- [x] 3.1 Implement `indooro_sim/bench/replay_adapter.py` (D3): binary discovery, `--version` capture, per-recording invocation, parsing of `indooro-position-comparison/2` into `Tick`, error handling (exit 3 with recording id); unit-test with `tests/bench/stub_replay.py` (a Python script that mimics the CLI and writes noisy truth-following ticks; it also records which line types it read).
- [x] 3.2 Implement `strip_for_estimator` and the blind-input assertion; test that the stub saw zero `truth` lines.
- [x] 3.3 Implement `indooro_sim/bench/runner.py` (generate recordings into `$SIMLAB_WORK`, process pool via `--jobs`, deterministic ordering, metrics per run, result assembly, no wall-clock in the result, separate `run.json` for timing).
- [x] 3.4 Write `benchmark/estimator-defaults.json` for `trilateration` (reference RSSI -72 dBm, exponent 2.8; cite the Swift constants file and symbol after reading them in `StabilizedNavigationConfig.swift`) and implement `indooro_sim/bench/audit.py` with the seven checks of D9; tests for each failing and passing case (shared seed, equal world value, missing defaults, missing mismatched scenarios).
- [x] 3.5 Add `benchmark/schema/indooro-benchmark-result-1.schema.json` plus valid and invalid samples (including the sample produced by the stub run) and `tests/bench/test_result_schema.py`.

## 4. CLI, baseline, regression, report

- [x] 4.1 Implement `simlab benchmark run|check|baseline|report|audit` (D1) with exit codes 0/2/3/4/5 in `indooro_sim/cli.py` (new subcommand group only; do not touch `generate`) Include `--keep-replay DIR` and a test that three files per run (`<base>.jsonl`, `<base>.layout.json`, `<base>.comparison.json`) are written.
- [x] 4.2 Implement `indooro_sim/bench/regression.py` and `benchmark/regression-rule.json` (D7); tests for regression (exit 4), within tolerance, improvement notice, stale corpus hash and pipeline revision mismatch (exit 5), new strategy not gated, and a deliberately worsened stub strategy.
- [x] 4.3 Implement `baseline` command (revision increment, `changeReason`, `BASELINE.md` history row) and the script `tools/sim-lab/benchmark/check_baseline_revision.py` used by CI (compares against `git show origin/main:...`); tests with temporary git repositories. Key baseline entries by strategy id and pipeline revision and require a reviewed re-baselining commit.
- [x] 4.4 Implement `indooro_sim/bench/report.py` (D10) with the banner, headline table (worst family), per-scenario tables with all four aisle shares together and calibration with counts, paired differences, exploratory cells, run identity; golden-file test on the stub result.
- [x] 4.5 Run `simlab benchmark run --suite smoke` and `--suite scoring` with the real `indooro-replay` in a Linux container; record runtimes, measured recording generation time and the number of recordings in the PR description; adjust suite sizes only within the limits of the spec (>= 10 seeds in scoring).

## 5. CI

- [x] 5.1 Add `.github/workflows/benchmark.yaml` (D11): job `replay-binary` in the Swift container (static stdlib, upload artefact), job `smoke` (run, check, baseline-revision-check), job `scoring` (schedule, `workflow_dispatch`, label `run-benchmark`), artefact upload of result and report, path filters from the spec; `concurrency` as in `field-tools.yaml`.
- [x] 5.2 Verify the static-stdlib artefact runs on a plain `ubuntu-24.04` runner; if not, switch to the single-container fallback of D11 and note it in `design.md` Open Questions.
  Evidence: PR #393 run 47633791033 at 39490a34 — job `replay-binary` built the static binary in the Swift container, job `smoke` ran it on `ubuntu-24.04` and `simlab benchmark check` passed against baseline r1 (simulated).
- [ ] 5.3 (Mensch: offen beim Abschluss) Push the branch and confirm both jobs on the pull request; (both jobs confirmed on PR #393, run 47633791033; the deliberately-regressed-branch proof is still open — exit 4 is covered by `tests/bench/test_regression.py`) confirm a deliberately regressed branch (temporary, not merged) makes the smoke job fail with exit 4.

## 6. First baseline

- [x] 6.1 Run the scoring and smoke suites on the CI runner; commit `benchmark/baseline.json` (revision 1) and `benchmark/BASELINE.md` via `simlab benchmark baseline --reason "initial baseline, trilateration"`.
- [ ] 6.2 (Mensch: team) Review the first report together: provisional tolerances, `jumpSpeedMps`, headline definition, and whether the audit banner is understandable; record decisions in the PR.

## 7. Documentation

- [x] 7.1 Write `tools/sim-lab/docs/BENCHMARK.md`: how to run suites, how to read the report, metric definitions (link to the spec), baseline update protocol, anti-circularity checklist, what a benchmark number does and does not mean.
- [x] 7.2 Update `tools/sim-lab/README.md` with the benchmark commands and link to `BENCHMARK.md`.
- [x] 7.3 Add a note for `add-grid-bayes-position-estimator` and `extend-positioning-lab-for-benchmarks` to the PR description: required `estimator-defaults.json` entry, metric vectors path, result schema path.

## 8. Verification and hand-over

- [x] 8.1 Run `pytest tools/sim-lab/tests -q` (all green without Swift) and the integration test with `INDOORO_REPLAY_BIN` set.
- [x] 8.2 Run `simlab benchmark audit --suite scoring` and confirm all checks pass; run `simlab benchmark check` on the baseline run.
- [x] 8.3 Run `npx -y @fission-ai/openspec@1.3.1 validate add-positioning-benchmark-harness --strict` and `validate --all --strict`.
- [x] 8.4 Tick finished checkboxes; write the PR status note (suite sizes and runtimes, tolerances, adapter assumptions confirmed or changed, audit status, `external-cross-check` status); small logical commits pushed often on branch `eng/add-positioning-benchmark-harness`.
