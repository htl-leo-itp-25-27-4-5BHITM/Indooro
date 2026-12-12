## Why

The existing synthetic positioning fixtures share assumptions with the estimators, and the program has no reproducible way to produce realistic BLE observations for the real Swift estimators (audit 01 D9, audit 02 section 1 and 9). Four independent generators with different physics exist: `tools/beacon-lab/src/data/synthetic.ts` (A -70 dBm, n 2.6, i.i.d. noise), `scripts/field/make_synthetic_walk.py` and `make_synthetic_recordings.py` (A -59, n 2.2), the lab placement simulator (A -72, n 2.8) and `Beacons/test_distance.js` (A -58, n 2.5). None models time- or space-correlated shadowing, body shadowing, shelf attenuation, device offsets, advertising interval or the roughly 1 Hz CoreLocation ranging aggregation, and the walkers are hard-coded to one demo market.

The research prototype `tools/sim-lab/` (package `indooro_sim`: `signal.py`, `layout.py`, `walker.py`, `estimators.py`, `metrics.py`, experiments) contains a better model (Gudmundson shadow field, shelf loss along the direct line, body loss, offsets, advertising interval, 1 s ranging aggregation) but has no packaging, no tests, no scenario files, no recording writer and no CLI. Its docstring points to `docs/engineering/research/beacon-signal/PARAMETERS.md`, which supplies the starting parameter table for MODEL.md. The accompanying `RESULTS.md` documents the experiments.

A second finding drives the design: the real pipeline consumes CoreLocation `accuracy` (distance in metres) as its primary distance source for `ranging` lines and silently drops a ranging callback without a positive `accuracy` (`BeaconMeasurementStore.recordRanging`, guard `accuracy.isFinite, accuracy > 0`). A simulator that only emits RSSI would exercise only the fallback path (-72 dBm / n 2.8), not the path the app uses.

## What Changes

- Promote `tools/sim-lab` to a maintained Python package `indooro-sim-lab` (`pyproject.toml`, pinned dependencies, Python >= 3.11, Linux, offline, console script `simlab`).
- Signal model in `indooro_sim/signal.py` with a parameter registry: every parameter carries a value, unit, plausible range and a source class `literature` | `external_data` | `assumption` with reference ids; `docs/MODEL.md` is generated from the registry and checked for drift.
- Emulation of the iOS observation chain: per-packet RSSI, 1 s ranging aggregation, CoreLocation-style `accuracy` and `proximity` derived from the aggregated RSSI and the beacon's declared measured power (labelled assumption), optional CoreBluetooth-style per-packet `rssi` source.
- Deterministic seeding with named random streams; per-beacon streams keyed by beacon id so adding or removing a beacon does not change other beacons' draws.
- Scenario files (`indooro-sim-scenario/1`, JSON + JSON Schema): layout reference, beacon plan, declared beacon configuration, walker, device profile, world parameters, failure events. Catalogue of 13 scenarios (standing, straight, aisle change, U-turn, pass a beacon, pause, sparse area, beacons dead, mis-placed beacon, wrong measured power, device offset, crowd/body, slow interval).
- Walkers on the derived spatial model (aisle segments and walkable cells from `spatial-store-model` vectors), replacing the private grid derivation in `layout.py`.
- Recording writer: `indooro-recording/3` with `session.origin = simulated`, `source` (simulator name, version, seed, parameter hash), `beacons[]` (declared configuration), continuous 1 Hz `truth`, plus a replay layout file with beacon elements.
- CLI `simlab generate|describe|validate`; unit tests including statistical tests (shadowing autocorrelation, path-loss slope, packet-loss rate, determinism); workflow `.github/workflows/sim-lab.yaml`; `README.md`, `docs/MODEL.md` with an explicit "what the simulator cannot represent" section.
- Existing research estimators in `estimators.py` and the two experiments stay, relabelled as prototypes; they are not a data source for any benchmark claim.

## Capabilities

### New Capabilities
- `simulation-lab`: packaging, signal model and parameter provenance, determinism, scenario files and catalogue, walkers, recording output, CLI, declared limits.

### Modified Capabilities
- none (the recording format is owned by `extend-recording-format-provenance`, the spatial rules by `define-spatial-store-model`).

## Impact

- New and changed files under `tools/sim-lab/` (`pyproject.toml`, `indooro_sim/*`, `scenarios/`, `tests/`, `docs/`, `README.md`), new `.github/workflows/sim-lab.yaml`. No change to product code, backend, admin UI or the lab.
- Depends on `define-spatial-store-model` (vectors `spatial/vectors/*.json`, algorithm for aisle segments) and `extend-recording-format-provenance` (schema `recording/schema/indooro-recording-3.schema.json`). Consumed by `add-positioning-benchmark-harness`, `import-external-ble-datasets` (calibration against the model) and `evaluate-beacon-plans-by-simulation`.
- Cloud class 1 (fully on Linux). The model is validated against literature and external data only; validation against the first real recording is a later human task (see design, Open Questions).
- Out of scope: running Swift estimators (harness change), metrics (harness change), dataset converters, ray tracing, any claim of real accuracy.
- Coordination: `tools/sim-lab/indooro_sim/layout.py` and `experiments/*.py` are also edited by `define-spatial-store-model` (Python vector runner) and `import-external-ble-datasets`; agree on module names `spatial.py` (this change) and `datasets/` (dataset change). `.github/workflows/` receives a new file only.
