## Why

Four places in the repository generate BLE RSSI with the same physics written down separately, each with its own constants and its own handling of the same terms. Audit 02 section 6 names it: "No single source of truth for a BLE channel model". Verified in the code:

| Place | Formula and constants | Terms present |
|---|---|---|
| `tools/sim-lab/indooro_sim/signal.py` (`SignalParams`, `path_loss_rssi`, `body_loss`, `ShadowField`, `SignalSimulator`) | `p1m` -65, `n` 2.3, `d0` 0.3 m, shadow 5 dB with `d_corr` 3 m, fast 3.5 dB, shelf loss per metre or per crossing, body loss, device and beacon offsets, sensitivity -95 dBm, 1 s ranging aggregation | log-distance, obstacle, body, spatial shadowing, fast fading, offsets, packet loss, sensitivity, aggregation |
| `tools/beacon-lab/src/data/synthetic.ts` (`generateSyntheticRun`, `defaultScenarioConfig`) | `trueRssiAt1m` -70, `truePathLossExponent` 2.6, floor `max(d, 0.1)`, i.i.d. noise 3 dB (2, 5, 8 per scenario), per-beacon bias, sensitivity -100 dBm, packet loss | log-distance, fast fading, offsets (bias), packet loss, sensitivity |
| `tools/beacon-lab/src/planning/simulate.ts` (`DEFAULT_SIM_MODEL`, the `mean[j]` line) | `rssiAt1m` -72, exponent 2.8, floor 0.1 m, noise 3 dB per (cell, epoch, beacon), `obstaclePenaltyDb` per crossed element (default 0), sensitivity -100 dBm | log-distance, obstacle (count model), fast fading, sensitivity |
| `scripts/field/make_synthetic_walk.py`, `make_synthetic_recordings.py` | `TX_POWER_AT_1M` -59, `PATH_LOSS_EXPONENT` 2.2, floor 0.3 m, sigma 2.5 dB (7.0 in one rehearsal), `HEAR_RANGE_M` 14 | log-distance, fast fading |

`add-simulation-lab-core` (EP-08) promotes the first row to a tested package with a parameter registry, but its design leaves the other three untouched. The result after EP-08 is still three independent re-implementations. Concrete costs:

- The same words mean different things: `shadowingStdDb` in the lab and `rssi_sigma_db` in the field scripts are per-packet i.i.d. noise, which the sim-lab model calls `sigma_fast` and keeps separate from the spatially correlated `sigma_shadow`. Numbers from the lab's "shadowing" cannot be compared with the simulator's.
- The floor distance differs (0.1 m, 0.3 m), the rounding of the integer RSSI differs (JavaScript `Math.round` rounds half up, Python `round` rounds half to even), the sensitivity differs (-100 or -95 dBm). Nothing documents or tests this.
- `add-crowd-and-body-shadowing-simulation` (EP-59) and every later sensitivity study need to change the channel in one place; today they would have to change four.

## What Changes

- New top-level directory `channel/` (same pattern as `spatial/`): normative description of the generator-side channel model, named parameter profiles, conformance vectors, a standard-library Python reference and its runner. The deterministic part of the model (mean RSSI from distance, obstacle loss, body loss, offsets, sensitivity cut, rounding rule) is pinned by hand-derived vectors; the stochastic terms are pinned by moment checks with stated tolerances. No bit-identity across languages is claimed for random draws.
- Named profiles in `channel/profiles/indooro-channel-profiles.json` (schema `indooro-channel-profiles/1`): `sim-default` (exported from the EP-08 registry, drift-checked), `lab-synthetic`, `lab-placement`, `field-testroom`. The legacy numbers stay as profiles with source class `assumption` and a reason; they are not silently replaced by `sim-default`.
- `tools/sim-lab`: a test runs the vectors against `indooro_sim.signal`; a drift test compares `sim-default` with the registry.
- `tools/beacon-lab`: new `src/channel/` module (model functions, profile loader, vector test). `data/synthetic.ts` and `planning/simulate.ts` call it instead of their inline formula; their output stays byte-identical (golden test written first).
- `scripts/field`: the two synthetic generators read their constants from the `field-testroom` profile; their output stays byte-identical (golden hashes written first; the walk output equals the committed fixture, the rehearsal recordings are not committed, so they are pinned by a sha256 table).
- Documentation of each generator's modelled terms (a generator declares what it does not model) and a CI workflow `.github/workflows/channel-model.yaml`.

## Capabilities

### New Capabilities
- `ble-channel-model`: shared channel model description, profiles, conformance vectors, statistical conformance, generator declarations, generator/estimator separation.

### Modified Capabilities
- none. `simulation-lab` (EP-08) keeps owning the simulator's parameter registry and observation chain; this change adds a conformance test against it, not a requirement.

## Impact

- New: `channel/**`, `.github/workflows/channel-model.yaml`. Changed: `tools/sim-lab/tests/` (new tests only; no change of `signal.py` behaviour), `tools/beacon-lab/src/channel/**`, `tools/beacon-lab/src/data/synthetic.ts`, `tools/beacon-lab/src/planning/simulate.ts` and their tests, `scripts/field/make_synthetic_walk.py`, `scripts/field/make_synthetic_recordings.py` and their test, docs `tools/beacon-lab/docs/SYNTHETIC_DATA.md`, `tools/beacon-lab/docs/PLACEMENT_SIMULATION.md`.
- Dependencies: hard EP-08 (needs `params.py`, `rng.py`, tests directory and `sim-lab.yaml`). Soft EP-03 and EP-11: this change edits `scripts/field` (recording lane, EP-03 in progress edits the parsers there) and `tools/beacon-lab` (lane `beaconlab`, EP-11). Task groups 4 and 5 start only while no change of that lane is in progress; groups 1 to 3 do not touch those lanes. Consumers: EP-59 (body shadowing and crowds extend `channel/`), EP-26 (sweeps use profiles).
- Shared files that can conflict: `tools/beacon-lab/src/data/synthetic.ts` (EP-03 adds origin handling in `tools/beacon-lab/src/data`, EP-11 reads it), `scripts/field/make_synthetic_recordings.py` (EP-03 emits recording/3 there). Keep edits to the lines that hold the formula.
- Cloud class 1: everything runs on Linux (Python standard library, pytest from EP-08, Node and Vitest for the lab).
- NOT in this change: new physics (body, crowd, temporal correlation, multipath), changes to estimator defaults (`DEFAULT_PATH_LOSS`, `StabilizedNavigationConfig`, Swift `PositioningPipeline`; AD-6 forbids sharing parameter objects between generator and estimator), `Beacons/test_distance.js` and `Beacons/*` (a distance-from-RSSI helper of the old scanner prototype, an estimator-side constant, not a generator), replacing the committed Swift fixtures, a cross-language random stream, any claim that a profile is measured.
