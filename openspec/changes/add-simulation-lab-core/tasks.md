## 0. Preconditions

- [ ] 0.1 Confirm `define-spatial-store-model` is merged: `ls spatial/vectors/*.json` and `ls openspec/specs/spatial-store-model openspec/changes/define-spatial-store-model 2>/dev/null` (the vectors must exist; the spec exists in one of the two places). If not merged, stop and report BLOCKER (vector and aisle tests cannot be green).
- [ ] 0.2 Confirm `extend-recording-format-provenance` is merged: `ls recording/schema/indooro-recording-3.schema.json` and `ls recording/schema/samples`. If missing, stop and report BLOCKER.
- [ ] 0.3 Record the starting state: `git log -1 --format=%H`, `python3 --version` (must be >= 3.11), `ls tools/sim-lab tools/sim-lab/indooro_sim`, `ls docs/engineering/research/beacon-signal` (expected: `PARAMETERS.md` is absent; the parameter table is created by this change from `docs/engineering/research/ble-signal-literature.md`).
- [ ] 0.4 Create branch `eng/add-simulation-lab-core`; run `npx -y @fission-ai/openspec@1.3.1 validate add-simulation-lab-core --strict`.

## 1. Packaging and baseline of the prototype

- [ ] 1.1 Add `tools/sim-lab/pyproject.toml` (name `indooro-sim-lab`, `requires-python >=3.11`, packages `indooro_sim`, console script `simlab = indooro_sim.cli:main`, extras `proto`, `experiments`, `dev`) and `tools/sim-lab/constraints.txt` with exact versions resolved on a clean venv (`pip install numpy pytest jsonschema && pip freeze`). Result: `pip install -c tools/sim-lab/constraints.txt -e "tools/sim-lab[dev]"` works.
- [ ] 1.2 Add `tools/sim-lab/tests/test_packaging.py` (every dependency pinned, no network: monkeypatch `socket.socket`) and a smoke test that imports `indooro_sim` and runs the existing prototype `ShadowField` (baseline before refactoring).
- [ ] 1.3 Add `tools/sim-lab/README.md` (purpose, install, `simlab` examples, "all outputs are simulated"); keep it short, details go to `docs/MODEL.md`.
- [ ] 1.4 Add module notices ("research prototype, not the iOS implementation", `PROTOTYPE = True`) to `indooro_sim/estimators.py` and `indooro_sim/metrics.py`; add `extras` note to both experiments' docstrings.

## 2. Spatial model and layout (tests first)

- [ ] 2.1 Write `tests/test_spatial_vectors.py` that loads every `spatial/vectors/*.json` and compares blocked cells, walkable cells, components and aisle segments (ids, orientation, cells) with `indooro_sim.spatial.derive(layout, cell_size)`; expect failure until 2.2 exists.
- [ ] 2.2 Implement `indooro_sim/spatial.py` following `spatial-store-model` exactly (rotated elements by exact rectangle at cell centres, per-type blocking rule, shelf access cells, aisle segments). Make the vector test pass.
- [ ] 2.3 Turn `layout.py::StoreGrid` into an adapter over `spatial.derive` (keep `walkable`, `walkable_cells`, `shortest_path`, `aisle_labels`, `crossings`, `blocked_length`); make `blocked_length` and `crossings` numpy-vectorised; add `tests/test_layout.py` (demo supermarket 40 x 60 loads, test room loads, A* deterministic tie-break).
- [ ] 2.4 Re-run `experiments/sprint_beacon_signal.py --quick` and `experiments/uji_library.py` (if data present) and record in MODEL.md changelog whether the vector-derived aisles change any reported number; do not rewrite committed research results in this change.

## 3. Parameters, randomness, signal model

- [ ] 3.1 Implement `indooro_sim/rng.py` (`STREAM_ID`, `stream(seed, name, *key)`) and `tests/test_rng.py` (same inputs same draws; adding a key does not change other keys' draws; no use of global state).
- [ ] 3.2 Implement `indooro_sim/params.py` (`ParamSpec`, `PARAMS`) with the table from design D9; check each default against `docs/engineering/research/ble-signal-literature.md` sections 1 and 3; move defaults that lie outside every cited range into range or reclassify as `assumption`; implement the registry self-check (literature-class default inside a cited range).
- [ ] 3.3 Refactor `signal.py` to build `SignalParams` from the registry, draw shadow fields, unit offsets, element extras and packet noise from `rng.stream` keyed by beacon id (D5), add the AR(1) term `T_b(t)` (default off) and vectorise obstacle loss with the position-bucket cache (D3).
- [ ] 3.4 Implement `indooro_sim/observation.py`: 1 s aggregation, `accuracy` and `proximity` emulation (D4), receiver modes `ranging` and `rssi_packets`, declared measured power per beacon.
- [ ] 3.5 Write the statistical tests of design D12 in `tests/test_signal_statistics.py` (shadow autocorrelation, variance, path-loss slope, fast-fading std, packet-loss interval, sensitivity cut-off, aggregation); measure the standard errors once and write 4-standard-error tolerances next to each assertion.
- [ ] 3.6 Write `tests/test_determinism.py` (byte-identical rerun, seed changes output, beacon removal leaves other beacons' draws unchanged) and `tests/test_observation.py` (accuracy > 0 and finite for every ranging line, formula reference values for three RSSI/measured-power pairs, `wrong-measured-power` changes accuracy only).

## 4. Walkers, scenarios, recording writer

- [ ] 4.1 Implement walker generators of design D6 in `walker.py` on top of `spatial.py` (`stand`, `route`, `aisle_traverse`, `aisle_change`, `u_turn`, `pass_beacon`, `pause_tour`, `random_tour`, `sparse_area_walk`, error `E_WALK_NOT_WALKABLE`); `tests/test_walker.py` asserts walkability of every truth point and determinism.
- [ ] 4.2 Add `scenarios/schema/indooro-sim-scenario-1.schema.json`, `indooro_sim/scenario.py` (load, validate, resolve world/declared/events) and valid/invalid sample files under `tests/data/scenarios/`; `tests/test_scenario_schema.py` checks error paths for unknown keys.
- [ ] 4.3 Write the 13 catalogue files `scenarios/*.json` and the world sets `scenarios/worlds/{nominal,pessimistic,optimistic}.json` (values at middle/low/high of the registry ranges); `tests/test_catalogue.py` generates all on `builtin:demo-supermarket` and `builtin:testroom`.
- [ ] 4.4 Implement `indooro_sim/recording.py` (D10): session/layout/measurement/truth lines, parameter hash, replay layout writer, companion `world.json`; read the recording-3 schema and samples first and adapt field names to it.
- [ ] 4.5 Add `tests/test_recording.py`: schema validation of every generated catalogue file with `jsonschema`, `origin == simulated`, parameter hash changes with `n`, layout beacon ids equal measurement beacon names, no `x`/`y` in measurement lines.
- [ ] 4.6 Add the golden-digest test (`straight`, seed 1, testroom) and the performance test (300 s, 40 beacons, budget 10 s, marked provisional; print the measured time).

## 5. CLI

- [ ] 5.1 Implement `indooro_sim/cli.py` with `generate`, `describe scenarios|params|limits`, `validate` and exit codes 0/2/3 (D11); `tests/test_cli.py` runs each command through `subprocess` and checks exit codes, error messages and byte-identical reruns.
- [ ] 5.2 Assert `import indooro_sim.cli` does not import `indooro_sim.estimators` (`tests/test_cli.py`).

## 6. Documentation

- [ ] 6.1 Generate `docs/MODEL.md` with `simlab describe params --markdown` plus hand-written sections: model equations, observation chain, scenario catalogue, anti-circularity note ("declared vs world"), changelog, and "What the simulator cannot represent" (D13); add `tests/test_model_doc.py` (drift and required limit items).
- [ ] 6.2 Update `tools/sim-lab/README.md` with the quick start (`simlab generate straight --seed 1 --out /tmp/x`) and a pointer to the benchmark change.
- [ ] 6.3 Do not edit `docs/engineering/*` (owned by the program lead); state in the PR description that the missing `docs/engineering/research/beacon-signal/PARAMETERS.md` is superseded by `tools/sim-lab/docs/MODEL.md`, and fix the dangling references in the docstrings of `signal.py` and `experiments/sprint_beacon_signal.py` to point to `tools/sim-lab/docs/MODEL.md`.

## 7. CI

- [ ] 7.1 Add `.github/workflows/sim-lab.yaml` (ubuntu-24.04, Python 3.12, paths `tools/sim-lab/**`, `spatial/vectors/**`, `recording/schema/**`, `.github/workflows/sim-lab.yaml`; install with constraints; `pytest tools/sim-lab/tests`; MODEL.md drift step; concurrency group like `field-tools.yaml`).
- [ ] 7.2 Push the branch, open the PR, confirm the workflow is green on the PR.

## 8. Verification and hand-over

- [ ] 8.1 Run `pytest tools/sim-lab/tests -q` and `simlab generate straight --seed 1 --out $(mktemp -d)` twice and diff the outputs.
- [ ] 8.2 Run `npx -y @fission-ai/openspec@1.3.1 validate add-simulation-lab-core --strict` and `validate --all --strict`.
- [ ] 8.3 Tick the finished checkboxes in this file; write the PR status note (what was built, measured generation time, tolerances chosen, defaults changed in task 3.2, open questions); commit in small logical steps on branch `eng/add-simulation-lab-core` and push after each step.
- [ ] 8.4 (Mensch: team) Review the parameter classification in `docs/MODEL.md`; decide whether the first real recording from the field day is used to check the `accuracy` emulation (see design Open Questions).
