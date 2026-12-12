# simulation-lab Specification

## Purpose
Research tooling in `tools/sim-lab` (Python package `indooro-sim-lab`, command `simlab`): a deterministic BLE signal simulator that turns a layout, a beacon plan, a walker and a radio world into `indooro-recording/3` files with `origin: simulated`. Its parameters are literature values or assumptions; no output is a measurement or an accuracy claim for a real store. It is not part of the product.
## Requirements
### Requirement: Simulation lab is an installable, offline, pinned Python package
The repository SHALL contain `tools/sim-lab/pyproject.toml` defining the package `indooro-sim-lab` for Python 3.11 or newer with the console script `simlab`, and `tools/sim-lab/constraints.txt` pinning every runtime and test dependency to an exact version. Installing with `pip install -c tools/sim-lab/constraints.txt -e "tools/sim-lab[dev]"` and running `pytest tools/sim-lab/tests` SHALL succeed on Linux without network access. No module SHALL open a network connection at import time or while generating a recording.

#### Scenario: Clean install on Linux
- **GIVEN** a Linux runner with Python 3.12 and no network after dependency installation
- **WHEN** `pytest tools/sim-lab/tests` runs
- **THEN** all tests pass and the test that replaces `socket.socket` with a function raising an error reports no connection attempt

#### Scenario: Unpinned dependency
- **GIVEN** a dependency listed in `pyproject.toml` that has no exact entry in `constraints.txt`
- **WHEN** the test `tests/test_packaging.py` runs
- **THEN** it fails and names the dependency

### Requirement: Every model parameter has a value, a range and a source class
The signal model SHALL be configured only through a parameter registry in which every parameter has a value, unit, plausible range, a source class from exactly {`literature`, `external_data`, `assumption`} and at least one reference id (a literature reference or dataset id from `docs/engineering/research/ble-signal-literature.md` or `ble-datasets.md`, or the text "none found" for assumptions). `simlab describe params` SHALL print the registry as JSON or Markdown, and the parameter table in `docs/MODEL.md` SHALL match the generated Markdown. The table SHALL be based on `docs/engineering/research/beacon-signal/PARAMETERS.md` and mark each parameter as swept or fixed for each experiment.

#### Scenario: Parameter table
- **WHEN** `simlab describe params --format json` runs
- **THEN** every entry has non-empty `value`, `unit`, `low`, `high`, `sourceClass` in the allowed set and a non-empty `refs` list

#### Scenario: Documentation drift
- **GIVEN** a parameter default changed in `params.py` without regenerating `docs/MODEL.md`
- **WHEN** `tests/test_model_doc.py` runs
- **THEN** the test fails and prints the differing lines

#### Scenario: Default outside every cited range
- **GIVEN** a parameter whose source class is `literature` and whose default lies outside all cited ranges
- **WHEN** the registry self-check runs
- **THEN** the check fails and names the parameter

### Requirement: Signal model terms are implemented as specified
For every received packet the simulator SHALL compute RSSI as `p1m - 10 n log10(max(d, d0)) - L_shelf - L_body + S + T + F + offset_device + offset_unit + extra`, where `S` is a per-beacon spatially correlated Gaussian field with exponential autocorrelation, `T` an optional per-beacon AR(1) term (off by default), `F` independent Gaussian per packet, and SHALL drop a packet when its value is below `sensitivity_dbm`, when a Bernoulli draw with probability `loss_base` succeeds, or when the beacon is dead at that time. Packets SHALL be generated every `adv_interval_s` plus a uniform delay of 0 to 10 ms.

#### Scenario: Path-loss slope without randomness
- **GIVEN** `sigma_shadow_db = 0`, `sigma_fast_db = 0`, no obstacles, no body loss, no offsets, `loss_base = 0`
- **WHEN** RSSI is sampled at 1 m to 20 m distance
- **THEN** the RSSI at 1 m equals `p1m` and the least-squares slope against `log10(d)` equals `-10 n` within 1 percent

#### Scenario: Shadowing autocorrelation
- **GIVEN** at least 2000 independently seeded shadow fields with `sigma_shadow_db = 5` and `d_corr_m = 3`
- **WHEN** the empirical correlation of field values is computed at lags 0.5, 1, 2 and 4 m
- **THEN** each value is within the recorded tolerance (4 standard errors) of `exp(-lag / 3)` and the empirical variance is within tolerance of 25 dB^2

#### Scenario: Packet loss and sensitivity
- **GIVEN** `loss_base = 0.1` and a static receiver close to a beacon
- **WHEN** at least 5000 packet slots are simulated
- **THEN** the received share lies inside the 99 percent binomial interval around 0.9, and no received RSSI is below `sensitivity_dbm`

#### Scenario: Shelf attenuation on the direct line
- **GIVEN** a beacon and a receiver separated by one shelf element of 2 m depth and `shelf_loss_db_per_m = 2`, `shelf_loss_var_db = 0`
- **WHEN** the mean RSSI is computed with and without the shelf
- **THEN** the difference is 4 dB, and it is 0 dB when the obstacle model is `none`

### Requirement: Ranging output emulates the iOS observation chain
In receiver mode `ranging` the simulator SHALL aggregate packets per beacon and 1 s window into one integer RSSI (mean of the window's packets, rounded), SHALL emit no line for a window without packets, and SHALL attach to every emitted `measurement` line a positive `accuracy` in metres and a `proximity` class computed from the aggregated RSSI and the beacon's declared measured power by the formulas of the registry parameters (`acc_*`, proximity thresholds), so that the Swift pipeline accepts the line. In receiver mode `rssi_packets` the simulator SHALL emit one `source: rssi` line per received packet without `accuracy`.

#### Scenario: Pipeline-valid ranging line
- **GIVEN** a generated recording in mode `ranging`
- **WHEN** every `measurement` line with `source: ranging` is checked
- **THEN** `rssi < 0`, `accuracy` is finite and greater than 0, and `proximity` is one of `immediate`, `near`, `far`

#### Scenario: Silent window
- **GIVEN** a beacon that is dead from 60 s to 120 s
- **WHEN** the recording is generated
- **THEN** it contains no `measurement` line for that beacon with `t` between 60 s and 120 s after the start

#### Scenario: Wrong declared measured power
- **GIVEN** the scenario `wrong-measured-power` with a declared shift of +6 dB
- **WHEN** it is generated with the same seed as the scenario `straight`
- **THEN** the `rssi` values of both recordings are equal while the `accuracy` values differ

### Requirement: Generation is deterministic and beacon-independent
For identical scenario, seed, package version and pinned dependencies, `simlab generate` SHALL produce byte-identical recording, layout and world files. Random streams SHALL be derived from the seed, a stream name and a stable key (beacon id), so adding or removing a beacon SHALL NOT change the RSSI draws of any other beacon, and a different seed SHALL produce a different recording. The simulator SHALL NOT read the wall clock or global random state.

#### Scenario: Byte-identical rerun
- **WHEN** `simlab generate straight --seed 1 --out A` and the same command with `--out B` run
- **THEN** every file in `A` is byte-identical to its counterpart in `B`

#### Scenario: Removing a beacon
- **GIVEN** a beacon plan with beacons `SIM01` to `SIM08` and a second plan without `SIM05`
- **WHEN** both generate with the same seed and walker
- **THEN** the fast-fading, shadowing and packet-loss draws of `SIM01` to `SIM04` and `SIM06` to `SIM08` are identical, so their `measurement` lines are equal

#### Scenario: Seed changes output
- **WHEN** the same scenario runs with seeds 1 and 2
- **THEN** the recordings differ while their walker truth lines are equal

### Requirement: Scenario files are validated and separate what the estimator is told from what the radio does
A scenario file SHALL conform to `indooro-sim-scenario/1` (JSON Schema `tools/sim-lab/scenarios/schema/indooro-sim-scenario-1.schema.json`) with the blocks `layout`, `beacons`, `declared`, `walker`, `device`, `world`, `events`. `declared` SHALL change only what the recording exposes to an estimator (beacon positions, measured power), `world` SHALL change only the radio and propagation parameters, and an unknown key SHALL be an error. `simlab validate` SHALL exit 2 with the offending JSON path for an invalid file.

#### Scenario: Mis-placed beacon
- **GIVEN** a scenario with `declared.positionOffsetsM` of [3, 0] for `SIM03`
- **WHEN** it is generated
- **THEN** the replay layout file contains `SIM03` at the true position plus 3 m in x, while the RSSI of `SIM03` follows the true position

#### Scenario: Unknown key
- **GIVEN** a scenario file with the key `world.pathLossExp`
- **WHEN** `simlab validate` runs
- **THEN** it exits with code 2 and prints the JSON path `world.pathLossExp`

### Requirement: The scenario catalogue covers the defined behaviours
The package SHALL ship the scenarios `standing`, `straight`, `aisle-change`, `u-turn`, `pass-beacon`, `pause`, `sparse-area`, `beacons-dead`, `misplaced-beacon`, `wrong-measured-power`, `device-offset`, `crowd-body` and `slow-interval`, and the world sets `nominal`, `pessimistic`, `optimistic` whose values lie at the middle, low and high end of the parameter ranges. Each catalogue scenario SHALL generate without error on the demo supermarket (`backend/indooro_server/src/main/resources/default-layout.json`) and on the test room layout.

#### Scenario: All scenarios generate
- **WHEN** the test iterates all catalogue scenarios and both built-in layouts with seed 1
- **THEN** each run exits with code 0 and its recording validates against `recording/schema/indooro-recording-3.schema.json`

#### Scenario: Pause scenario has standing windows
- **WHEN** `pause` is generated
- **THEN** the truth track contains at least 5 windows of at least 8 s in which the position does not change

### Requirement: Walkers move only on the derived walkable space
Walkers SHALL be generated from the derived spatial model (walkable cells, connected components, aisle segments with stable ids as specified by `spatial-store-model`), SHALL never place a truth point inside a blocked cell, SHALL use a speed between 0.8 and 1.4 m/s unless the scenario says otherwise, and SHALL select "auto" targets by a deterministic rule. A request that cannot be satisfied (target not walkable, no path) SHALL fail with code `E_WALK_NOT_WALKABLE` and exit code 3.

#### Scenario: Truth stays walkable
- **GIVEN** any catalogue scenario on the demo supermarket
- **WHEN** every truth point is mapped to its 1 m cell
- **THEN** the cell is walkable in the derived model

#### Scenario: Aisle change crosses a connection
- **WHEN** `aisle-change` is generated
- **THEN** the aisle ids of the truth track (from the derived model) contain at least two different aisle ids in order

#### Scenario: Unreachable target
- **GIVEN** a walker target inside a shelf
- **WHEN** `simlab generate` runs
- **THEN** it exits with code 3 and prints `E_WALK_NOT_WALKABLE`

### Requirement: Output is an indooro-recording/3 file labelled simulated
`simlab generate` SHALL write a JSON Lines file that validates against the recording-3 schema with `session.origin = "simulated"`, a `source` block naming `indooro-sim-lab`, its version, the seed, the scenario id and the SHA-256 parameter hash, the declared `beacons[]` configuration, `truth` lines of kind `continuous` once per second, and no field that identifies a real device. It SHALL also write a replay layout JSON whose beacon elements carry `beaconId`, `beaconUUID`, `beaconMajor`, `beaconMinor`, `x`, `y` at the declared positions. `measurement` lines SHALL NOT contain truth coordinates.

#### Scenario: Origin label
- **WHEN** any generated recording is parsed
- **THEN** its first line has `type: session`, `origin: simulated` and a non-empty `source.parameterHash`

#### Scenario: Parameter hash changes with the world
- **WHEN** the same scenario runs with `n = 2.3` and `n = 2.9`
- **THEN** the two `parameterHash` values differ

#### Scenario: Replay layout
- **WHEN** a recording is generated for a plan with 8 beacons
- **THEN** the layout file has 8 elements of `type: beacon` whose `beaconId` values are exactly the `beacon` values used in the `measurement` lines, and no `measurement` line contains the keys `x` or `y`

### Requirement: The command line is stable and has defined exit codes
`simlab generate`, `simlab describe scenarios|params|limits` and `simlab validate` SHALL exist. Exit code 0 means success, 2 invalid input (file, schema, argument), 3 generation error. Output files SHALL contain no absolute path and no timestamp of the generation time.

#### Scenario: Missing scenario
- **WHEN** `simlab generate does-not-exist --seed 1 --out X` runs
- **THEN** it exits with code 2 and lists the available scenario ids on standard error

#### Scenario: Limits are printable
- **WHEN** `simlab describe limits --format markdown` runs
- **THEN** the output contains the sections of `docs/MODEL.md` titled "What the simulator cannot represent"

### Requirement: The simulator states what it cannot represent
`docs/MODEL.md` SHALL contain a section "What the simulator cannot represent" listing at least: ray tracing and per-material propagation, measured supermarket shelf attenuation, per-channel (37/38/39) effects, Apple's real `accuracy` and aggregation algorithm, iPhone-model offsets, phone orientation and carrying position beyond a back-loss function, crowd dynamics beyond an AR(1) term, interference, moving metal, battery and temperature drift, real shopper behaviour, multi-floor, clock error, iOS scan throttling. The README SHALL state that all outputs are simulated and are not accuracy claims.

#### Scenario: Limits section present
- **WHEN** `tests/test_model_doc.py` runs
- **THEN** it finds each listed item in the section and fails when one is missing

### Requirement: Research estimators are labelled prototypes and are not a data source for claims
The modules `indooro_sim/estimators.py` and `indooro_sim/metrics.py` SHALL carry a module notice that they are research prototypes and not the iOS implementation. The `simlab` command line SHALL NOT import them.

#### Scenario: CLI independence
- **WHEN** `import indooro_sim.cli` runs in a fresh interpreter
- **THEN** `indooro_sim.estimators` is not in `sys.modules`

### Requirement: Continuous integration runs the package tests on every relevant change
The workflow `.github/workflows/sim-lab.yaml` SHALL run on pull requests and pushes to `main` that touch `tools/sim-lab/**`, `spatial/vectors/**` or `recording/schema/**`, SHALL use `ubuntu-24.04`, install with the constraints file, run `pytest tools/sim-lab/tests` and fail when `docs/MODEL.md` is out of date.

#### Scenario: Stale model documentation
- **GIVEN** a pull request that changes a default in `params.py` without regenerating `docs/MODEL.md`
- **WHEN** the workflow runs
- **THEN** it fails

