## Why

The program must decide how many beacons a store needs, which transmit power and advertising interval to order, and how much radio noise a positioning strategy can tolerate, before any hardware is bought or mounted (AD-6, AD-9; open hardware facts in `backlog.yaml` TD-5). Today there is no tool that answers "what happens to the aisle-correct rate if I change one of these":

- Five parameters that decide aisle accuracy are assumptions without measurement: shelf loss, decorrelation distance, advertising interval, transmit power and iPhone device offset (`docs/engineering/research/beacon-signal/PARAMETERS.md`, section "Consequences"). The same file states the intended use of the simulator: "to test how sensitive a method is to each unknown parameter. Each unknown is varied in the experiments instead of fixed."
- The only sweeps that exist are two hand-written research scripts, `tools/sim-lab/experiments/sprint_beacon_signal.py` and `tools/sim-lab/experiments/uji_library.py`, with Python prototype estimators and the prototype metric function `tools/sim-lab/indooro_sim/metrics.py::evaluate` (denominator excludes failed epochs, audit 02 section 1). Their results (`docs/engineering/research/beacon-signal/RESULTS.md`, `sprint_simulation_results.json`) cannot be reproduced through a command, are not run on the real Swift estimators and are not labelled in a machine-readable way.
- `add-simulation-lab-core` (EP-08) provides named world files (`nominal`, `pessimistic`, `optimistic`) and a parameter registry with `low`/`high` ranges; `add-positioning-benchmark-harness` (EP-09) provides the blind runner, the AD-1 metrics and the bootstrap statistics. Neither defines a continuous one-parameter sweep, a study file, or a report that ranks parameters by their effect. `add-simulation-lab-core` D8 says only that "benchmark and plan-evaluation changes sweep worlds by name".
- Sweeps are easy to misread. A curve that rises with beacon density on one layout and one seed looks like a result. AD-6 already says that a one-layout study "is labelled a sensitivity study only"; it needs a tool that enforces that wording, keeps the study seeds away from the tuning and scoring seeds, and never writes into `benchmark/baseline.json`.

## What Changes

- New CLI group `simlab sensitivity list|validate|run|report` in `tools/sim-lab`.
- Study file format `indooro-sensitivity-study/1` (JSON Schema, valid and invalid samples): base scenario set, layouts, base world, seeds, strategies, and a list of factors with explicit levels.
- Factor registry `indooro_sim/sensitivity/factors.py` with exactly these factors in the first version, each mapped to a verified simulator input:
  - `beaconSpacingM` (beacon density): scenario `beacons.spacingM` of the grid plan (`plan_beacons_grid`), reported also as beacons per 100 m2 of walkable area.
  - `txPowerShiftDb` (transmit power): shift of world `p1m_dbm`; variant `declared: follows|stale` decides whether the declared measured power follows the shift (calibrated beacons) or stays at the base value (`declared.measuredPowerDeltaDb`).
  - `advIntervalS`: world `adv_interval_s`.
  - `sigmaShadowDb` and `sigmaFastDb`: world `sigma_shadow_db`, `sigma_fast_db` (the "noise" factors, kept separate because they differ in time and space behaviour).
- Designs: one-at-a-time (OAT) around a named base point, and two-factor grids for named pairs (for example density x TX power). Full factorial over more than two factors is rejected (D3).
- Radio-only metrics computed from the generated recording without any estimator: median number of beacons heard per epoch, share of epochs with at least 3 beacons heard in the freshness window, share of epochs with zero beacons. They need no Swift binary (`--no-replay`).
- Positioning metrics reuse the benchmark: aisle four-way partition, failure rate, P90 error, jump rate (EP-09 `compute_run_metrics`), with run-level bootstrap intervals over seeds and paired differences to the base level.
- Result `indooro-sensitivity-result/1` (JSON Schema), Markdown report and CSV per factor. Every artefact has `origin: simulated`, the label "SIMULATED sensitivity study: model prediction on synthetic recordings, not a measurement", the corpus identity, the list of layouts and seeds, and a per-factor monotonicity flag and range effect used for ranking.
- Four committed studies in `tools/sim-lab/studies/`: `density.json`, `tx-power.json`, `adv-interval.json`, `noise.json`, plus `overview.json` (OAT over all factors) and `density-x-txpower.json` (pair grid).
- Guard rails: study seeds are a reserved range disjoint from the benchmark's tuning and scoring seeds; the command never reads or writes `baseline.json`; a run budget (`--max-runs`, default 2000) rejects accidental explosions; a report cannot be produced from mixed origins.

## Capabilities

### New Capabilities
- `simulation-sensitivity-studies`: study file, factor registry, designs, radio-only and positioning metrics per level, result and report format, labelling, seed isolation and budget.

### Modified Capabilities
- none. `positioning-benchmark` (EP-09) and `simulation-lab` (EP-08) are only used through their public functions; no requirement of either is changed.

## Impact

- New files under `tools/sim-lab/`: `indooro_sim/sensitivity/{study,factors,design,radio_metrics,runner,aggregate,report}.py`, `studies/*.json`, `studies/schema/*`, `tests/sensitivity/*`, `docs/SENSITIVITY.md` (under `tools/sim-lab/`). `indooro_sim/cli.py` gets one new subcommand group. No product code, backend, admin-ui, Swift or workflow change.
- Depends on `add-simulation-lab-core` (EP-08: scenarios, `SignalParams` registry, world files, `generate`) and `add-positioning-benchmark-harness` (EP-09: `bench.runner`, `bench.replay_adapter`, `bench.metrics.compute_run_metrics`, `bench.stats`). Transitively on `extend-recording-format-provenance` (EP-03) and, for replay, on `port-navigation-core-to-linux` and `add-positioning-strategy-interface`. Soft: `unify-ble-channel-model` (EP-25) may rename or restructure signal parameters; the factor registry is the single place to adapt.
- Boundary to `evaluate-beacon-plans-by-simulation` (EP-17): EP-17 compares concrete beacon plans of one store under named worlds; this change varies one design or hardware parameter over a continuous range for a strategy. EP-17 does not sweep parameters and this change does not read plan CSV files. Both reuse the benchmark runner. Boundary to the later `add-benchmark-report-generator` (EP-62): that change produces HTML for benchmark runs; this one writes Markdown and CSV only.
- Shared files that can conflict: `tools/sim-lab/indooro_sim/cli.py` (EP-09 and EP-17 also add subcommands: each adds its own group, merge order does not matter), `tools/sim-lab/README.md` (one paragraph). Lane `simlab` (one writing session at a time).
- Cloud class 1: implementable and testable on Linux. All Python tests run with the stub replay binary of EP-09 (`tests/bench/stub_replay.py`) or with `--no-replay`; one optional integration test runs when `INDOORO_REPLAY_BIN` is set. No Flyway migration, no new runtime dependency (numpy and the packages EP-08 and EP-09 already pin; `jsonschema` in the `dev` extra).
- Out of scope: tuning estimators, accuracy targets, decisions about the default strategy, global sensitivity indices (Sobol, Morris), sweeping parameters other than the six listed, an HTML report or Lab view, a CI gate (EP-61 owns regression gates), plan optimisation (EP-60), crowd simulation (EP-59), and any statement about the real store. Numbers from this tool say how the model reacts, not how the building behaves.
