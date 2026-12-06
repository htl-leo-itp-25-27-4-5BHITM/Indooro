## Context

Verified state (worktree `docs/engineering-program`, base `origin/main` `61a3ab4d`):

- `tools/sim-lab/indooro_sim/` has `signal.py` (200 lines: `SignalParams`, `ShadowField`, `SignalSimulator.packets/ios_ranging`), `layout.py` (`StoreGrid`, `load_layout`, `_aisle_labels`, `shortest_path`, `plan_beacons_grid`), `walker.py` (`Walk`, `walk_through`, `random_tour`), `estimators.py` (`TrilaterationBaseline`, `GridBayesFilter`, `OffsetGridBayesFilter`; research code, docstring says "NOT the iOS implementation"), `metrics.py` (`evaluate`, `run_estimator`), and `experiments/sprint_beacon_signal.py`, `experiments/uji_library.py`. There is no `pyproject.toml`, no tests, no README, no CLI. Experiments import `pandas`, `scipy`, `matplotlib`; the core model needs `numpy` only (`scipy` for the prototype estimators).
- `SignalSimulator.__init__` draws shadow fields and beacon offsets sequentially from one generator in beacon order, so adding a beacon changes the draws of all later beacons (the audit lists this as a gap of the lab generator, audit 02 section 1.4).
- `ShadowField` is spatial only (sum of 64 sinusoids with radial wavenumber CDF `1 - 1/sqrt(1 + k^2 d_c^2)`, which is the 2D spectrum of an exponential covariance). A standing walker therefore sees a constant shadow value and only fast fading; real standing jitter also has slow temporal variation, for which the literature gives no number (`ble-signal-literature.md` section 1.2 "Zeitliche Korrelation: NICHT als Zahl gefunden").
- `docs/engineering/research/beacon-signal/PARAMETERS.md` provides the parameter source table for MODEL.md. The accompanying `RESULTS.md` describes the experiments and their limits.
- iOS consumption (verified): `NavigationReplay.applyMeasurement` handles `source: ranging` via `PositioningPipeline.rangingQuality(rssi, accuracy, proximity)` and `BeaconMeasurementStore.recordRanging(accuracy: record.accuracy ?? 0, ...)`, which returns early unless `accuracy > 0` and `rssi < 0`; per beacon, ranging is used while fresh (< 2.0 s), else the `rssi` source with the constants -72 dBm / n 2.8 (audit 01 section 1.5). Layout beacons are matched by `beaconId` (name), `beaconMajor`, `beaconMinor`, `beaconUUID` on elements of `type: "beacon"` (`LayoutData.swift`); measurement lines reference the layout beacon name.
- Recording `indooro-recording/2` line types: `session`, `layout`, `measurement`, `truth`, `scan`, `step`, `heading`, `event`, `sync` (`NavigationReplay.swift`). Format `/3` is defined by `extend-recording-format-provenance` (AD-5); this change only writes it.
- Layout JSON: `shopName`, `gridSize {width,height}`, `elements[]`; the demo supermarket is `backend/indooro_server/src/main/resources/default-layout.json` (40 x 60, 48 shelves, 6 checkouts, 1 entrance, no beacon elements). Beacon plans come from `scripts/beacon-planner` (`beacons-plan.csv`: `minor,x_m,y_m,mount,notes`).

## Goals / Non-Goals

Goals:
- A tested, documented, deterministic package that turns (layout, beacon plan, walker, device, world) into recordings the real Swift pipeline can replay (AD-6).
- Every model parameter traceable to a source class; every limit stated.
- Realistic observation chain for the app's primary path (ranging with `accuracy`), not only RSSI.
- World variation hooks that make estimator/simulator mismatch easy (anti-circularity, AD-6) without the simulator knowing any estimator.

Non-Goals:
- Running estimators, computing accuracy metrics or regression gates (`add-positioning-benchmark-harness`).
- Dataset converters and calibration reports against real data (`import-external-ble-datasets`).
- Ray tracing, multi-floor, Android receivers, UWB, server-side positioning (rejected for now in the decision log).
- Claiming real-world accuracy: every output is labelled simulated.

## Decisions

### D1 Package layout and tooling (AD-6)
`tools/sim-lab/pyproject.toml`: name `indooro-sim-lab`, `requires-python >=3.11`, build backend `setuptools`, packages `indooro_sim`, console script `simlab = indooro_sim.cli:main`. Runtime dependency `numpy` pinned exactly in `tools/sim-lab/constraints.txt` (the implementing agent pins the version resolved on the CI runner; no version is invented here). Extras: `proto` (`scipy`, for `estimators.py`), `experiments` (`scipy`, `pandas`, `matplotlib`), `dev` (`pytest`, `jsonschema`). Tests use `pytest`. No network access at import or run time (test patches `socket.socket` to raise). Layout: `indooro_sim/{signal,observation,spatial,layout,walker,scenario,recording,rng,params,cli}.py`, `scenarios/*.json` (catalogue), `scenarios/schema/indooro-sim-scenario-1.schema.json`, `tests/`, `docs/MODEL.md`, `README.md`. `layout.py` keeps `load_layout`/`plan_beacons_grid`; the grid derivation moves to `spatial.py` (D6).

### D2 Signal model terms
Per packet from beacon b at time t, receiver pose (p, heading):
`rssi = p1m - 10 n log10(max(d, d0)) - L_shelf - L_body + S_b(p) + T_b(t) + F + offset_device + offset_unit(b) + extra_b`,
with `L_shelf` per D3, `L_body` the raised-cosine back-loss of `signal.body_loss`, `S_b` the Gudmundson field (`ShadowField`, sigma_shadow, d_corr), `F ~ N(0, sigma_fast)` per packet, `T_b` an optional AR(1) temporal term (see below), `offset_unit ~ N(0, beacon_offset_sigma)` once per beacon, `extra_b` a scenario offset for one beacon. Packets are sent every `adv_interval_s` plus 0 to 10 ms random delay, dropped with probability `loss_base`, with `alive_b(t)` gating, and discarded when the value is below `sensitivity_dbm`.
New in this change: `T_b(t)`, an AR(1) process per beacon with std `sigma_people_db` and time constant `tau_people_s`, default `sigma_people_db = 0` (off). It exists for the `crowd-body` scenario and for the standing-jitter metric; its parameters are class `assumption` (literature gives no value). No other new physical term is added (AD-6: no ray tracing).

### D3 Shelf attenuation
Keep the prototype's three obstacle models (`per_metre` default, `count`, `none`) computed on the derived blocked-cell map of `spatial.py`. Vectorise the line sampling with numpy (sample every 0.1 m as arrays) and cache `L_shelf` per (beacon, 0.25 m position bucket) so a 300 s walk with 40 beacons generates in the performance budget (D12). The per-element constant random extra (stock differs) is drawn from a stream keyed by (beacon id, element id), not from a shared sequential stream.

### D4 Observation chain (iOS)
`observation.py` turns packets into recording lines:
1. `ios_ranging`: per beacon and 1 s window, mean RSSI of the window's packets rounded to integer dBm; a window without packets yields no line (existing behaviour).
2. `accuracy` (metres) from the aggregated RSSI `r` and the beacon's declared measured power `m` (the iBeacon calibrated-power byte): `ratio = r / m`; `accuracy = ratio^10` if `ratio < 1.0` else `0.89976 * ratio^7.7095 + 0.111`. This is the widely used community approximation, not Apple's documented algorithm (Apple states only that `accuracy` is a rough estimate); class `assumption`, stored as parameters `acc_a`, `acc_b`, `acc_c`, `acc_floor`.
3. `proximity`: `immediate` if `accuracy < 0.5`, `near` if `< 3.0`, else `far` (class `assumption`); `unknown` only when no line is emitted.
4. Optional receiver mode `rssi_packets` writes one `source: rssi` line per received packet (no accuracy). Default `ranging`.
Declared measured power `m_b` defaults to `round(p1m_world)` for the beacon (a calibrated beacon). The scenario `wrong-measured-power` shifts the declared value by `delta_db` without changing the radio, which moves `accuracy` and tests the estimator's trust in broadcast power. Whether real iOS `accuracy` follows this formula is unmeasured (Open Questions).

### D5 Deterministic seeding
`rng.py`: `stream(seed, name, *key)` returns `numpy.random.default_rng(SeedSequence(entropy=seed, spawn_key=(STREAM_ID[name], *key_ints)))` with a fixed table `STREAM_ID` (`walker=1, shadow=2, unit=3, packets=4, failures=5, people=6, layout=7, element=8`) and `key_ints` from `zlib.crc32` of beacon id strings. Consequence: removing or adding a beacon never changes the draws of the other beacons; changing the walker does not change shadow fields (common random numbers across variants). No wall clock, no `random`, no global numpy state. Recording timestamps start at `startEpoch` from the scenario (default `1800000000.0`). Determinism guarantee: same package version, same pinned numpy, same platform class give byte-identical recordings; numpy does not promise stream stability across versions, so a golden digest test pins the version and a changed digest must be accepted explicitly (D12). Cross-platform float differences of the sinusoid sum are far below the integer dBm rounding but can flip single rounded values; macOS is not a supported CI target for digest equality.

### D6 Spatial model and walkers
`spatial.py` implements the derivation specified by `define-spatial-store-model` (blocked cells, walkable cells, components, shelf access cells, aisle segments with stable ids) and is validated by the shared vectors `spatial/vectors/*.json` in `tests/test_spatial_vectors.py`. `StoreGrid` becomes a thin adapter exposing `blocked`, `obstacle_id`, `aisles` and `shortest_path` (A* as in the prototype, deterministic tie-break by (x, y) order). Walker generators take the derived model and a seeded stream, never raw coordinates:
`stand(cell|"auto")`, `route(waypoints)`, `aisle_traverse(aisle_id)`, `aisle_change(from_id, to_id)`, `u_turn(aisle_id)`, `pass_beacon(beacon_id, side)`, `pause_tour(n_stops, pause_s)`, `random_tour(n_stops, pause_s)`, `sparse_area_walk(max_beacons_audible)`. "auto" selections are deterministic functions of the model (lowest aisle id satisfying the rule). Positions are always cell centres or linear interpolations between walkable cell centres; speed 0.8 to 1.4 m/s from scenario (default 1.0). A walk that would leave the walkable set is a generation error (`E_WALK_NOT_WALKABLE`).

### D7 Scenario file `indooro-sim-scenario/1`
JSON, validated by `scenarios/schema/indooro-sim-scenario-1.schema.json` and `simlab validate`:
`{schema, id, description, tags[], startEpoch?, durationS?, layout: {builtin|file}, beacons: {plan: "grid"|"csv"|"layout", spacingM?|path?}, declared: {positionOffsetsM?: {id:[dx,dy]}, measuredPowerDeltaDb?: {id|"*": dB}}, walker: {kind, ...}, device: {profile, offsetDb, rangingPeriodS, mode: "ranging"|"rssi_packets"}, world: {<SignalParams overrides>}, events: [{kind: "beacon_dead", beacon, fromS, toS} | {kind: "beacon_flaky", beacon, lossProb, fromS, toS}]}`.
`declared` is what the estimator is told (layout beacon positions, measured power); `world` is what the radio does. The two diverge in the mismatch scenarios. Unknown keys are errors. `builtin:demo-supermarket` resolves to the backend `default-layout.json`; `builtin:testroom` to `swift/indooro-EinkaeuferFinal/NavigationFixtures/synthetic/layout-synthetic-testraum.json`. Beacon ids are `SIM<NN>`; layout elements get `beaconUUID` = project UUID `B5CAA23B-BB89-4040-99D2-FCED3EA4A62B`, `beaconMajor` = site number (default 1), `beaconMinor` = index.

### D8 Scenario catalogue (`scenarios/*.json`, 13 base scenarios)
| id | walker | world / declared deviation (observable effect) |
|---|---|---|
| `standing` | stand in aisle centre, 120 s | none; baseline jitter |
| `straight` | aisle_traverse | none |
| `aisle-change` | aisle_change via cross aisle | none; tests aisle switch |
| `u-turn` | u_turn | heading reverses; body loss flips |
| `pass-beacon` | pass_beacon | walker within 1 m of a beacon |
| `pause` | pause_tour 6 stops x 8 s | standing windows inside a walk |
| `sparse-area` | sparse_area_walk | plan has a region with <= 2 audible beacons |
| `beacons-dead` | straight | `beacon_dead`: 1 beacon from 0 s to the end, 3 other beacons from 90 s to 150 s (outage with recovery) |
| `misplaced-beacon` | straight | `declared.positionOffsetsM` 3 m for one beacon |
| `wrong-measured-power` | straight | `declared.measuredPowerDeltaDb` +6 dB for all |
| `device-offset` | straight | `device.offsetDb` -8 dB |
| `crowd-body` | pause_tour | `sigma_people_db` 4, `tau_people_s` 10, `body_loss_db` 15 |
| `slow-interval` | straight | `adv_interval_s` 1.0 |
World parameter sets are named files `scenarios/worlds/<name>.json` (`nominal`, `pessimistic`, `optimistic`) holding values at the low, middle, high end of the registry ranges, so benchmark and plan-evaluation changes sweep worlds by name.

### D9 Parameter registry and MODEL.md (traceability)
`params.py` defines `PARAMS: dict[str, ParamSpec]` with `value, unit, low, high, source_class, refs[], note`. `SignalParams` is built from it. Build the registry from `docs/engineering/research/beacon-signal/PARAMETERS.md` and generate the MODEL.md parameter table with `simlab describe params --markdown`. Each entry records whether each experiment sweeps the parameter or keeps it fixed, checked against the experiment code. `tests/test_model_doc.py` detects drift in the generated table. Classification at the time of writing (to be re-checked against `ble-signal-literature.md` by task 3.2; where a default lies outside every cited range, the default is moved into range or reclassified `assumption`, and the change is recorded in the MODEL.md changelog):

| parameter | default | class | basis |
|---|---|---|---|
| `p1m_dbm` | -65 | literature | iBKS105 datasheet curve, TX -12 dBm gives about -66 to -68, 0 dBm about -56 to -59 (ref [1]); installed TX power unknown, so the default sits between and must be reviewed (task 3.2) |
| `path_loss_n` | 2.3 | literature | open aisles 2.0 to 2.4 ([1], [2]) |
| `sigma_shadow_db` | 5.0 | external_data | UJI library total residual 6.1 to 6.5 dB, i.e. sqrt(5.0^2 + 3.5^2) = 6.1 |
| `d_corr_m` | 3.0 | assumption | no value found |
| `sigma_fast_db` | 3.5 | literature + external_data | composite channel std 3 to 6 dB ([6]); UJI static std median 3.8 dB |
| `shelf_loss_db_per_m`, `max_shelf_loss_db`, `shelf_loss_var_db` | 2.0, 24, 1.5 | assumption | UJI fit gives about 1 dB per shelf crossed (CI 0.9 to 1.4), library stacks, not supermarket shelving; 5 to 15 dB per shelf wall is an unsupported assumption in the literature note |
| `body_loss_db` | 10 | literature | 10 to 20 dB ([9], [3]); low end |
| `device_offset_db` | 0 | assumption | Android spread 13 dB ([4]); no iPhone value found |
| `beacon_offset_sigma_db` | 1.5 | assumption | same-model units differ by up to 5 dB ([3]) |
| `adv_interval_s` | 0.5 | assumption | project standard start value 500 ms, "Dry-Run bestaetigt: nein"; installed hardware unknown |
| `loss_base` | 0.1 | assumption | literature values come from other hardware |
| `sensitivity_dbm` | -95 | assumption | datasheet shows reception to -99 dBm; phone sensitivity unknown |
| `ranging_period_s` | 1.0 | literature | Apple sample code comment, not guaranteed ([17]) |
| `sigma_people_db`, `tau_people_s` | 0, 10 | assumption | AR(1) with 5 to 30 s is an assumption in the literature note |
| `acc_*`, proximity thresholds | see D4 | assumption | community formula |

### D10 Recording writer (AD-5)
`recording.py` writes JSON Lines (one object per line, keys sorted, floats with fixed precision: `t` 3 decimals, `x`,`y` 3 decimals, RSSI integer) in this order: `session`, `layout`, then all `measurement` and `truth` lines sorted by `t` (ties: truth before measurement, then beacon id). `session` carries `schema: "indooro-recording/3"`, `origin: "simulated"`, `receiver` (profile id; no real device model is claimed), `environment` (layout id, beacon count), `source` (`kind: simulator`, name `indooro-sim-lab`, package version, seed, scenario id, parameter hash), `beacons[]` with the declared configuration (id, declared x, y, measuredPower, intervalMs from the world), `role` `evaluation`. `truth` lines: one per second at the ranging epoch, `kind: continuous`, plus `marker`-kind truth at the start of each stop in pause scenarios. The parameter hash is SHA-256 of the canonical JSON (sorted keys, no whitespace) of the resolved world parameters, declared block, walker spec, events and package version. Exact field names and nesting are taken from `recording/schema/indooro-recording-3.schema.json`; if the schema differs from this paragraph the schema wins and the writer test adapts. Each generated file is validated against that schema in the test suite. Companion files per run: `<id>-seed<N>.layout.json` (layout with beacon elements at declared positions, which replay needs) and `<id>-seed<N>.world.json` (actual positions and resolved parameters, for debugging and for the harness manifest; never an estimator input).

### D11 CLI
`simlab generate <scenario.json|id> --seed N --out DIR [--layout FILE] [--plan FILE] [--world NAME]`: writes the three files; exit 0 ok, 2 invalid input, 3 generation error. `simlab describe scenarios|params|limits [--format json|markdown]`. `simlab validate <scenario.json>`. Output is deterministic and contains no absolute paths. A scenario run with the same arguments twice yields byte-identical files.

### D12 Tests and CI
Statistical tests use fixed seeds and tolerances derived from standard errors (tolerance = 4 standard errors, measured once in task 5.x and written next to the assertion):
- Shadow field: over >= 2000 independent fields, empirical correlation at lags 0.5, 1, 2, 4 m is within tolerance of `exp(-r/d_corr)`, and the variance is within tolerance of `sigma^2` (the 64-wave sum-of-sinusoids construction is an approximation; the tolerance is measured on the implementation, not assumed).
- Path loss: with `sigma_*=0`, no obstacles, the least-squares slope of RSSI vs `log10(d)` over 1 to 20 m equals `-10 n` within 0.01 n, and RSSI at 1 m equals `p1m`.
- Fast fading std, packet loss rate (binomial interval), sensitivity cut-off (no value below `sensitivity_dbm`), ranging aggregation (one line per beacon and window, mean of packets).
- Determinism: two runs byte-identical; changing only the seed changes the file; adding a beacon leaves the other beacons' `measurement` values unchanged for packets (CRN test).
- Spatial vectors, scenario schema (valid/invalid files), recording schema conformance, MODEL.md drift, walker walkability for every catalogue scenario on both builtin layouts.
- Golden digest of one catalogue scenario (`straight`, seed 1, testroom) pins numpy and package behaviour.
- Performance budget (provisional, measured on the CI runner and recorded): one 300 s scenario with 40 beacons generates in under 10 s.
Workflow `.github/workflows/sim-lab.yaml`: `ubuntu-24.04`, Python 3.12, paths `tools/sim-lab/**`, `spatial/vectors/**`, `recording/schema/**`; steps `pip install -c constraints.txt -e "tools/sim-lab[dev]"`, `pytest tools/sim-lab/tests`, `simlab describe params --markdown | diff`.

### D13 Declared limits (stated in `docs/MODEL.md` section "What the simulator cannot represent" and `simlab describe limits`)
No ray tracing or per-material propagation; shelf loss is a line-integral assumption, not a measured supermarket value; no per-channel (37/38/39) behaviour (composite fast fading only; literature reports channel offsets of at least 5 dB); the CoreLocation `accuracy` and aggregation window are emulated, not Apple's algorithm; no iPhone-model offsets (none found); no phone orientation, antenna pattern, hand/pocket carrying (only a back-loss function); no crowd dynamics beyond an AR(1) term; no Wi-Fi interference, moving metal (carts), temperature or battery drift; no real shopper behaviour (stops and speeds are scripted); no multi-floor; no clock error; iOS scan throttling and background behaviour are not modelled. Therefore simulated results rank estimators under stated assumptions and are never an accuracy claim.

### D14 Research prototypes
`estimators.py` and `metrics.py` stay unchanged in behaviour but get a module notice and a `PROTOTYPE = True` constant; `simlab` never imports them (test asserts `indooro_sim.cli` does not import `indooro_sim.estimators`). The harness change owns the real metric definitions; `metrics.py` is marked superseded after that change.

## Risks / Trade-offs

- Parameter defaults are partly assumptions. Mitigation: classes and ranges are visible, worlds sweep ranges, mismatch scenarios exist, every output is labelled simulated.
- The accuracy emulation may differ from real CoreLocation. Mitigation: parameters are explicit and replaceable; first real recording from the field day (PR #226 `measurement` lines with `accuracy`) is the validation data (Open Questions).
- numpy stream stability: pinned version plus golden digest; upgrading numpy needs an explicit digest update.
- Performance of line integrals in Python: vectorisation and bucket cache; budget test.
- Scope creep into ray tracing: rejected by AD-6.

## Migration Plan

Additive: the prototype modules remain importable under the same names; experiments keep working with `pip install -e "tools/sim-lab[experiments]"`. `layout.py::StoreGrid` keeps its public methods used by experiments (`walkable`, `walkable_cells`, `shortest_path`, `aisle_labels`) as adapter calls to `spatial.py`; if EP-02 vectors show a different aisle labelling than the prototype, experiment numbers in `docs/engineering/research/beacon-signal/` change and that is noted in MODEL.md, not silently. Rollback: revert the change; no other component depends on it before `add-positioning-benchmark-harness`.

## Test Strategy

- Linux cloud (all of it): `pytest tools/sim-lab/tests`, schema validation of generated recordings, vector runner, MODEL.md drift, CLI smoke.
- macOS/Xcode: not needed. Replaying generated recordings with the Swift pipeline is the next change.
- Devices and beacons: none here. Validation of the model against a real recording is a later task (Open Questions).

## Definition of Done

- `pip install -c tools/sim-lab/constraints.txt -e "tools/sim-lab[dev]" && pytest tools/sim-lab/tests` passes on Linux without network.
- All 13 catalogue scenarios generate on `builtin:demo-supermarket` and `builtin:testroom` and validate against the recording-3 schema.
- `docs/MODEL.md` lists every parameter with class and refs, plus the limits section; drift test green.
- Workflow `sim-lab.yaml` green on a PR; `npx -y @fission-ai/openspec@1.3.1 validate add-simulation-lab-core --strict` passes.

## Open Questions

- Does CoreLocation `accuracy` on the target iPhones follow the community formula? Needs the first real recording with `accuracy` (field day, `establish-pilot-field-measurement`); non-blocking, the emulation is labelled assumption.
- What are the installed beacons' TX power and advertising interval (audit 02 section 8: unknown)? The registry holds ranges; non-blocking.
- BLOCKER for merge: `define-spatial-store-model` vectors and `extend-recording-format-provenance` schema must exist (preconditions); until then development can proceed against the prototype grid but the vector and schema tests cannot be green.

## Implementation notes (review 2026-12-06)

Deviations from the text above, accepted because no spec requirement is contradicted:
- D3: shelf loss is cached per exact receiver position, not per 0.25 m bucket; it is exact and the 10 s budget is met with a wide margin.
- D7: scenario keys beyond the sketch (`beacons.plan: auto`, `untilS`, `maxCount`) are additive and covered by the scenario schema; unknown keys remain errors.
- D9: `p1m_dbm` default -65 moved to -66 dBm (task 3.2 requires a literature default inside a cited range; -65 lay between the cited -66 to -68 and -56 to -59 dBm ranges); `loss_base` plausible range is 0 to 0.2 (literature 0 to 0.6 stems from other hardware and is documented as a stress range); both are `literature`/`assumption` classes, never `measured`.
- D14/D1: extra modules `generate.py` (orchestration) and `limits.py` (limits text for `simlab describe limits`).
