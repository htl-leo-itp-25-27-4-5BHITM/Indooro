# ble-channel-model Specification

## Purpose
Research tooling in `channel/` (written model `channel/README.md`, parameter profiles, conformance vectors, standard-library reference runner): the shared definition of the generator-side BLE channel model used by `tools/sim-lab`, `tools/beacon-lab` and the synthetic field scripts. It is for generators only; estimators, including the Swift app, do not read it, by design. All profiles are simulated and none rests on a team measurement.
## Requirements
### Requirement: One written channel model with common parameter names
The repository SHALL contain one normative description of the generator-side BLE channel model in `channel/README.md`. It SHALL define the terms (log-distance path loss with floor distance, obstacle loss, body loss, spatially correlated shadowing, per-packet fast fading, constant device and beacon offsets, packet loss, receiver sensitivity, integer quantisation), their units and their common parameter names, and SHALL map every legacy parameter name used by a generator to a common name. Per-packet or per-epoch independent noise SHALL be named `sigma_fast_db`; the name `sigma_shadow_db` SHALL be reserved for spatially correlated shadowing.

#### Scenario: Legacy name is mapped
- **GIVEN** the lab field `shadowingStdDb` and the field-script constant `RSSI_SIGMA_DB`
- **WHEN** a reader looks them up in `channel/README.md`
- **THEN** both are listed as `sigma_fast_db` and neither as `sigma_shadow_db`

#### Scenario: Every generator constant has a home
- **GIVEN** the generators `tools/sim-lab/indooro_sim/signal.py`, `tools/beacon-lab/src/data/synthetic.ts`, `tools/beacon-lab/src/planning/simulate.ts`, `scripts/field/make_synthetic_walk.py` and `scripts/field/make_synthetic_recordings.py`
- **WHEN** the profile test lists the reference RSSI at 1 m, the exponent, the floor distance and the noise sigma that each generator uses by default
- **THEN** each value equals the value of the profile that the generator names

### Requirement: Named parameter profiles
`channel/profiles/indooro-channel-profiles.json` SHALL list the parameter sets used by the generators as profiles with `id`, `origin`, `usedBy`, `sourceClass` (`literature`, `external_data` or `assumption`), `reason`, `modelledTerms` and `params`, validated against a JSON Schema. The origin of every profile SHALL be `simulated`. No profile SHALL have a source class that implies a team measurement. The profile `sim-default` SHALL be generated from the parameter registry of `tools/sim-lab` and SHALL be checked for drift; the legacy profiles (`lab-synthetic`, `lab-placement`, `field-testroom`) SHALL keep the numeric values the generators had before this capability, each with the reason for keeping them.

#### Scenario: Profile file is valid
- **GIVEN** the profile file and its schema
- **WHEN** the reference runner validates the file
- **THEN** it passes, and a profile without `origin` or with `origin` other than `simulated` makes the runner fail

#### Scenario: Registry drift is detected
- **GIVEN** a change of a default in the sim-lab parameter registry without regenerating `sim-default`
- **WHEN** the drift test runs
- **THEN** the test fails and names the changed parameter

#### Scenario: A term that is not modelled is declared
- **GIVEN** the profile `field-testroom`
- **WHEN** a reader checks `modelledTerms`
- **THEN** shelf loss, body loss and spatial shadowing are absent from the list and are documented in `channel/README.md` as not modelled by that generator

### Requirement: Conformance vectors for the deterministic mean model
`channel/vectors/mean-model.json` SHALL contain hand-derived cases for the deterministic part of the model: mean RSSI from distance (including the floor distance), obstacle loss for the models `per_metre` and `count` including the cap, body loss over the angle, sum of constant offsets, the receive decision at the sensitivity limit, and integer quantisation. Each case SHALL carry complete parameters, the model terms it exercises and the expected value, and the file SHALL state one tolerance in dB. Every implementation of a term SHALL pass all cases that exercise only terms it models, within the tolerance, and SHALL report skipped cases by id.

> **Status 2026-12-12 — PARTLY MET:** `tools/sim-lab` aggregates ranging RSSI with `round_half_up` (`indooro_sim/observation.py`) and so differs from the half-to-even rule on the vector cases `quantize-minus-71-5` and `quantize-minus-69-5`; the divergence is declared in `channel/README.md` and pinned by `tools/sim-lab/tests/test_channel_vectors.py`. Tracked: none.

#### Scenario: Path loss at reference and clamped distances
- **GIVEN** `p1m_dbm` -60, `path_loss_n` 2.0 and `d0_m` 0.3
- **WHEN** the mean RSSI is computed for 10 m, 100 m and 0.1 m
- **THEN** the results are -80, -100 and -49.542425 dBm within the tolerance

#### Scenario: Obstacle loss is capped
- **GIVEN** the model `count` with `shelf_loss_db` 6 and `max_shelf_loss_db` 24
- **WHEN** the loss is computed for 2 crossings and for 5 crossings
- **THEN** the results are 12 dB and 24 dB

#### Scenario: Body loss rises smoothly behind the user
- **GIVEN** `body_loss_db` 10
- **WHEN** the loss is computed for angles of 0, 90, 100, 135 and 180 degrees between heading and beacon bearing
- **THEN** the results are 0, 0, 0.301537, 5 and 10 dB

#### Scenario: Equality at the sensitivity limit is received
- **GIVEN** `sensitivity_dbm` -95
- **WHEN** the receive decision is evaluated for -95.0 and -95.1 dBm
- **THEN** the first is received and the second is not

#### Scenario: Quantisation rounds half to even
- **GIVEN** the values -70.5, -71.5, -70.4 and -70.6
- **WHEN** they are quantised to integer RSSI
- **THEN** the results are -70, -72, -70 and -71

### Requirement: Statistical conformance for random terms
For every random term that a generator models (fast fading, spatially correlated shadowing, packet loss, beacon offset) `channel/vectors/statistics.json` SHALL define the moment to reproduce, the number of draws and the tolerance as a multiple of the standard error. Each implementation SHALL test these moments with its own seeded generator. The capability SHALL NOT require, and no test SHALL assert, that two languages produce the same random draw for the same seed.

#### Scenario: Fast fading moments
- **GIVEN** `sigma_fast_db` 3.5 and the stated number of draws
- **WHEN** an implementation draws the fast-fading term with its own fixed seed
- **THEN** the sample mean is within the tolerance of 0 and the sample standard deviation within the tolerance of 3.5

#### Scenario: No cross-language draw comparison
- **GIVEN** the Python and the TypeScript tests
- **WHEN** their sources are searched for a comparison of a random draw against another language's output
- **THEN** none exists

### Requirement: Adoption preserves generator output
A generator that adopts the shared model SHALL produce exactly the same output as before the adoption for every committed scenario and seed. A golden test written before the change SHALL pin the output of the lab synthetic scenarios, the placement simulation on the demo plan and the field-script recordings, and SHALL pass unchanged after the change. The names of existing configuration fields that are hashed into run ids SHALL NOT change.

#### Scenario: Lab synthetic runs are unchanged
- **GIVEN** the eight scenarios of `SCENARIOS` in `tools/beacon-lab/src/data/synthetic.ts`, generated on the floor plan of `createDemoCampaign()` with their default seeds
- **WHEN** the runs are generated with the shared model functions
- **THEN** the hash of every run equals the hash recorded before the adoption

#### Scenario: Field fixtures are unchanged
- **GIVEN** `scripts/field/make_synthetic_walk.py` reading its constants from the profile `field-testroom`
- **WHEN** it writes to an empty directory
- **THEN** the files are byte-identical to the committed files under `swift/indooro-EinkaeuferFinal/NavigationFixtures/synthetic/`

#### Scenario: Placement simulation is unchanged
- **GIVEN** the demo plan, default settings and a fixed seed
- **WHEN** `simulate` runs with the shared mean model
- **THEN** every cell result equals the result recorded before the adoption

### Requirement: Generator and estimator parameters stay separate
Parameter profiles of this capability SHALL be used only by generators. Estimator defaults, including `DEFAULT_PATH_LOSS` of the lab, `StabilizedNavigationConfig` and the sim-lab prototype estimators, SHALL NOT be read from the profile file or imported from the shared channel module. A test SHALL fail when an estimator module imports the shared channel module or the profile file.

#### Scenario: Estimator default does not come from a profile
- **GIVEN** `tools/beacon-lab/src/core/defaults.ts`
- **WHEN** the separation test inspects its imports
- **THEN** it imports nothing from `src/channel/` and does not read the profile file

#### Scenario: Prototype estimator is independent
- **GIVEN** `tools/sim-lab/indooro_sim/estimators.py`
- **WHEN** the separation test inspects its imports
- **THEN** it imports neither the profile loader nor the channel parameter registry

### Requirement: Simulated data stays labelled
Every artefact generated from a channel profile SHALL keep the label `simulated` (recording `origin`) or the existing synthetic label of the generator. No document, report or test name produced by this capability SHALL describe a profile or a generated value as measured.

#### Scenario: Profile text
- **GIVEN** the profile file and `channel/README.md`
- **WHEN** the reference test checks every profile and searches the README profile table for the words "measured" and "gemessen"
- **THEN** every profile has `origin` `simulated` and a `sourceClass` from the allowed three, and the table has no row that describes a profile as measured

