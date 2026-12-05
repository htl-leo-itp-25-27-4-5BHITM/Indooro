## Context

Verified against `eng/integration` (base `c08bcd7b`):

- Recording lines. `StepRecord {t, steps (cumulative Int), distance: Double?, source}` and `HeadingRecord {t, degrees (0-360), accuracy (degrees, >= 0), source}` in `NavigationReplay.swift` (lines 263-290); the app recorder writes `source: "pedometer"` and `"compass"` (`indooroApp/Utilities/NavigationRecorder.swift`: `recordStep` writes an initial `steps: 0` line when counting starts, then one line per `CMPedometer` update; `recordHeading`). `NavigationRecordLine.parse` skips unknown line types and throws on a broken known line. The `/3` format of EP-03 keeps both types with `/2` field meaning (`openspec/changes/extend-recording-format-provenance/specs/recording-format/spec.md`).
- Consumer. `MotionTracker`: `recordStep` takes the first line as base, a lower count resets the base; standing = no new step for `standingAfterSeconds` (1.5 s); `recordHeading` stores a heading only if `0 <= accuracy <= headingMaxAccuracyDegrees` (25), converts with `mapHeading = remainder(pi - bearing, 2 pi)` and direction `(sin, cos)`, and the heading expires after `headingMaxAgeSeconds` (2 s). `MotionConfig.stepLengthMeters` is 0.7 and `motionAided` defaults to false (`StabilizedNavigationConfig.swift`). With the layout convention (origin top-left, y down) this means: bearing 0 degrees is layout up (-y), 90 degrees is +x. There is no north offset between layout and compass (audit 01 section 6).
- Producer (planned). EP-08 `add-simulation-lab-core`: `Walk` (times and positions, `pose(t)` returns position and heading from the moving segment, `speed(t)`), recording writer sorting lines by `t` (ties: truth, then measurement by beacon id), `rng.stream(seed, name, *key)` with fixed `STREAM_ID` table (`walker=1 ... element=8`), parameter registry `ParamSpec` with source classes `literature | external_data | assumption`, parameter hash in `session.source`, companion `world.json`, scenario schema `indooro-sim-scenario-1` that rejects unknown keys. None of these files exists yet on `eng/integration`; `tools/sim-lab/indooro_sim/` holds only the prototype (`signal.py`, `layout.py`, `walker.py`, `estimators.py`, `metrics.py`). Names below follow the EP-08 design and must be re-checked in precondition 0.3.
- Evidence. `docs/engineering/research/positioning-methods.md` section 1.3: pedometer update latency and granularity are not documented, magnetic disturbance in supermarkets has no measured numbers, gyro-integrated or aisle-aligned heading is recommended over raw compass. No literature value for the numbers below was found in the repository, so they are assumptions.

## Goals / Non-Goals

Goals: reproducible, opt-in step and heading streams that follow the app's line contracts exactly; documented, ranged, labelled parameters; mismatch knobs so a consumer can be tested against errors it was not tuned for (anti-circularity, AD-6); zero effect on BLE output.

Non-goals: raw IMU signals and step detection; a physical gait model; magnetic field maps; fusion or scoring (EP-09, EP-33); changing any Swift default; calibration to real data.

## Decisions

### D1 Opt-in, additive, byte-identical when off
Scenario key `motion` (object) or CLI `--motion PROFILE|off`. CLI wins over the file. No key and no flag: `motion.py` is not called and the output equals EP-08 output byte for byte (test against the EP-08 golden digest, `straight`, seed 1, testroom). Alternative (always emit motion lines): rejected, it changes every existing recording and every baseline.

### D2 Own random stream, common random numbers
`STREAM_ID["motion"] = 9` (next free after EP-08's table; if EP-08 or another simlab change took 9, use the next free number). Sub-streams keyed `("person",)`, `("step",)`, `("heading",)` through `rng.stream(seed, "motion", ...)`. The walker, shadow and packet streams are untouched, so BLE-only and motion runs share all BLE draws. Per-person draws (step length factor, heading bias, pedometer phase) come from `person` and do not depend on the walk length.

### D3 Step stream
Input: `Walk` (positions over time). Compute cumulative path length `s(t)` on a 0.02 s grid.
1. Person step length `L_p = step_length_m * (1 + N(0, step_length_person_sd))`, clipped to the registry range.
2. Step `j` happens when `s` reaches `c_j = sum_{i<=j} L_i`, with `L_i = L_p * (1 + N(0, step_length_within_sd))`. Time by inverse linear interpolation of `s(t)` (standing segments are flat, so no step happens while standing).
3. False steps: Poisson process with rate `false_step_rate_hz`, only while `speed(t) < 0.05 m/s`.
4. Detection: each step counted with probability `1 - p_miss` (`p_miss` is `cart_p_miss` when the scenario flag `motion.cart` is true).
5. Latency: the counted step becomes visible at `t_j + step_latency_s + N(0, step_latency_sd)` (not before `t_j`).
6. Batching: the pedometer reports at times `phase + k * step_report_period_s`; `phase` drawn once from `U(0, period)`. A line is written at a report time only if the cumulative visible count changed. A first line `steps: 0` is written at recording start (as the app recorder does).
7. `distance` (metres, cumulative, 2 decimals) = sum of true lengths of counted steps times `(1 + distance_bias)`; written when `emit_distance` is true (default true, the recorder writes it when the pedometer provides it).
8. Event `step_counter_reset` at `atS`: from the first report at or after `atS` the count restarts at 0 (exercises `MotionTracker` lines "n < lastCount"). Whether real devices do this is unknown; labelled assumption.
Lines: `{"type":"step","t":..,"steps":int,"distance":float,"source":"pedometer"}`.

### D4 Heading stream
Sampled at `heading_rate_hz` from `t = start`. True layout bearing `b(t)` in degrees clockwise from layout up: `Walk.pose` returns the moving direction as angle `a = atan2(dy, dx)` in radians (or `None` when the walk never moves), so `b = atan2(cos a, -sin a)` converted to degrees (equals `atan2(dx, -dy)`). While standing the last moving direction holds (as `Walk.pose` does); for a walk that never moves (`standing`) the scenario value `motion.facingBearingDeg` (default 0) is used.
Device bearing `h(t)`:
1. Turn lag: first-order circular filter, `h_lag += (1 - exp(-dt/heading_lag_s)) * wrap180(b - h_lag)`.
2. Session bias `bias ~ N(0, heading_bias_sd_deg)` (per person stream, constant for the run).
3. Bounded drift: Ornstein-Uhlenbeck process, standard deviation `heading_drift_sd_deg`, time constant `heading_drift_tau_s`. Bounded on purpose: a magnetometer-fused heading has no unbounded gyro drift; the value is an assumption.
4. White noise `N(0, heading_noise_sd_deg)`.
5. Disturbance zones (scenario `motion.disturbanceZones[]`: rectangle `x, y, w, h` in metres, `biasDeg`, `extraNoiseDeg`, `accuracyAddDeg`, optional `invalid`): when the true position is inside, add `biasDeg` and extra noise; reported accuracy gets `accuracyAddDeg`; with `invalid: true` the line is written with `accuracy: -1`.
6. Layout north offset: `north_offset_deg` is added to every compass bearing (the layout's "up" has true bearing `north_offset_deg`). Default 0, which equals the app's implicit assumption.
7. Dropouts: each sample is skipped with probability `heading_dropout_prob`.
Reported `degrees = (h_lag + bias + drift + noise + zone bias + north_offset_deg) mod 360`, rounded to 2 decimals; `accuracy = heading_accuracy_base_deg + accuracyAddDeg` (does not depend on the actual error, which is also true for a real compass). Lines: `{"type":"heading","t":..,"degrees":..,"accuracy":..,"source":"compass"}`.

### D5 Parameter registry and profiles
Registered in `params.py` (group `motion`, class `assumption` for all, ranges as listed; the implementer replaces a class only with a citation that is checked into `docs/engineering/research/`):

| id | unit | nominal | range |
|---|---|---|---|
| step_length_m | m | 0.72 | 0.55 to 0.85 |
| step_length_person_sd | relative | 0.06 | 0 to 0.15 |
| step_length_within_sd | relative | 0.05 | 0 to 0.15 |
| p_miss | prob | 0.03 | 0 to 0.15 |
| cart_p_miss | prob | 0.20 | 0.05 to 0.50 |
| false_step_rate_hz | 1/s | 0 | 0 to 0.1 |
| step_latency_s | s | 0.8 | 0.2 to 2.0 |
| step_latency_sd | s | 0.2 | 0 to 0.5 |
| step_report_period_s | s | 1.0 | 0.5 to 3.0 |
| distance_bias | relative | 0 | -0.2 to 0.2 |
| heading_rate_hz | Hz | 5 | 1 to 10 |
| heading_lag_s | s | 0.5 | 0.1 to 2.0 |
| heading_bias_sd_deg | deg | 8 | 0 to 25 |
| heading_drift_sd_deg | deg | 4 | 0 to 10 |
| heading_drift_tau_s | s | 30 | 5 to 120 |
| heading_noise_sd_deg | deg | 3 | 0.5 to 8 |
| heading_accuracy_base_deg | deg | 10 | 5 to 25 |
| heading_dropout_prob | prob | 0 | 0 to 0.2 |
| north_offset_deg | deg | 0 | 0 to 360 |

`step_length_m` nominal 0.72 differs from the app's `stepLengthMeters` 0.7 on purpose (no shared parameter objects, AD-6). Profiles `scenarios/motion/{nominal,pessimistic,optimistic}.json` set values at the middle, the unfavourable end and the favourable end of the ranges (pessimistic also sets `heading_dropout_prob` 0.05 and `false_step_rate_hz` 0.02). Overrides in the scenario must stay inside the range or generation fails with exit code 2.

### D6 Provenance
No new recording field. The effective motion parameters (after profile and overrides) are written to the companion `world.json` under `motion`, and the parameter hash in `session.source` is computed over world and motion parameters. A BLE-only run and a motion run of the same scenario and seed therefore differ in the hash and in the presence of motion lines, and all `measurement` and `truth` lines are identical (test). Precondition 0.2 checks that the `/3` schema accepts `step` and `heading` lines as in `/2`; if it requires a `source` change, stop and report.

### D7 Line order
Sorting key `(t, rank, beacon)` with rank `truth=0, heading=1, step=2, measurement=3`. EP-08 order for files without motion lines is unchanged. Step and heading `t` is the delivery time (after latency), as the recorder stamps the callback time.

### D8 Catalogue
`motion-straight` (straight aisle walk, nominal), `motion-pause-tour` (stops of 8 s as in `pause`, shows standing detection), `motion-undercount-cart` (`cart: true`, so `cart_p_miss` 0.20 applies), `motion-compass-disturbed` (one zone with bias 25 degrees and accuracy add 30, one `invalid` zone), `motion-north-offset` (`north_offset_deg` 30). Each is a copy of an EP-08 base scenario (`straight`, `pause`) plus the `motion` key; world BLE parameters stay nominal.

### D9 Declared limits (added to `docs/MODEL.md`, `simlab describe limits`)
No raw IMU, no gait physics, no phone orientation or carrying modes except the cart flag, no magnetic field map (zones are hand-placed rectangles), no real CMPedometer algorithm (counts are a thinned and delayed version of true steps), no correlation between BLE noise and motion, no turning-in-place steps, no step counting on stairs, no clock error. Results using these streams are `simulated`.

## Alternatives considered

- Generate raw accelerometer and gyroscope and run a step detector: more realistic, but needs a format extension and a detector that is itself an unvalidated model; research recommends it only after real data exists. Rejected for now.
- Derive steps from `distance / 0.7`: shares the constant with the estimator (circular). Rejected.
- Unbounded random-walk heading drift: wrong for a magnetometer-fused heading, would make every long run fail trivially. Rejected; an optional large `heading_bias_sd_deg` covers bad compasses.
- Put motion into the `world` parameters of EP-08: mixes BLE and motion knobs and breaks the "BLE draws unchanged" guarantee. Rejected.

## Risks / Trade-offs

- All values are assumptions; a consumer tuned on `nominal` may look better than in the field. Mitigation: pessimistic profile, ranges in the registry, mismatch scenarios, label `simulated` everywhere, limits text.
- EP-08 file names may differ when it merges. Mitigation: precondition 0.3 maps names; the design is by behaviour.
- Shared files with other simlab changes. Mitigation: additive edits, lane rule, rebase on `eng/integration` before starting.
- numpy stream stability: same golden-digest rule as EP-08; the motion golden digest is separate.

## Migration

Additive; rollback is a revert. No existing file output changes while `motion` is absent (test).

## Test strategy

All on Linux with `pytest tools/sim-lab/tests`. Statistical tolerances use fixed seeds and four standard errors measured once and written next to the assertion (as EP-08 D12). Swift decoding of one generated file is covered by the field-name test in Python and one optional local replay.

## Open questions for the team

1. Which real recordings (field day, `establish-pilot-field-measurement`) will be used to check step latency, batching and compass accuracy values? Until then every number stays `assumption`.
2. Is the sign of `north_offset_deg` (layout up has true bearing `north_offset_deg`) the convention wanted when the app later gets a north offset (audit 01 section 6)?
3. Should a raw IMU stream be added later? It needs an EP-03 format extension and a step detector decision.
4. Should the `step_counter_reset` event exist at all, or is it a recorder restart that never happens mid-session? It is kept because `MotionTracker` has a branch for it.
