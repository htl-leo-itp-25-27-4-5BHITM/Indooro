# Positioning benchmark (`simlab benchmark`)

The benchmark runs the **real Swift estimators** (headless `indooro-replay`) on a versioned corpus of simulated
recordings, computes the AD-1 metrics with uncertainty, compares them with a committed baseline and fails CI on a
regression. Requirements: `openspec/changes/add-positioning-benchmark-harness/specs/positioning-benchmark/spec.md`;
decisions: the change's `design.md` (D1 to D12).

**Every number it produces is SIMULATED**: a model prediction on synthetic recordings, not a measurement of the real
system. It never says how the app behaves in a store. Accuracy targets are set only after the first baseline and real
recordings (AD-1); all tolerances here are provisional.

## What it does not contain

No estimator. The package never imports `indooro_sim.estimators` or `indooro_sim.metrics` (the research prototypes); a
check enforces it. The only code that knows the replay tool is `indooro_sim/bench/replay_adapter.py`.

## Install and run

```bash
# from tools/sim-lab
python3 -m venv .venv && .venv/bin/pip install -c constraints.txt -e ".[dev]"
# build the replay tool (Linux; Swift 6.2 container as .github/workflows/swift-linux.yaml)
docker run --rm -v "$PWD/../..":/w -w /w/swift/indooro-EinkaeuferFinal/Packages/IndooroKit swift:6.2-noble \
  swift build -c release --product indooro-replay --static-swift-stdlib --scratch-path /w/.swift-build
export INDOORO_REPLAY_BIN=$PWD/../../.swift-build/release/indooro-replay

simlab benchmark audit  --suite scoring                      # anti-circularity checks that need no replay
simlab benchmark run    --suite smoke --out out/smoke        # result.json (deterministic) + run.json (timing)
simlab benchmark check  --result out/smoke/result.json      # exit 4 regression, 5 stale baseline
simlab benchmark report --result out/smoke/result.json --run-info out/smoke/run.json --out out/smoke/report.md
simlab benchmark run    --suite scoring --jobs 2 --out out/scoring
simlab layoutgen --seed 9001 --aisles 6 --size 44x52 --out my-layout.json   # a deterministic synthetic layout
```

`run` options: `--strategy ID` (repeatable), `--seeds N` (first N seeds of the suite), `--jobs N`, `--keep-replay DIR`
(per run `<base>.jsonl` with truth, `<base>.layout.json`, `<base>.comparison.json`, for the Lab; nothing is kept
without it), `--keep-going`, `--external-result FILE`, `--work DIR` (default `$SIMLAB_WORK` or `tools/sim-lab/.work`,
git-ignored). Exit codes: 0 ok, 2 invalid input or schema (also a failed `blind-input` or `held-out` audit check),
3 generation or replay failure (names the recording and the strategy), 4 regression, 5 baseline stale.

## Suites

| suite | layouts | scenarios | worlds | seeds | use |
|---|---|---|---|---|---|
| `smoke` | demo-supermarket | standing, straight, aisle-change, pause, beacons-dead, misplaced-beacon | nominal | 1 to 3 | PR gate, not a score |
| `tuning` | demo-supermarket, testroom | all 13 | nominal, pessimistic | 1 to 10 | developers may tune against it |
| `scoring` | gen-a, gen-b, gen-c | all 13 | heldout-1, heldout-2 | 1001 to 1010 | gates and decisions; nobody tunes against it |

`tuning` and `scoring` share no layout, no seed and no value of `p1m_dbm`, `path_loss_n`, `shelf_loss_db_per_m` or
`device.offsetDb` (the held-out worlds also carry an additive `deviceOffsetDb`). A one-layout run is a sensitivity
study only. The `corpusVersion` and the corpus hash (manifest plus every layout, plan, world and scenario file) are in
every result; a baseline is valid only for its corpus hash. Layouts and plans: `benchmark/corpus/README.md`.

## How a run works (and why it is not circular)

1. The simulator writes the recording, the replay layout (declared beacon positions) and the world.
2. A **blind copy** without any `truth` line, and with the simulator's own parameters in the session line replaced by
   constants, goes to `indooro-replay`. The runner asserts that no truth line reaches the adapter; the result records the
   count (`audit.checks[id=blind-input]`).
3. Metrics are computed from the estimator ticks and the truth of the **original** recording.
4. The estimator reads the beacon power the recording *declares* (that is its legitimate input, and the scenario
   `wrong-measured-power` declares it wrongly); its own model defaults (`benchmark/estimator-defaults.json`) must differ from
   every scoring world value.

## External static points (origin `external`)

`simlab benchmark run --suite external-static --dataset uji-ble-db` (added by `import-external-ble-datasets`, needs the
converted dataset, see `EXTERNAL_DATA.md`) runs the same adapter and metric code on real static fingerprints of a public dataset.
Its result has `origin: external` and a label that names the dataset citation and says "not a measurement by the Indooro team";
temporal metrics are null; the replication unit is the evaluation point (`runs[].seed` = point index). Such a result is what
`--external-result` accepts for the `external-cross-check` audit check. The report of an external result never says SIMULATED.

## Metrics (authoritative; design D4)

Epoch grid of 1 Hz after a 5 s warm-up (`warmupS`), latest estimate at or before each epoch, truth interpolated.
Failed epoch: no estimate, an invalid one, or no beacon heard within the 2 s freshness window (the same for every
strategy, also for strategies that always emit a point). Per run: `failureRate`; error mean and type 7 P50/P75/P90/P95
over non-failed epochs; along- and cross-aisle error (mean, P90); the aisle partition `aisleCorrect`, `wrongAisle`,
`aisleUndecided`, `aisleFailed` over epochs whose truth cell is in an aisle segment of the derived spatial model (sums
to 1, always shown together; unlabelled cells such as cross aisles count as `undecided` for the estimate and are
excluded for the truth); `jumpRate` (successive valid pairs, also across outages, faster than 2.0 m/s); `standingJitter`
(windows standing for at least 8 s, first 3 s dropped); `timeToFirstFix` (raw tick stream); `recoveryTime` (after an
outage window, first run of 5 correct epochs); calibration of reported aisle probabilities (0.1 bins, expected calibration
error) and coverage of the stated spread radius. The hand-made vectors in `benchmark/vectors/metrics/*.json` are the
executable definition (`tests/bench/test_metric_vectors.py`); the Lab must pass the same vectors.

Aggregation (design D6): per cell (layout, scenario, world, strategy) over seeds mean, sd, min, max, `n`, a 95 % percentile
bootstrap interval (2000 resamples, seeded by `bootstrapSeed`) and `exploratory = true` when `n < 10`. Aggregates weight
cells equally; error percentiles are pooled over runs and bootstrapped by resampling whole runs; strategy comparisons are
paired per recording. Results of different origins are never merged (`report` exits 2).

`trilateration` and `weightedCentroid` report no aisle id, probability or spread radius, so their calibration columns are
empty (`n/a`, with count 0). A strategy that reports them (`gridBayes` later) fills them without a code change.

## Reading the report

The first lines name the origin ("SIMULATED ...") and the audit status. The headline shows, per strategy and gated metric,
the **worse of the `matched` and `mismatched` family** (never `matched` alone), with its interval. Per-scenario tables show
the number of seeds and all four aisle shares together. A cell with fewer than 10 seeds is listed under "Exploratory cells".
"No external real-data cross-check attached" means no `origin: external` result was given: the simulator cannot validate itself.

## Baseline and regression rule

`benchmark/baseline.json` holds, per gated suite (`smoke`, `scoring`) and pair of strategy id and pipeline revision, the
aggregates, the corpus hash, a `revision` integer and a `changeReason`; `BASELINE.md` has the report of the baseline run and one
history row per revision. `benchmark/regression-rule.json` lists the gated metrics and **provisional** tolerances (aisle-correct,
wrong-aisle, failure and jump rate 1.0 percentage point; P90 and P95 0.15 m; standing jitter 0.10 m; time to first fix 2.0 s;
recovery 3.0 s). `check` compares each (strategy, scenario) aggregate and the suite-level `mismatched` family aggregate.
A strategy without any baseline is `new` and not gated. A known strategy whose declared `pipelineRevision` differs from the
baseline exits 5, so a defect fix of the pipeline needs a new revision in `estimator-defaults.json` and a re-baseline.

Updating the baseline is an explicit, reviewed commit:

```bash
simlab benchmark baseline --from out/smoke/result.json --from out/scoring/result.json --reason "gridBayes added"
```

It increments `revision`, stores the reason and appends the history row. CI step `baseline-revision-check`
(`benchmark/check_baseline_revision.py`) fails a change of `baseline.json` against `origin/main` without a higher
`revision` and a non-empty `changeReason`.

## Anti-circularity checklist (AD-6)

Stored in every result under `audit.checks[]`: `blind-input`, `no-shared-parameters` (every strategy has declared defaults, no
scoring world value equals one, the package imports no estimator), `mismatch-margin` (each `mismatched` scoring cell differs from the
defaults by exponent 0.3, reference RSSI 4 dB, device offset 3 dB, position offset 2 m or measured-power shift 4 dB; provisional),
`held-out`, `families` (at least one `matched` and three `mismatched` scenarios), `external-cross-check` (`present` or `missing`) and
`labels`. A passing audit is necessary, not sufficient.

## What a benchmark number means

It says how the real Swift pipeline behaves on a simulated radio world that the team chose, relative to another build of the
same pipeline or another strategy on the same recordings. It does not say how accurate positioning is in a real store, it is
not a pilot result, and an improvement here without a real-data check is a hypothesis. When you quote a number, quote the label.

## Adding a strategy (for `add-grid-bayes-position-estimator` and later)

1. Register it in the Swift strategy registry (EP-05); `indooro-replay --help` then lists it.
2. Add an entry to `benchmark/estimator-defaults.json` with `pipelineRevision`, its default model parameters under the
   simulator names (`p1m_dbm`, `path_loss_n`, `shelf_loss_db_per_m`, `device.offsetDb`) and the Swift source and symbol.
   Without it the audit check `no-shared-parameters` fails ("no declared defaults for ...").
3. Add it to the `strategies` of the suites in `corpus.json` (the corpus hash changes), run, review, re-baseline with a reason.

Result schema: `benchmark/schema/indooro-benchmark-result-1.schema.json`; metric vectors: `benchmark/vectors/metrics/`.
