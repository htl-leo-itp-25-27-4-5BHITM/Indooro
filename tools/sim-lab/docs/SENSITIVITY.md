# Simulation sensitivity studies (`simlab sensitivity`)

`simlab sensitivity` varies **one design or hardware parameter over a range** (or two parameters on a grid), runs the same blind
pipeline as the benchmark for every level and reports how the aisle decision and the radio coverage react. Requirements:
`openspec/changes/add-simulation-sensitivity-studies/specs/simulation-sensitivity-studies/spec.md`; decisions: the change's `design.md`
(D1 to D9).

**Every artefact is SIMULATED**: `origin: simulated`, label "SIMULATED sensitivity study: model prediction on synthetic recordings, not a
measurement of the real system or of a real store." It shows the **local response around a stated base point**, not a forecast, and it
never says how a building behaves. The simulator and the estimators share a model family (AD-2 amendment): a curve shows how the estimator
reacts to the simulator's physics. Accuracy targets are not set here (AD-1).

## Commands

```bash
export INDOORO_REPLAY_BIN=/path/to/indooro-replay            # build: docs/BENCHMARK.md; not needed with --no-replay
simlab sensitivity list                                       # committed studies (tools/sim-lab/studies/*.json)
simlab sensitivity validate studies/*.json                    # every violation is listed; exit 2 when one file is invalid
simlab sensitivity run studies/density.json --out out/density --jobs 2          # result.json, levels.csv, run.json
simlab sensitivity run studies/density.json --out out/density-radio --no-replay # radio-only metrics, no Swift binary
simlab sensitivity report out/density                         # report.md next to result.json
```

`run` options: `--replay-bin PATH` (default `$INDOORO_REPLAY_BIN`), `--no-replay`, `--strategy ID` (repeatable, overrides the study),
`--jobs N` (results do not depend on it), `--max-runs N` (recording budget, default 2000), `--keep-going` (continue after a failed run, still exit 3),
`--work DIR` (default `$SIMLAB_WORK` or `tools/sim-lab/.work`, git-ignored), `--resamples N` (bootstrap, default 2000), `--verbose`.
Exit codes: 0 ok; 2 invalid input (study, unknown factor or strategy, budget exceeded, seed outside 2001 to 2999, recording origin other than
`simulated`, replay binary missing without `--no-replay`); 3 a generation or replay run failed (the message names factor, level, layout, scenario,
seed and strategy).

Files written: `result.json` (`indooro-sensitivity-result/1`, deterministic, no wall-clock time, no absolute path), `levels.csv` (first line is the
label as a `#` comment; one row per factor, level and strategy; pair grids add `grid.csv`) and `run.json` (timing, host, binary SHA-256: the only
file with wall-clock data). Equal study, package version, pinned numpy and replay binary give byte-identical `result.json` and `levels.csv`.

## Factors

Each factor is a function from a level to scenario overrides (`indooro_sim/sensitivity/factors.py`; the only module that knows simulator parameter
names). The evidence class is copied from the parameter registry (`simlab describe params`) at run time.

| factor | unit | what it changes | hard range | evidence class |
|---|---|---|---|---|
| `beaconSpacingM` | m | scenario `beacons = {plan: grid, spacingM: level}`; the report adds beacons per 100 m2 of walkable area from the plan actually produced | 3 to 20 | design choice (synthetic grid plan) |
| `txPowerShiftDb` | dB | world `p1m_dbm = base + level`; variant `follows` (default) lets the declared measured power follow, variant `stale` keeps it at the base value (`declared.measuredPowerDeltaDb["*"] = -level`) | -20 to +10 | `p1m_dbm`: literature, installed TX power unknown |
| `advIntervalS` | s | world `adv_interval_s` | 0.1 to 2.0 | `adv_interval_s`: assumption |
| `sigmaShadowDb` | dB | world `sigma_shadow_db` (slow, correlated in space) | 0 to 12 | `sigma_shadow_db`: external data |
| `sigmaFastDb` | dB | world `sigma_fast_db` (per packet) | 0 to 8 | `sigma_fast_db`: literature |

The committed studies stay inside the plausible ranges (`low`/`high`) of the parameter registry where it has one; the hard range is what keeps
the model meaningful for a custom study. Shadowing and fast fading are separate factors because they differ in time and space behaviour; a
combined noise factor would hide which of them hurts the aisle decision.

**Transmit power mapping (assumption).** One dB of transmit power is mapped to one dB of RSSI at 1 m (the datasheet curve in
`docs/engineering/research/beacon-signal/PARAMETERS.md` gives roughly 10 dB over the 0 to -12 dBm settings). A real beacon can differ, which is
why the `stale` variant exists: a mis-declared measured power is the more likely real mistake. The result carries this as `assumptionNote`; the
real TX-to-RSSI table is hardware fact TD-5.

**Advertising interval.** The simulator has only `loss_base` for packet loss; the interval acts through averaging and freshness. Collisions at
short intervals are not modelled and the report says so.

**Density.** Beacon ids are index based, so beacons of two spacings do not share random streams: differences to the base level use an independent
bootstrap and the report says "not common random numbers". All other factors keep the walker, the shadowing and the fading draws fixed across levels
(random streams are keyed by seed, name and beacon id), so their paired differences are meaningful.

## Writing a study (`indooro-sensitivity-study/1`)

Schema: `studies/schema/indooro-sensitivity-study-1.schema.json`, valid and invalid samples next to it. Unknown keys are errors.

```json
{"schema": "indooro-sensitivity-study/1", "id": "density", "description": "...",
 "base": {"layouts": ["builtin:demo-supermarket", "builtin:testroom"], "scenarios": ["standing", "straight", "aisle-change", "pause"], "world": "nominal"},
 "seeds": [2001, 2002, 2003, 2004, 2005, 2006, 2007, 2008, 2009, 2010], "strategies": ["trilateration", "weightedCentroid"],
 "factors": [{"id": "beaconSpacingM", "levels": [4, 6, 8, 12, 16], "baseLevel": 8}],
 "design": {"kind": "oat"}}
```

- 3 to 9 strictly increasing levels per factor, inside the hard range; `baseLevel` is one of them. All factors of the study sit at their base level at the
  base point, which is generated once and shared by every factor of a one-at-a-time study.
- `design.kind` `oat` varies each factor alone around the base point; `grid` takes exactly two factors and runs their full product. Full factorial designs over
  more factors are rejected (125000 and more runs, and 10 seeds cannot resolve the interactions).
- Seeds are a reserved range, 2001 to 2999 (1 to 30 seeds). The benchmark uses 1 to 10 (tuning) and 1001 to 1010 (scoring); a study never shares a seed with
  them. Fewer than 10 seeds make every cell `exploratory`.
- Scenarios: any catalogue ids. Committed studies use `standing`, `straight`, `aisle-change`, `pause`; fault scenarios (`beacons-dead`, ...) would confound a factor.
- Layouts: committed studies use the two tuning layouts (`builtin:demo-supermarket`, `builtin:testroom`), never the held-out generated layouts. A study over one
  layout says in every artefact that it is a sensitivity study only and that conclusions need several layouts.
- Optional `thresholds` (`{metric, op, value}`) only report the first level at which a descriptive rule stops holding. The committed studies carry none.
- `bootstrapSeed` defaults to 20261205.

Validation reports every violation (not only the first) before any recording is generated. The run budget (`--max-runs`, default 2000 recordings) is
checked first; one recording serves all strategies.

## Metrics and statistics

Positioning metrics are the benchmark's, unchanged (`compute_run_metrics`, definitions in `BENCHMARK.md`): the four aisle shares `aisleCorrect`,
`wrongAisle`, `aisleUndecided`, `aisleFailed` (always together), `failureRate`, `p90`, `jumpRate`, `timeToFirstFix`, `noFix`. Radio-only metrics
come from the recording's measurement lines without any estimator and work with `--no-replay`: per 1 s epoch after the warm-up, the number of distinct
beacons heard in the freshness window; `heardMedian`, `heard3Share` (share of epochs with at least 3 beacons) and `heardZeroShare`. A drop of the aisle-correct
rate that coincides with `heard3Share` falling is a coverage effect, not an estimator effect.

Per level: mean, standard deviation, minimum, maximum, `n` (seeds) and a 95 percent percentile bootstrap interval over seeds. The value of a seed is the equal-weight
mean over the (layout, scenario) cells. `p90` here is the mean over seeds of the per-run P90 (the benchmark pools errors across runs; this study keeps one value per run so
that the seed stays the replication unit). Each level also carries the paired difference to the base level (per layout, scenario and seed, then averaged per seed).
Per factor: `rangeEffect` (largest minus smallest level mean) and a monotonicity class (`increasing`, `decreasing`, `non-monotone`, `flat`; flat means every level mean lies
inside the base interval and the report says "no effect was detected within the swept range"). A non-monotone response is listed unsmoothed.

The **ranking** orders factors by the range effect of `wrongAisle` (ties by `aisleCorrect`). The range effect depends on the swept range: a wide range makes a factor look
important, so the table prints the range next to every effect and the ranking is only comparable for the ranges shown.

## Recordings and run times

Measured on the 4-core development machine with `--jobs 2` (shared with other jobs; the numbers are orders of magnitude, not benchmarks). One recording serves all strategies.

| study | design | recordings | with the real `indooro-replay` | `--no-replay` |
|---|---|---|---|---|
| `density` | oat, 1 factor x 5 levels | 400 | 100 s | 46 s |
| `tx-power` | oat, 1 x 5 | 400 | 106 s | not timed |
| `adv-interval` | oat, 1 x 5 | 400 | 113 s | not timed |
| `noise` | oat, 2 x 5 (base shared) | 720 | 226 s | not timed |
| `overview` | oat, 5 x 5 (base shared) | 1680 | 442 s | 186 s |
| `density-x-txpower` | grid 5 x 5 | 2000 | 480 s | not timed |

Each committed study uses 2 layouts x 4 scenarios x 10 seeds per condition (`overview.json`: 21 conditions x 80 = 1680, inside the default budget of 2000; `density-x-txpower.json`: 25 x 80 = 2000, exactly the budget). The results of these runs are committed under `studies/results/<id>/` (see the README there); the full commands are the `simlab sensitivity run studies/<id>.json --jobs 2 --out out/<id>` lines above.

## Model self-checks

`tests/sensitivity/test_model_plausibility.py` (no Swift): on `demo-supermarket`, scenario `straight`, 5 seeds, `heard3Share` is non-increasing as `beaconSpacingM` grows over 4, 6, 8, 12, 16 m and as `txPowerShiftDb` falls over 0, -6, -12, -18 dB. The zero-share check differs from the draft task: at -18 dB the model still hears a beacon in about 30 percent of the epochs (`heardZeroShare` about 0.70: `p1m_dbm` -84 dBm against a phone sensitivity of -95 dBm), so the bound 0.9 is checked at the factor's hard lower limit of -20 dB, where it is about 0.95. These are model checks, not claims about stores.

## Reading the report

1. The first lines are the label and "Local response around the base point, not a forecast."
2. Check the identity block (study, corpus and binary SHA-256, layout and seed counts, base world) and the evidence class of every varied parameter. An `assumption`
   parameter means the input range itself has no evidence yet.
3. Per factor table: the four aisle shares sum to 1; intervals that overlap the base interval are not distinguishable. Rows marked `exploratory` have fewer than 10 seeds.
4. A note "equal to the declared default of strategy X" means a swept level coincides with a model parameter that the estimator declares as its default
   (`benchmark/estimator-defaults.json`); the estimator is tuned to that value there. It is informational, not a gate.
5. The pair grid lists every cell; read interactions only where intervals clearly separate.

## What the tool does not show

- Not the real store, not a field result, not an accuracy target, not a pass or fail verdict and not a recommended beacon count; the report states this in a fixed sentence.
- Not a global sensitivity analysis: one-at-a-time and pair grids show the local response around the base point and one interaction at a time; they do not apportion variance
  (Morris or Sobol indices are an open question that needs a statistician's view).
- No new physics (AD-6: no ray tracing); only the five inputs above, nothing else is swept.
- Not a regression gate: results never read or write `benchmark/baseline.json`, carry `kind: sensitivity-study` and are rejected by `simlab benchmark check` (exit 2).
  Gating is EP-61, HTML reports EP-62.

## Boundary to `benchmark` and `plan-eval`

`simlab benchmark` scores strategies on a fixed corpus and gates a baseline. `simlab plan-eval` compares concrete beacon plans of one store under named worlds.
`simlab sensitivity` varies one design or hardware parameter over a continuous range for a strategy. It reuses the benchmark's replay adapter, blind copy
(`strip_for_estimator`), metrics and bootstrap generator read-only; it reads no plan CSV and imports neither `bench.regression` nor `bench.baseline` (a test scans the package).

## Addendum 2026-12-06: committed results refreshed after EP-04 (SIMULATED)

The committed results under `studies/results/` were produced with a replay binary built before EP-04 (`fix-positioning-pipeline-defects`, `trilateration-r2`, benchmark
baseline revision 2): sha256 `c5ab681ebd7e1fdcc561497655a7c607fa02a3f7623280a292fce75d776e8124`. All six studies were rerun unchanged (same study files, seeds, corpus, `--jobs 2`) with
an `indooro-replay` built from `eng/integration` after the EP-04 merge (`swift:6.2-noble`, static stdlib, as `.github/workflows/benchmark.yaml`): sha256
`2d6c5a83b11c8a6fae673c75f4a016e22caad267e57dbb8036397fd98322de1e`. `result.json`, `levels.csv`, `grid.csv` and `report.md` were replaced; only the replay SHA-256, the factor tables, the ranking and the
grid changed in `result.json`. The weightedCentroid rows are identical to the old ones in every study (maximum absolute difference 0 for aisleCorrect, wrongAisle, failureRate, p90 and jumpRate),
so the change is confined to `trilateration`. Everything here is `simulated`: model prediction on synthetic recordings, not a measurement of the real system or of a real store.

Headline (trilateration, `overview` base point: beaconSpacingM 8 m, 2 layouts x 4 scenarios x 10 seeds), old to new:

| metric | old | new |
|---|---|---|
| aisle correct | 0.062 | 0.088 |
| wrong aisle | 0.083 | 0.081 |
| failure rate | 0.623 | 0.493 |
| P90 (m) | 11.55 | 12.28 |
| jump rate | 0.188 | 0.192 |

`noise`, `tx-power` and `adv-interval` share a different base point (denser plan); there trilateration at the base level goes from aisle correct 0.242 to 0.287, wrong aisle 0.220 to 0.208, failure rate
0.210 to 0.071, P90 7.64 m to 8.14 m. The shapes of the responses (what rises or falls with a factor) are read per factor in the regenerated reports; absolute levels moved, so numbers quoted from the old
reports should be replaced by the new ones. The old files stay in git history (commit before this addendum). No threshold, estimator or simulator code was changed.
