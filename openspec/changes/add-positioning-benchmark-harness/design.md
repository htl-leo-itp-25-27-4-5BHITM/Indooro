## Context

Verified state (base `origin/main` `61a3ab4d`, plus the program's own commits):

- No benchmark, baseline or metric threshold exists in CI. Workflows: `.github/workflows/{ci,ios,ios-a11y-audit,beacon-lab,field-tools,visual-baselines}.yaml`. `ios.yaml` runs `swift test` only on `macos-latest`; `field-tools.yaml` replaces Swift steps by `scripts/field/stub_swift.py`, so the real replay is not exercised on Linux (audit 02 section 7).
- The real pipeline is replayed by `NavigationReplay.run` (`IndooroNavigation/NavigationReplay.swift`, virtual clock tick 0.35 s) and by `compare-positioning` (`swift/indooro-EinkaeuferFinal/Positioning/{CLI,Compare}`, flags `--layout --out --name --warmup`, JSON `indooro-position-comparison/1`). Both are macOS-only today; `port-navigation-core-to-linux` (EP-01) and `add-positioning-strategy-interface` (EP-05, `indooro-replay`, `indooro-position-comparison/2`, strategy ids `trilateration` and later `gridBayes`) change that. Both changes have proposals in `openspec/changes/`; the exact implemented flags of `indooro-replay` are therefore not verifiable now and are isolated in one adapter module (D3).
- The simulator prototype and its metric function: `tools/sim-lab/indooro_sim/metrics.py::evaluate` (warm-up 5 s, jump speed 2.0 m/s, percentiles by `np.nanpercentile` = type 7, aisle labels from `StoreGrid.aisle_labels`). Its aisle-correct share divides by in-aisle epochs that have an estimate, so failures do not lower it; the benchmark must define this explicitly (D4).
- The lab has block bootstrap and Wilson intervals (`tools/beacon-lab/src/positioning/uncertainty.ts`, `docs/METRICS.md`) and a documented metric set; definitions are re-stated here because the benchmark is the authoritative source for decisions (AD-6).
- The decision rule `docs/pilot-readiness/hardware/POSITIONING_DECISION.md` (min 3 evaluation runs, 100 epochs, 0.3 m median/P90 tolerance, 1 pp rate tolerance) is applied by `scripts/field/positioning_verdict.py` to real recordings only; this change reuses the idea of tolerance-based comparison, not the file.
- Recording replay needs a layout file with beacon elements; the simulator writes it next to each recording (`add-simulation-lab-core` D10).
- `.gitignore` already contains `/research-data/`; generated recordings go to a work directory outside git (`$SIMLAB_WORK`, default `tools/sim-lab/.work/`, added to `.gitignore` by this change).

## Goals / Non-Goals

Goals:
- Run the real Swift estimators on a versioned corpus, compute AD-1 metrics with uncertainty, store a committed baseline and fail CI on regression.
- Make circular evaluation structurally hard: the anti-circularity rules of AD-6 are checked and recorded in every result.
- Label every number with its origin; never mix origins in one aggregate.

Non-Goals:
- Setting accuracy targets (AD-1: set only after the first baseline and real recordings). All tolerances here are provisional.
- Estimator tuning, switching the default strategy, device or field runs.
- A UI (the Lab view is `extend-positioning-lab-for-benchmarks`).

## Decisions

### D1 Layout of the harness
`tools/sim-lab/indooro_sim/bench/{corpus,layoutgen,runner,replay_adapter,metrics,stats,regression,report,audit}.py`; data in `tools/sim-lab/benchmark/`: `corpus.json`, `corpus/layouts/*.json`, `corpus/plans/*.csv`, `worlds/*.json`, `estimator-defaults.json`, `regression-rule.json`, `baseline.json`, `BASELINE.md`, `schema/indooro-benchmark-result-1.schema.json`, `schema/samples/{valid,invalid}/`, `vectors/metrics/*.json`. CLI: `simlab benchmark run --suite smoke|tuning|scoring [--strategy ID ...] [--seeds N] [--jobs N] [--keep-replay DIR] --out DIR` (`--keep-replay` keeps, per run, the original recording with truth, the replay layout and the `indooro-position-comparison/2` output under one common base name, so the Lab can inspect single runs; default: not kept); `check --result FILE [--baseline FILE]`; `baseline --from FILE --reason TEXT` (writes `baseline.json` and appends `BASELINE.md`); `report --result FILE --out report.md`; `audit --suite NAME`. Exit codes: 0 ok, 2 invalid input or schema, 3 replay or generation failure, 4 regression, 5 baseline stale (corpus hash or gated strategy or its pipeline revision differs).

### D2 Corpus manifest (versioned)
`corpus.json`: `corpusVersion` (semver), `bootstrapSeed`, `warmupS` (5.0), `epochHz` (1), `freshnessSeconds` (2.0, provisional), and per suite `layouts[]`, `scenarios[]`, `worlds[]`, `seeds[]`, `strategies[]`, `family` per scenario (`matched` | `mismatched`, D9). Suites (counts are provisional and measured in task 4.5):
- `smoke`: layout `demo-supermarket`, scenarios `standing, straight, aisle-change, pause, beacons-dead, misplaced-beacon`, world `nominal`, seeds 1 to 3. Purpose: PR gate, minutes not hours. Not a score.
- `tuning`: layouts `demo-supermarket` and `testroom`, all 13 catalogue scenarios, worlds `nominal` and `pessimistic`, seeds 1 to 10. Developers may look at and tune against it.
- `scoring`: at least three mutually structurally distinct generated layouts `gen-a`, `gen-b`, `gen-c` (D5), all held out from tuning and at least one reserved exclusively for scoring, all 13 scenarios, two held-out worlds `heldout-1`, `heldout-2` (files `benchmark/worlds/`), seeds 1001 to 1010 (provisional; at least 10 per cell for non-exploratory intervals). Used for gates and decisions; nobody tunes against it. A one-layout study is labelled a sensitivity study only.
The corpus hash is the SHA-256 of the canonical JSON of `corpus.json` plus the bytes of every referenced layout, plan, world and scenario file. A baseline is valid only for the corpus hash it records.

### D3 Replay adapter (the only place that knows `indooro-replay`)
`replay_adapter.run(binary, recording_estimator_view, layout, strategies, out_dir) -> {strategy: [Tick]}` with `Tick(t, x|None, y|None, spreadM|None, confidence|None, aisleId|None, aisleProb|None, valid)` parsed from `indooro-position-comparison/2`. Binary path from `--replay-bin` or `INDOORO_REPLAY_BIN`; the adapter records the binary's `--version` output (EP-05 must provide it; if absent the adapter records the SHA-256 of the binary) in the result. Flags are assumed to extend `compare-positioning` (`--layout`, `--out`, `--name`, `--warmup`, repeated `--strategy`); task 0.5 verifies them against the merged EP-05 and the adapter is adjusted. A non-zero exit, unparseable output or missing strategy is exit 3 and the run is not silently skipped.
Blind input (AD-6 rule 1): `strip_for_estimator` writes a copy of the recording without any `truth` line before the replay; the runner asserts that no `truth` line reaches the adapter. Metrics read truth from the original recording only.

### D4 Metric definitions (authoritative; AD-1)
Epoch grid: `t_k = t_start + k * 1 s` after `warmupS` (default 5 s) up to the last truth time, `t_start` = first `measurement` line time, or first truth time for a fully silent recording. The estimate at `t_k` is the latest tick with `t <= t_k` (zero-order hold, causal); no tick yet means failed. Truth at `t_k` by linear interpolation of the 1 Hz truth track. Per run (one recording, one strategy):
- `failureRate` = failed epochs / epochs. An estimate is failed when position is null, the strategy marks it invalid, or the epoch has no known beacon heard within the configured freshness window (provisional 2.0 s, the same for all strategies). Apply the freshness rule to raw ticks for first fix as well.
- Error `e_k` = Euclidean distance on non-failed epochs; `p50, p75, p90, p95` (type 7 percentiles, as `tools/beacon-lab/docs/METRICS.md`), `mean`. If no non-failed epoch exists the percentiles are null.
- Aisle label of a point: aisle segment id of its 1 m cell from the derived spatial model (`spatial-store-model`), 0 when the cell is not in an aisle. Primary partition over epochs whose truth cell has label > 0 (`aisleEpochs`): `aisleCorrect` (estimate label equals truth label), `wrongAisle` (estimate label > 0 and different), `aisleUndecided` (estimate label 0, i.e. open area), `aisleFailed` (no estimate). The four shares sum to 1 when there are eligible epochs and are always shown together, with all four null when there are none. Epochs whose truth is not in an aisle are excluded (AD-1 risk). Secondary `aisleByStrategyCorrect` is computed only when the strategy reports an aisle id.
- `alongError` and `crossError`: for epochs with truth in an aisle, absolute error components along and across the aisle axis (segment orientation); mean and p90 of each.
- `jumpRate` = successive valid pairs with displacement greater than `jumpSpeedMps` (2.0 m/s, provisional) times elapsed time, divided by all successive valid pairs. Bridge failed epochs with the last point before and the first after the gap.
- Calibration: use 0.1-wide reported aisle probability bins for valid labelled predictions and labelled truth, report counts, observed correctness, mean probability and count-weighted expected calibration error. Report spread-radius coverage overall and by 1 m radius bin, including counts and comparison to nominal coverage where stated. Report missing values and sample counts.
- `standingJitter`: for each truth window with speed 0 for at least 8 s, drop the first 3 s, require at least 5 non-failed epochs, RMS distance to the window's mean estimate; run value = mean over windows, null without windows.
- `timeToFirstFix` = time from `t_start` to the first non-failed epoch (including the warm-up period, i.e. measured on the raw tick stream, not the metric epochs); runs without any fix report `timeToFirstFix = null` and `noFix = true`.
- `recoveryTime`: only for scenarios with an event window; time from event end to the start of the first run of 5 consecutive epochs that are `aisleCorrect` (or within 3.0 m when truth is not in an aisle); null with `recovered = false` when it never happens before the end.
`compute_run_metrics` also returns the per-epoch records (`t`, truth cell, truth aisle id, estimate aisle id, outcome class `correct|wrong|undecided|failed`, error) as an in-memory list; they are not written into result files (size) but form the public API used by `evaluate-beacon-plans-by-simulation` for hot-spot maps. Metric vectors `benchmark/vectors/metrics/*.json` (small hand-made truth/estimate tracks with expected values) are the executable definition; the Lab (`extend-positioning-lab-for-benchmarks`) must pass the same vectors.

### D5 Layout generator and corpus layouts
`simlab layoutgen --seed S --aisles N --aisle-width-m W --shelf-depth-m "3-5" --cross-aisles K --size WxH` writes an Indooro layout JSON (`shopName`, `gridSize`, `elements[]` of `shelf`, `checkout`, `entrance`) deterministically; AD-1 geometry (aisles 2 m, shelf blocks 3 to 5 m) is the default, `gen-b` uses 1.6 m aisles and one more cross aisle. `gen-c` uses a different aisle count. The three scoring layouts differ structurally from each other and from the tuning layouts. The generator rejects results that are not valid under the spatial model (every shelf access cell and the entrance in one component). Beacon plans per layout are produced by `scripts/beacon-planner/plan.py` at corpus build time (deterministic, stdlib) and committed as `benchmark/corpus/plans/<layout>-<spacing>.csv` with the planner command in `benchmark/corpus/README.md`; the corpus builder never regenerates them silently.

### D6 Aggregation and uncertainty
Cells are (suite, layout, scenario, world, strategy); the unit of replication is the seed. Per cell: mean, standard deviation, min, max over seeds for each metric, `n`, and `exploratory = true` when `n < 10`. Interval: percentile bootstrap over seeds, 2000 resamples, generator seeded by `bootstrapSeed`, 95 percent. Aggregates: per (strategy, scenario) and per (strategy, family) by averaging cell means with equal weight per cell; interval by stratified bootstrap (resample seeds within each cell, recompute the weighted mean). Strategy comparisons use paired differences per (cell, seed) (all strategies see identical recordings) with the same bootstrap. For error percentiles, pool eligible epochs within each reporting group and recompute the percentile in each whole-run bootstrap resample, stratified by cell for aggregates. For paired percentile differences resample matching runs together, compute each pooled percentile and subtract. Keep run-level percentiles as diagnostics. A pooled aggregate across origins is never computed (D8).

### D7 Result, baseline, regression
Result `indooro-benchmark-result/1` (JSON Schema in `benchmark/schema/`): `schema`, `origin` (`simulated`), `label` (text, D8), `suite`, `corpus {version, sha256}`, `simlab {version}`, `replay {binary, version}`, `strategies[] {id, pipelineRevision, configSha256}`, `cells[]` (identifiers, `family`, `runs[] {seed, metrics{...}, noFix, recovered}`, `summary{metric: {value, ci95[2], n}}` (plus run-level descriptive statistics)), `aggregates[]`, `audit {checks[]}`, `warnings[]`. No wall-clock time inside the result (a separate `run.json` holds timing and host info), so equal inputs give equal results. Floats are rounded to 6 decimals; platform tolerance for comparisons is 1e-4 relative.
Baseline `benchmark/baseline.json`: per suite (`smoke`, `scoring`) the `aggregates` of one result plus `corpus.sha256`, `revision` (int), `changeReason`, and entries keyed by strategy id and pipeline revision. A known strategy with a changed revision exits 5. The defect-fixed pipeline uses a different revision from the pre-fix pipeline. Re-baselining is an explicit reviewed commit. Update protocol: `simlab benchmark baseline --from result.json --reason "..."` increments `revision` and appends a row to `BASELINE.md`; CI step `baseline-revision-check` fails when `baseline.json` differs from `origin/main` without `revision` increment and non-empty `changeReason`. The replay adapter obtains the declared strategy pipeline revision and rejects a missing revision. This revision identifies behaviour across builds and is independent of the binary identity and baseline history revision.
Regression rule `benchmark/regression-rule.json` (all values provisional until the first baseline is reviewed): gated metrics and tolerances for the per-(strategy, scenario) aggregates: `aisleCorrect` and `wrongAisle` 1.0 percentage point, `failureRate` 1.0 pp, `jumpRate` 1.0 pp, `p90` and `p95` 0.15 m, `standingJitter` 0.10 m, `timeToFirstFix` 2.0 s, `recoveryTime` 3.0 s. A regression is a gated metric that is worse than the baseline by more than its tolerance in any (strategy, scenario) aggregate or in the suite-level `mismatched` family aggregate. An improvement beyond tolerance exits 0 and prints "re-baseline recommended". A different corpus hash, a gated strategy missing from the result, or a pipeline revision mismatch exits 5 (never a silent pass). Strategies absent from the baseline are reported as `new` and not gated.

### D8 Origin labelling
Every result, baseline, report, figure and CSV export has `origin` and the text `label`: "SIMULATED: model prediction on synthetic recordings, not a measurement of the real system." Reports start with a banner containing the label and the audit status. Results for `external` recordings (from `import-external-ble-datasets`) and `measured` recordings use their own result files with `origin` `external` / `measured`; the harness refuses (exit 2) to merge results of different origins into one aggregate.

### D9 Anti-circularity checks (AD-6), recorded in `audit.checks[]`
1. `blind-input`: no `truth` line and no simulator parameter reached the adapter (runner assertion plus recorded count 0).
2. `no-shared-parameters`: `benchmark/estimator-defaults.json` lists each strategy's default model parameters (reference RSSI, exponent, shelf loss, device offset) with source file and symbol; the check fails when a strategy has no entry, when any scoring-suite world value equals the estimator default exactly, or when the package imports estimator defaults. The file for `trilateration` states -72 dBm and exponent 2.8 (verified constants in the pipeline, audit 01); `gridBayes` defaults are added by `add-grid-bayes-position-estimator`.
3. `mismatch-margin`: every scoring scenario of family `mismatched` differs from the estimator defaults by at least one margin: exponent >= 0.3, reference RSSI >= 4 dB, device offset >= 3 dB, or a declared/world mismatch (position offset >= 2 m, measured power shift >= 4 dB) (margins provisional).
4. `held-out`: tuning and scoring suites share no layout id, no seed, and no value of the swept world parameters (`p1m_dbm`, `path_loss_n`, `shelf_loss_db_per_m`, `device.offsetDb`).
5. `families`: the scoring suite contains at least one `matched` scenario (world inside the estimators' model class) and at least three `mismatched` ones (terms the estimators lack: body loss, AR(1) people shadowing, shelf loss variance, declared mismatches). The headline per strategy is the worse of the family aggregates for gated metrics, never the `matched` family alone.
6. `external-cross-check`: `present` when `--external-result` points to a result of origin `external` produced by `import-external-ble-datasets` for the same strategies, otherwise `missing`; the report says so in its banner. This change does not require the file to exist.
7. `labels`: origin and label present in result, report and every CSV.
`simlab benchmark audit --suite NAME` runs checks 2 to 5 without replay; `run` runs all.

### D10 Report
`simlab benchmark report` writes Markdown: banner, audit table, per-strategy headline table (family `mismatched`, `matched`, worst case) with aggregate and interval, per-scenario table with all four aisle shares together and calibration with counts, paired differences between strategies with intervals, list of exploratory cells, runtime, corpus and binary identity. Figures are optional (matplotlib extra); tables are the contract. The committed `benchmark/BASELINE.md` is the report of the baseline run.

### D11 CI (`.github/workflows/benchmark.yaml`)
Job `replay-binary`: `container: swift:6.x` (version as chosen by EP-01), builds `indooro-replay` in release mode with the static Swift stdlib (so the artefact runs on a plain Ubuntu runner) and uploads it. Job `smoke` (needs `replay-binary`): Python 3.12, installs sim-lab with constraints, runs `simlab benchmark run --suite smoke`, `check` against `baseline.json`, `baseline-revision-check`; triggers on pull requests that touch `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/**`, `swift/indooro-EinkaeuferFinal/Positioning/**`, `tools/sim-lab/**`, `recording/**`, `spatial/**`. Job `scoring`: `schedule` (nightly), `workflow_dispatch`, and pull requests labelled `run-benchmark`; uploads the result and report as artefacts. Runtime budget (provisional, measured and recorded in task 4.5): smoke under 10 minutes, scoring under 60 minutes. If a static-stdlib artefact does not run outside the Swift container, fallback is a single job in the Swift container with `apt-get install python3-venv` (Open Questions).

### D12 Error handling and determinism
Generation or replay failure of one run aborts with exit 3 and names the recording; `--keep-going` collects failures and still exits 3. The harness runs recordings in a process pool; results are sorted by cell and seed before writing, so output order does not depend on scheduling. The harness never edits recordings, layouts or baselines outside `--out` except via `baseline`.

## Risks / Trade-offs

- Circular design despite safeguards: the audit checks are necessary, not sufficient. Mitigation: families, held-out worlds, mandatory "SIMULATED" label, external cross-check status, and the rule that no absolute accuracy number is promised.
- Baseline churn: a noisy benchmark trains people to ignore it. Mitigation: deterministic pipeline, tolerances, revision protocol, smoke suite small.
- Runtime and CI cost of the scoring suite. Mitigation: nightly and label-triggered only; smoke on PRs.
- Float differences between Swift builds: tolerance 1e-4 relative; the baseline is produced on the CI runner image, not on a developer Mac.
- Dependence on unmerged EP-01/EP-05 interfaces. Mitigation: adapter isolation, preconditions with explicit commands, BLOCKER recorded.

## Migration Plan

Additive. `compare-positioning` and `scripts/field/*` keep working until `add-positioning-strategy-interface` replaces them. First baseline: run `scoring` and `smoke` once, review with the team (Mensch), commit `baseline.json` as revision 1. Rollback: delete the workflow and `benchmark/`; nothing else depends on them until `add-grid-bayes-position-estimator` references the gate.

## Test Strategy

- Linux cloud: all Python unit tests (metrics vectors, aggregation, schema, regression rule, audit checks, layout generator, corpus hash) run without Swift using a stub replay binary (a small Python script that echoes the truth with noise in the `indooro-position-comparison/2` shape, in `tests/stub_replay.py`); one integration test runs the real `indooro-replay` when `INDOORO_REPLAY_BIN` is set (CI smoke job).
- macOS/Xcode: not required. A macOS check that the Linux-built baseline agrees with a macOS build within tolerance is optional (Lokal).
- Devices and beacons: none.

## Definition of Done

- `simlab benchmark run --suite smoke` and `--suite scoring` complete on the CI runner within the recorded budgets, results validate against the schema, `check` passes against the committed baseline.
- Metric vectors, audit checks and regression rule have tests including a deliberately regressed stub strategy that makes `check` exit 4.
- Baseline revision 1 and `BASELINE.md` committed after team review; report is labelled simulated.
- `npx -y @fission-ai/openspec@1.3.1 validate add-positioning-benchmark-harness --strict` passes.

## Open Questions

- BLOCKER for implementation: exact `indooro-replay` flags, `--version`, JSON fields of `indooro-position-comparison/2` and the Linux build command are defined by `add-positioning-strategy-interface` and `port-navigation-core-to-linux`; both must be merged (task 0.2, 0.5).
- Can a statically linked `indooro-replay` run on a plain Ubuntu runner? If not, use the single-container fallback; non-blocking.
- Are the provisional tolerances and the `jumpSpeedMps` of 2.0 m/s appropriate for a 1 m/s shopper? To be reviewed with the first baseline (Mensch); non-blocking.
- Should smoke runs also gate `gridBayes` once it exists? Decision belongs to `add-grid-bayes-position-estimator`.
