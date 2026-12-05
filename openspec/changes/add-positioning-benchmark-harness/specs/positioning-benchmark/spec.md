## ADDED Requirements

### Requirement: The benchmark runs the real Swift estimators on blind recordings
`simlab benchmark run` SHALL generate every recording of the selected suite with the simulator, SHALL remove every `truth` line from a copy before passing it to the headless `indooro-replay` binary, SHALL run every selected strategy on that copy, and SHALL compute all metrics from the estimator output and the truth of the original recording. The benchmark SHALL NOT contain a second implementation of any estimator. A replay failure, unparseable output or a strategy missing in the output SHALL stop the run with exit code 3 and name the recording; it SHALL NOT be skipped silently.

#### Scenario: Truth never reaches the estimator
- **GIVEN** a suite run with the stub replay binary that records the lines it reads
- **WHEN** the run completes
- **THEN** the stub saw zero lines of `type: truth` and the result field `audit.checks[id=blind-input].passed` is true

#### Scenario: Replay crash
- **GIVEN** a replay binary that exits with code 1 for one recording
- **WHEN** `simlab benchmark run` processes the suite
- **THEN** the command exits with code 3 and prints the recording id and the strategy

#### Scenario: Unknown strategy
- **WHEN** `--strategy doesNotExist` is passed
- **THEN** the command exits with code 2 before generating any recording

### Requirement: The corpus is versioned and the tuning and scoring suites are disjoint
The corpus manifest `tools/sim-lab/benchmark/corpus.json` SHALL define the suites `smoke`, `tuning` and `scoring` by layouts, scenarios, worlds, seeds and strategies, SHALL carry a `corpusVersion`, and SHALL have a corpus hash over the manifest and every referenced layout, plan, world and scenario file. The `tuning` and `scoring` suites SHALL share no layout id, no seed and no value of the world parameters `p1m_dbm`, `path_loss_n`, `shelf_loss_db_per_m` and `device.offsetDb`. The scoring suite SHALL use at least 10 seeds per cell.

#### Scenario: Disjointness check
- **GIVEN** a manifest in which the seed 5 appears in both `tuning` and `scoring`
- **WHEN** `simlab benchmark audit --suite scoring` runs
- **THEN** it exits with code 2 and `audit.checks[id=held-out].passed` is false with the offending seed listed

#### Scenario: Corpus hash changes with a plan file
- **WHEN** one beacon position in a committed plan CSV changes
- **THEN** the corpus hash differs and `simlab benchmark check` against the old baseline exits with code 5

### Requirement: Metrics follow one authoritative definition
The benchmark SHALL compute per run, on a 1 Hz epoch grid after a warm-up of 5 s (configurable in the manifest) with the latest estimate at or before each epoch and linear interpolation of truth: failure rate; error mean, P50, P75, P90, P95 (type 7 percentiles) over non-failed epochs; along-aisle and cross-aisle error (mean and P90) for epochs with truth in an aisle; the aisle partition `aisleCorrect`, `wrongAisle`, `aisleUndecided`, `aisleFailed` over epochs whose truth cell lies in an aisle segment of the derived spatial model, summing to 1, with failed epochs counted against `aisleCorrect`; jump rate (non-failed consecutive epoch pairs with speed above 2.0 m/s); standing jitter (RMS about the window mean for truth windows with speed 0 for at least 8 s, first 3 s dropped, at least 5 estimates); time to first fix; and recovery time after a scenario's outage window (first run of 5 consecutive epochs that are aisle-correct, or within 3.0 m when truth is not in an aisle). The metric vectors in `tools/sim-lab/benchmark/vectors/metrics/*.json` SHALL define expected values for hand-made tracks and SHALL pass.

#### Scenario: Aisle partition with a failure
- **GIVEN** 10 epochs with truth in aisle 3, of which 6 estimates are in aisle 3, 2 in aisle 4, 1 in open area and 1 failed
- **WHEN** the metrics are computed
- **THEN** `aisleCorrect = 0.6`, `wrongAisle = 0.2`, `aisleUndecided = 0.1`, `aisleFailed = 0.1`

#### Scenario: Truth outside every aisle
- **GIVEN** epochs whose truth cell has aisle label 0
- **WHEN** the aisle metrics are computed
- **THEN** those epochs are not counted in `aisleEpochs` and do not affect `aisleCorrect` or `wrongAisle`

#### Scenario: Jump rate
- **GIVEN** a track in which one of 20 consecutive non-failed pairs moves 5 m in 1 s
- **WHEN** the jump rate is computed
- **THEN** it is 0.05

#### Scenario: No fix at all
- **GIVEN** a strategy that never outputs a position in a run
- **WHEN** the metrics are computed
- **THEN** `failureRate = 1`, the percentiles and `timeToFirstFix` are null, and `noFix` is true

### Requirement: Results are aggregated over seeds with uncertainty
For each cell (suite, layout, scenario, world, strategy) the benchmark SHALL report mean, standard deviation, minimum, maximum and `n` over seeds and a 95 percent percentile bootstrap interval (2000 resamples, generator seeded by the manifest's `bootstrapSeed`), and SHALL set `exploratory = true` when `n < 10`. Strategy comparisons SHALL use paired per-seed differences with the same bootstrap. Aggregates across cells SHALL weight cells equally and SHALL be computed per strategy and per scenario family; epochs SHALL NOT be pooled across runs.

#### Scenario: Interval reproducibility
- **WHEN** the same result is aggregated twice
- **THEN** the intervals are identical

#### Scenario: Too few seeds
- **GIVEN** a cell with 4 seeds
- **WHEN** the result is written
- **THEN** the cell has `exploratory = true` and the report lists it in the section "Exploratory cells"

#### Scenario: Paired difference
- **GIVEN** two strategies run on the same 10 recordings
- **WHEN** the comparison is computed for `wrongAisle`
- **THEN** it reports the mean of per-recording differences and its bootstrap interval

### Requirement: Result files have a schema and always name their origin
A benchmark result SHALL conform to `tools/sim-lab/benchmark/schema/indooro-benchmark-result-1.schema.json`, SHALL contain `origin`, `label`, `suite`, the corpus version and hash, the simulator version, the replay binary identity, the strategy ids with configuration hashes, per-run metrics, summaries, aggregates and the audit block, and SHALL NOT contain a wall-clock timestamp. Valid and invalid sample files under `benchmark/schema/samples/` SHALL be accepted and rejected as labelled. The label for simulated results SHALL read "SIMULATED: model prediction on synthetic recordings, not a measurement of the real system." The benchmark SHALL refuse to merge results of different origins into one aggregate.

#### Scenario: Schema conformance
- **WHEN** the test validates every file in `schema/samples/valid` and `schema/samples/invalid`
- **THEN** all valid files pass and all invalid files fail

#### Scenario: Mixed origins
- **GIVEN** one result with `origin: simulated` and one with `origin: external`
- **WHEN** `simlab benchmark report` is called with both as aggregate inputs
- **THEN** it exits with code 2 and reports "origins must not be merged"

#### Scenario: Identical inputs identical output
- **WHEN** a suite runs twice with the same binary and corpus
- **THEN** the two result files are byte-identical

### Requirement: A committed baseline and an explicit update protocol guard quality
`tools/sim-lab/benchmark/baseline.json` SHALL contain, per gated suite, the aggregates of one result, the corpus hash, a `revision` integer and a non-empty `changeReason`; `BASELINE.md` SHALL contain the report of the baseline run and a history row per revision. `simlab benchmark baseline --from RESULT --reason TEXT` SHALL increment `revision`. A change to `baseline.json` without a higher `revision` and a non-empty `changeReason` SHALL fail the CI step `baseline-revision-check`.

#### Scenario: Silent baseline edit
- **GIVEN** a pull request that edits one value in `baseline.json` and leaves `revision` unchanged
- **WHEN** `baseline-revision-check` runs against `origin/main`
- **THEN** it fails

#### Scenario: Update with reason
- **WHEN** `simlab benchmark baseline --from result.json --reason "gridBayes added"` runs
- **THEN** `revision` is incremented by one, `changeReason` equals the text and `BASELINE.md` has a new history row

### Requirement: Regressions beyond the tolerance fail the check
`simlab benchmark check` SHALL compare a result with the baseline per (strategy, scenario) aggregate and for the suite-level aggregate of the `mismatched` family using the tolerances in `benchmark/regression-rule.json` (provisional values: aisle-correct, wrong-aisle, failure and jump rate 1.0 percentage point; P90 and P95 0.15 m; standing jitter 0.10 m; time to first fix 2.0 s; recovery time 3.0 s), SHALL exit 4 and list every violated metric when any gated metric is worse by more than its tolerance, SHALL exit 5 when the corpus hash or the strategy set differs from the baseline, and SHALL exit 0 and print "re-baseline recommended" when a metric improves by more than its tolerance. Strategies absent from the baseline SHALL be reported as `new` and not gated.

#### Scenario: Regression detected
- **GIVEN** a baseline `wrongAisle` of 0.10 for strategy `trilateration` in scenario `aisle-change` and a result of 0.13
- **WHEN** `simlab benchmark check` runs
- **THEN** it exits with code 4 and lists strategy, scenario, baseline 0.10, result 0.13, tolerance 0.01

#### Scenario: Within tolerance
- **GIVEN** a result whose gated metrics differ from the baseline by less than their tolerances
- **WHEN** `simlab benchmark check` runs
- **THEN** it exits with code 0

#### Scenario: Stale baseline
- **GIVEN** a result produced with a different corpus hash
- **WHEN** `simlab benchmark check` runs
- **THEN** it exits with code 5 and the message names both hashes

### Requirement: Anti-circularity rules are executable checks stored in every result
Every result SHALL contain `audit.checks[]` with the entries `blind-input`, `no-shared-parameters`, `mismatch-margin`, `held-out`, `families`, `external-cross-check` and `labels`, each with `passed` (or for `external-cross-check` the value `present` or `missing`) and details. `no-shared-parameters` SHALL fail when a strategy has no entry in `benchmark/estimator-defaults.json` or when a scoring world value equals an estimator default; `mismatch-margin` SHALL require every `mismatched` scoring scenario to differ from the estimator defaults by at least one provisional margin (exponent 0.3, reference RSSI 4 dB, device offset 3 dB, position offset 2 m, measured-power shift 4 dB); `families` SHALL require at least one `matched` and three `mismatched` scoring scenarios and SHALL make the worse family the headline value. The harness SHALL fail the scoring run (exit 2) when `blind-input` or `held-out` fails.

#### Scenario: Missing estimator defaults
- **GIVEN** a strategy `gridBayes` without an entry in `estimator-defaults.json`
- **WHEN** `simlab benchmark audit --suite scoring --strategy gridBayes` runs
- **THEN** `no-shared-parameters` is false with the message "no declared defaults for gridBayes"

#### Scenario: Matched-only headline is impossible
- **WHEN** the report prints the headline table
- **THEN** each strategy row shows the worse of the `matched` and `mismatched` family values for each gated metric and labels it "worst family"

#### Scenario: External cross-check missing
- **GIVEN** a run without `--external-result`
- **WHEN** the report is generated
- **THEN** its banner states "No external real-data cross-check attached" and the result has `external-cross-check = missing`

### Requirement: Generated scoring layouts are valid and structurally different from the tuning layouts
`simlab layoutgen` SHALL deterministically generate Indooro layout JSON for a seed and parameters (aisle count, aisle width, shelf depth range, cross aisles, size), SHALL reject layouts in which a shelf access cell or the entrance is not in the main connected component of the derived spatial model, and the scoring layouts SHALL differ from `demo-supermarket` in aisle count or aisle width.

#### Scenario: Determinism
- **WHEN** `simlab layoutgen --seed 9001 ...` runs twice
- **THEN** the files are byte-identical

#### Scenario: Unreachable shelf
- **GIVEN** parameters that enclose a shelf row without access
- **WHEN** generation runs
- **THEN** it exits with code 3 and names the unreachable shelf

### Requirement: Single runs can be kept for inspection
`simlab benchmark run --keep-replay DIR` SHALL write for every run, under one common base name, the original recording including truth (`<base>.jsonl`), the replay layout (`<base>.layout.json`) and the replay output (`<base>.comparison.json`), and SHALL write nothing of the kind without the option.

#### Scenario: Kept artefacts
- **WHEN** a smoke run executes with `--keep-replay K`
- **THEN** `K` contains exactly three files per run and the `.jsonl` file contains `truth` lines while the replay input did not

#### Scenario: Default
- **WHEN** a smoke run executes without the option
- **THEN** no recording or replay output remains outside the work directory

### Requirement: Reports are generated, labelled and complete
`simlab benchmark report` SHALL write a Markdown report that starts with a banner containing the origin label and the audit status, followed by the headline table per strategy, per-scenario tables with intervals, paired strategy differences, exploratory cells, run identity (corpus, simulator, binary) and measured runtime.

#### Scenario: Banner and tables
- **WHEN** a report is generated from a scoring result
- **THEN** its first lines contain the text "SIMULATED" and each table row shows the number of seeds

### Requirement: Continuous integration gates pull requests with the smoke suite and runs the scoring suite on schedule
The workflow `.github/workflows/benchmark.yaml` SHALL build `indooro-replay` on Linux, run `simlab benchmark run --suite smoke` and `simlab benchmark check` on pull requests touching `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/**`, `swift/indooro-EinkaeuferFinal/Positioning/**`, `tools/sim-lab/**`, `recording/**` or `spatial/**`, SHALL run the scoring suite nightly, on manual dispatch and on pull requests labelled `run-benchmark`, SHALL upload result and report as artefacts, and SHALL fail on exit codes 2 to 5.

#### Scenario: Pull request without relevant changes
- **GIVEN** a pull request that only changes `admin-ui/`
- **WHEN** the workflow triggers are evaluated
- **THEN** the benchmark workflow does not run

#### Scenario: Regression blocks the pull request
- **GIVEN** a pull request that makes `trilateration` worse by more than a tolerance on the smoke suite
- **WHEN** the workflow runs
- **THEN** the job fails with the list of violated metrics in the log
