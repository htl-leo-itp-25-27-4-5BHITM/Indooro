# simulation-motion Specification

## Purpose
Research tooling in `tools/sim-lab`: opt-in synthesis of `step` and `heading` lines (pedometer and compass streams with error models) for simulated walks, to test pedestrian dead reckoning without a phone. Parameters are assumptions; outputs are simulated. The iOS flag `motionAided` is off by default and is not covered here.
## Requirements
### Requirement: Motion synthesis is opt-in and leaves BLE output unchanged
The simulation lab SHALL generate `step` and `heading` lines only when a scenario carries a `motion` object or the command line gives `--motion PROFILE`, where `PROFILE` is `nominal`, `pessimistic` or `optimistic`. `--motion off` SHALL disable a `motion` object of the scenario. The command line SHALL take precedence over the scenario. Without motion the output SHALL be byte-identical to the output of the same scenario and seed without this capability. With motion, the `measurement` and `truth` lines SHALL be identical to those of the run without motion, and the motion lines SHALL carry `origin` information only through the session line (`origin: simulated`).

#### Scenario: Motion absent
- **GIVEN** the scenario `straight` with seed 1 and no `motion` key
- **WHEN** `simlab generate straight --seed 1` runs
- **THEN** the recording equals the EP-08 reference output and contains no `step` and no `heading` line

#### Scenario: Motion does not change BLE draws
- **GIVEN** the scenario `straight` with seed 1
- **WHEN** it is generated once without motion and once with `--motion nominal`
- **THEN** after removing `step` and `heading` lines and the session line, both files are byte-identical

#### Scenario: Command line overrides the file
- **GIVEN** a scenario file with `"motion": {"profile": "pessimistic"}`
- **WHEN** it is generated with `--motion off`
- **THEN** the output contains no `step` and no `heading` line

### Requirement: Step lines follow the pedometer contract
The step stream SHALL consist of lines `{"type":"step","t":<number>,"steps":<integer>,"distance":<number>,"source":"pedometer"}` in non-decreasing `t`. The first step line SHALL have `steps` 0 at the recording start. `steps` SHALL be cumulative and non-decreasing except directly after a `step_counter_reset` event, where it restarts at 0. A line SHALL be written only when the cumulative count changed since the previous line. `distance` SHALL be cumulative metres and non-decreasing between resets. No step SHALL originate while the ground-truth walk is standing, except false steps when `false_step_rate_hz` is greater than 0.

#### Scenario: Standing produces no steps
- **GIVEN** the scenario `standing` with profile `nominal` and 120 s duration
- **WHEN** the recording is generated
- **THEN** the only step line has `steps` 0 and `distance` 0

#### Scenario: Step count follows path length
- **GIVEN** a straight walk of 100 m at 1.0 m/s with profile `nominal` and 200 seeds
- **WHEN** the last step line of each recording is read
- **THEN** the mean of `steps` is within the recorded tolerance of `100 / step_length_m * (1 - p_miss)`

#### Scenario: Cumulative and monotone
- **GIVEN** any catalogue scenario with motion and no counter reset
- **WHEN** the step lines are read in order
- **THEN** `steps` and `distance` never decrease

#### Scenario: Counter reset
- **GIVEN** a scenario with event `step_counter_reset` at 40 s
- **WHEN** the recording is generated
- **THEN** the first step line with `t` at or after 40 s, within one report period plus latency, has a `steps` value lower than the previous line, and later lines count up from it

### Requirement: Step error model is explicit and parameterised
The step stream SHALL apply, in this order: a per-run step length drawn from `step_length_m` and `step_length_person_sd`, a per-step relative variation `step_length_within_sd`, missed steps with probability `p_miss` (`cart_p_miss` when the scenario sets `motion.cart` to true), a delay of `step_latency_s` with jitter `step_latency_sd`, and batching of reports on a period `step_report_period_s` with a per-run phase. Every parameter SHALL be registered with value, unit, range and source class, and a value outside its range, in a profile or an override, SHALL fail generation with exit code 2 and a message naming the parameter.

#### Scenario: Missed steps
- **GIVEN** `motion.cart` true (so `cart_p_miss` 0.20 applies, inside its range 0.05 to 0.50) and a 100 m straight walk
- **WHEN** 200 seeds are generated
- **THEN** the mean final count is within the recorded tolerance of 0.8 times the true step count

#### Scenario: Latency and batching
- **GIVEN** `step_latency_s` 1.0, `step_latency_sd` 0 and `step_report_period_s` 2.0
- **WHEN** a recording is generated
- **THEN** every step line has `t` greater than or equal to the true time of the newest counted step plus 1.0 s, and the differences between consecutive step line times after the first line (the `steps` 0 line at recording start is not on the report grid) are multiples of 2.0 s within 1 ms

#### Scenario: Out-of-range parameter
- **WHEN** a scenario sets `p_miss` to 0.9
- **THEN** generation exits with code 2 and the message names `p_miss` and its range

### Requirement: Heading lines follow the compass contract
The heading stream SHALL consist of lines `{"type":"heading","t":<number>,"degrees":<number>,"accuracy":<number>,"source":"compass"}` at `heading_rate_hz`. `degrees` SHALL be in [0, 360) and measure the bearing clockwise from the layout's up direction (negative y) plus `north_offset_deg`, so that a walk along +x has a mean bearing of 90 degrees with `north_offset_deg` 0. `accuracy` SHALL be `heading_accuracy_base_deg` plus the `accuracyAddDeg` of the zone the true position lies in, or -1 inside a zone marked `invalid`. A sample SHALL be omitted with probability `heading_dropout_prob`.

#### Scenario: Bearing convention
- **GIVEN** a walk along +x on a layout with `north_offset_deg` 0 and profile `optimistic`
- **WHEN** the heading lines of the middle of the walk are averaged
- **THEN** the mean `degrees` is within 6 degrees of 90

#### Scenario: North offset
- **GIVEN** the scenario `motion-north-offset` with `north_offset_deg` 30 and the same walk along +x
- **WHEN** the heading lines are averaged
- **THEN** the mean is within 6 degrees of 120

#### Scenario: Invalid zone
- **GIVEN** a disturbance zone with `invalid` true
- **WHEN** the walk passes through it
- **THEN** all heading lines with the true position inside the zone have `accuracy` -1 and lines outside have `accuracy` equal to `heading_accuracy_base_deg`

### Requirement: Heading error model is explicit, bounded and lagged
The heading SHALL be produced by a first-order circular lag of the true bearing with time constant `heading_lag_s`, a per-run bias drawn from `heading_bias_sd_deg`, a bounded Ornstein-Uhlenbeck drift with standard deviation `heading_drift_sd_deg` and time constant `heading_drift_tau_s`, white noise `heading_noise_sd_deg`, and the additive effect of the disturbance zone that contains the true position. The drift SHALL NOT grow without bound.

#### Scenario: Turn response
- **GIVEN** a walk that turns by 90 degrees at 20 s, `heading_lag_s` 0.5, zero bias, drift and noise
- **WHEN** the heading lines are read
- **THEN** the heading reaches 63 percent of the turn no later than 0.5 s plus one sample interval after 20 s and 95 percent no later than 1.5 s plus one sample interval after 20 s

#### Scenario: Bounded drift
- **GIVEN** a 1800 s standing scenario with `heading_drift_sd_deg` 4 and noise 0.5 and bias 0
- **WHEN** 100 seeds are generated
- **THEN** the standard deviation of the heading about its true value is within the recorded tolerance of 4 degrees and no value exceeds 6 times 4 degrees

#### Scenario: Disturbance zone
- **GIVEN** a zone with `biasDeg` 25 and `accuracyAddDeg` 30 on part of a walk and profile `optimistic`
- **WHEN** the heading lines inside the zone are averaged
- **THEN** the mean error is within 6 degrees of 25 and `accuracy` is `heading_accuracy_base_deg` plus 30

### Requirement: Motion generation is deterministic and independent of other streams
Motion generation SHALL use the named random stream `motion` with sub-keys `person`, `step` and `heading`. The same scenario, seed, profile and package version SHALL produce byte-identical files. Changing the seed SHALL change the motion lines. Per-run draws SHALL not depend on the walk length. Changing a BLE parameter (world) or the beacon plan SHALL NOT change any motion line.

#### Scenario: Rerun
- **WHEN** `simlab generate motion-straight --seed 7 --out A` and the same into `B` run
- **THEN** all files in A and B are byte-identical

#### Scenario: BLE plan change
- **GIVEN** `motion-straight` with seed 7
- **WHEN** one beacon is removed from the plan
- **THEN** all `step` and `heading` lines are unchanged

### Requirement: Provenance and labels of motion data
A recording with motion lines SHALL declare `origin: simulated` in its session line. The companion `world.json` SHALL list the effective motion parameters (profile, overrides, and every parameter of the registry with its class), and the parameter hash in the session `source` SHALL change when any motion parameter changes. Generated documentation SHALL state that all motion parameters are `assumption` unless a checked-in citation says otherwise and SHALL list the limits of the motion simulation.

#### Scenario: Hash changes with parameters
- **WHEN** `motion-straight` is generated with `p_miss` 0.03 and again with 0.04 and the same seed
- **THEN** the session parameter hash differs and the companion `world.json` shows the effective values

#### Scenario: Documentation drift
- **WHEN** the registry has a motion parameter that `docs/MODEL.md` does not list
- **THEN** the documentation drift check fails and names the parameter

### Requirement: Catalogue scenarios with motion validate and are walkable
The catalogue SHALL contain the scenarios `motion-straight`, `motion-pause-tour`, `motion-undercount-cart`, `motion-compass-disturbed` and `motion-north-offset`. Each SHALL generate on the built-in demo supermarket and the built-in test room and every generated file SHALL validate against the `indooro-recording/3` schema. The scenario schema SHALL accept the optional `motion` object and the event kind `step_counter_reset` and keep rejecting unknown keys.

#### Scenario: Catalogue generation
- **WHEN** every motion scenario is generated on both built-in layouts with seed 1
- **THEN** all files validate against the recording schema and contain at least one `heading` line and a `step` line with `steps` greater than 0, except where the scenario stands still

#### Scenario: Unknown motion key
- **WHEN** a scenario contains `"motion": {"stride": 1}`
- **THEN** validation fails with exit code 2 and names `stride`

#### Scenario: Field names match the app records
- **GIVEN** a generated step line and heading line
- **WHEN** their key sets are compared with the stored keys of `StepRecord` (`t`, `steps`, `distance`, `source`) and `HeadingRecord` (`t`, `degrees`, `accuracy`, `source`)
- **THEN** the sets are equal and `source` values are `pedometer` and `compass`

