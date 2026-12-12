# positioning-strategy Specification

## Purpose
Defines the common interface (`PositionEstimating`), the registry and the selection of positioning strategies, the headless replay tool `indooro-replay` with its comparison output schema, and the decision rule for replacing the baseline strategy. Implemented in `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation` (`PositionEstimating.swift`, `PositioningStrategyRegistry.swift`, `TrilaterationStrategy.swift`, `WeightedCentroidStrategy.swift`), `IndooroReplay`, `IndooroReplayCLI` and `scripts/field/positioning_verdict.py`.
## Requirements
### Requirement: Positioning strategies implement one interface
The module `IndooroNavigation` SHALL define the protocol `PositionEstimating` with these members: `id` (a `PositioningStrategyID`), `observe(_: BeaconObservation)`, `observe(_: MotionObservation)`, `estimate(at: TimeInterval) -> PositionEstimate`, `calibrate(to: SIMD2<Float>, at: TimeInterval) -> SIMD2<Float>`, `reconfigure(_: PositioningStrategyContext)` and `reset()`. `BeaconObservation` SHALL carry the fields of a `measurement` line (`t`, beacon name, source `rssi` or `ranging`, `rssi`, optional `accuracy`, `proximity`, `txPower`). `MotionObservation` SHALL be a cumulative step count or a heading with accuracy, each with a time. `PositionEstimate` SHALL carry: `t`, `strategy`, `point` (the position that navigation consumes, on the walkable graph, or nil), `rawPoint` (position before filtering, or nil), `confidence` (0 to 1), `spreadMeters` (optional), `aisleID` (optional), `aisleProbability` (optional, 0 to 1), `beaconsUsed` (integer) and `wasHeld` (boolean). The consumers `NavigationReplay` and `BeaconManager` SHALL use positions only through this interface. The protocol file SHALL import no Apple-only framework.

#### Scenario: Estimate without observations
- **GIVEN** a freshly created strategy and no observation
- **WHEN** `estimate(at:)` is called
- **THEN** `point` and `rawPoint` are nil, `beaconsUsed` is 0 and `confidence` is 0

#### Scenario: Optional uncertainty fields stay empty for the baseline
- **GIVEN** the strategy `trilateration`
- **WHEN** it produces any estimate
- **THEN** `spreadMeters`, `aisleID` and `aisleProbability` are nil (the consumers use them only when a strategy fills them; filling them for `trilateration` belongs to `use-aisle-confidence-in-navigation`)

#### Scenario: Interface builds on Linux
- **GIVEN** the Linux CI job of `port-navigation-core-to-linux`
- **WHEN** `swift build --build-tests` runs for `Packages/IndooroKit`
- **THEN** the protocol, the types and the strategy `trilateration` compile without a platform guard

### Requirement: The current pipeline is the strategy trilateration without behaviour change
The module SHALL provide a strategy with id `trilateration` that wraps `PositioningPipeline`, `BeaconMeasurementStore` and `RSSISampleBuffer` and feeds them exactly as `NavigationReplay` does today: an `rssi` observation with value 0 or 127 is dropped, other `rssi` observations go into the sample buffer with their `txPower`, a `ranging` observation is stored with the quality of `PositioningPipeline.rangingQuality`, step and heading observations reach the pipeline, `estimate(at:)` runs `tick` and then empties the sample buffer, `calibrate` and `reset` map to the pipeline calibration and to clearing samples, measurements and the solver seed. `reconfigure` SHALL replace graph, bounds and beacons and reset the filter state like a layout rebuild does today while keeping stored measurements. With the default configuration the replay of every recording SHALL give the same ticks and the same `ReplayMetrics` as before this change: positions, confidence and counts identical bit for bit on the platform that recorded the golden files, and within the tolerances of the policy in `swift/indooro-EinkaeuferFinal/TESTING.md` on other platforms.

#### Scenario: Golden trace of the synthetic test room
- **GIVEN** the golden file recorded from the code before this change for `NavigationFixtures/synthetic/synthetic-testraum-2026-10-19-1.jsonl` with its layout
- **WHEN** `NavigationReplay.run` runs on the refactored code
- **THEN** every tick has the same `solved`, `projected`, `confidence`, `beaconsUsed`, `routeRebuild` and `stopChange` (bit patterns equal on macOS) and `ReplayMetrics` is equal

#### Scenario: Golden traces on Linux
- **GIVEN** the same golden files and the Linux CI job
- **WHEN** the golden-trace test runs
- **THEN** positions are within 1e-3 m, confidence within 1e-4 and integer metrics are equal (values of the policy in `TESTING.md`, which wins if it differs)

#### Scenario: Layout rebuild keeps measurements
- **GIVEN** a strategy with two stored ranging measurements
- **WHEN** `reconfigure` is called with a new context
- **THEN** the measurements are still stored and the filter state starts from scratch, as the app behaves today

#### Scenario: Calibration
- **GIVEN** a strategy and a walkable point P
- **WHEN** `calibrate(to: P, at: t)` is called
- **THEN** the returned point equals the point that `PositioningPipeline.calibrate` returns for P and the next estimate starts from it

### Requirement: The strategy is selected by configuration and the default does not change
A strategy id SHALL be resolved from, in this order: the command line option `--strategy`, the DEBUG environment variable `INDOORO_POSITIONING_STRATEGY`, the Info.plist key `IndooroPositioningStrategy`, and finally the default `trilateration`. `PositioningStrategyRegistry.make(id:context:)` SHALL return the strategy or throw for an unknown id. The app SHALL treat an unknown or empty value as the default and write one log line naming the value; the command line SHALL exit with code 2 and list the known ids. The command line `indooro-replay` SHALL NOT read the environment variable: it uses `--strategy`/`--strategies` or the default, so a replay never changes with the shell. A Release build with no key set SHALL run `trilateration`; the shipped `Info.plist` sets no such key, so a release build runs only `trilateration`; the candidate `gridBayes` is chosen in practice only in DEBUG builds (settings picker, environment variable). `PositioningStrategyRegistry.availableIDs` SHALL list exactly the ids that can be created; tests MAY register further strategies in a test-only registry instance.

#### Scenario: No configuration
- **GIVEN** no option, no variable and no Info.plist key
- **WHEN** the id is resolved
- **THEN** the result is `trilateration`

#### Scenario: Unknown id in the app
- **GIVEN** the Info.plist key `IndooroPositioningStrategy` set to `kalman2`
- **WHEN** the app starts
- **THEN** it runs `trilateration` and logs "unknown positioning strategy kalman2"

#### Scenario: Unknown id on the command line
- **GIVEN** `indooro-replay rec.jsonl --layout l.json --strategies trilateration,kalman2`
- **WHEN** the command runs
- **THEN** it exits with code 2 and prints the known ids

### Requirement: The app obtains its strategy from the registry
`BeaconManager` SHALL create its position estimator through `PositioningStrategyRegistry` and SHALL feed it only through `observe`, `estimate`, `calibrate`, `reconfigure` and `reset`. The measurement store and the RSSI buffer SHALL no longer be owned by `BeaconManager`; the per-beacon values it shows in the debug view (RSSI, distance, last seen, quality, tx power) SHALL be read through the diagnostic accessor `beaconReadings(at:)` of the strategy protocol extension, which is empty for strategies that do not provide it. With the default strategy the marker positions, the route ticks and the recorded `indooro-recording` lines SHALL be unchanged.

> **Status 2026-12-12 — UNVERIFIED:** the call sequence of the strategy path is tested bit-identical against the legacy chain by synthetic tests (`BeaconManagerAdapterParityTests`), but no before/after device walk exists: the repository holds no real recording. Tracked: none.

#### Scenario: Device walk with the default strategy
- **GIVEN** a DEBUG build on an iPhone in the test room with the default configuration
- **WHEN** the same walk is recorded before and after this change and both recordings are replayed
- **THEN** the replay figures (median, P90, outage rate, jump rate) of both are within the run-to-run spread of two recordings of the old build

#### Scenario: Debug beacon list
- **GIVEN** the debug view with the default strategy
- **WHEN** a beacon is heard
- **THEN** RSSI, distance, last seen and quality are shown as before

### Requirement: Headless replay runs any number of strategies over one recording
The package `Packages/IndooroKit` SHALL provide the executable product `indooro-replay` (and the library target `IndooroReplay` behind it) that builds and runs on macOS and on Linux with the portable target set. Call: `indooro-replay <recording.jsonl> --layout <layout.json> [--strategies <id,id,...>] [--out <dir>] [--name <name>] [--warmup <seconds>]`; `--strategies` defaults to `trilateration`. All strategies SHALL see the same observations, the same tick schedule (virtual clock from the first line, one tick every `updateIntervalSeconds`, lines up to the tick time first, no tick inside the warm-up), the same warm-up and the same layout. Exit codes: 0 done, 2 wrong call, unreadable input or unknown strategy, 3 no epoch with truth (files are still written). The command SHALL NOT use the network, a feature flag or any app target.

#### Scenario: One strategy on Linux
- **GIVEN** the synthetic test-room recording and layout and `--strategies trilateration`
- **WHEN** `swift run indooro-replay` runs in the Linux CI container
- **THEN** it exits with code 0 and writes the JSON, CSV, text summary and one tick CSV

#### Scenario: Two strategies on the same epochs
- **GIVEN** a test-only second strategy `nearest-beacon` registered in the test registry
- **WHEN** the replay library runs `[trilateration, nearest-beacon]`
- **THEN** the epochs list holds one estimate per strategy at each tick time and the summary holds one figure block per strategy

#### Scenario: Existing field script invocation
- **GIVEN** the existing invocation of `scripts/field/compare_positioning.py` with a recording, `--work-dir` and `--layout`
- **WHEN** it runs its Swift comparison step
- **THEN** it invokes IndooroKit’s `indooro-replay`, preserves the CLI arguments and exit handling, and writes the expected report files

#### Scenario: Wrong call
- **GIVEN** no `--layout`
- **WHEN** the command runs
- **THEN** it prints the usage text and exits with code 2

### Requirement: Replay output uses the schema indooro-position-comparison/2
The JSON output SHALL have the schema `indooro-position-comparison/2` with the keys `schema`, `origin` (one of `measured`, `simulated`, `external`, `unknown`), `unit` (`m`), `recording` (`name`, `lines`, `sha256`), `session` (or null), `layout` (`shopName`, `gridWidth`, `gridHeight`), `config` (`updateIntervalSeconds`, `warmupSeconds`, `lowConfidenceThreshold`, `motionAided`), `strategies` (list of `id`, `label`), `epochs` (list of `t`, `truth` and `estimates`, an object keyed by strategy id with `position`, `raw`, `confidence`, `beacons`, `trusted`, `spreadMeters`, `aisleID`, `aisleProbability`), `summary` (object keyed by strategy id with the figures of the requirement `Truth reference and figures of the replay`) and `warnings`. Positions SHALL be metres rounded to 1e-6; keys SHALL be sorted; `null` SHALL mean "nothing displayed" for positions and "not provided" for `spreadMeters`, `aisleID` and `aisleProbability`. A `/2` recording or a recording without an explicit origin SHALL resolve to `unknown` regardless of filename. Readers of schema `/1` (Lab, field scripts) SHALL keep working until their own changes migrate them.

#### Scenario: Example epoch
- **GIVEN** the strategy `trilateration` at t = 1792000001.4 with a displayed point (1.5, 4.801377), four beacons, confidence 0.618942 and truth (1, 5)
- **WHEN** the JSON is written
- **THEN** the epoch holds `"truth":{"x":1,"y":5}` and under `estimates.trilateration` `"position":{"x":1.5,"y":4.801377}`, `"beacons":4`, `"confidence":0.618942` and `"spreadMeters":null`

#### Scenario: Origin of a renamed legacy recording
- **GIVEN** a `/2` recording copied from a rehearsal name to a field-style name
- **WHEN** both files are replayed
- **THEN** both results carry `origin: unknown` and neither counts as measured evidence

### Requirement: Truth reference and figures of the replay
The truth reference SHALL be taken from the `truth` lines with a `marker` (identical consecutive markers form a hold, otherwise linear interpolation between markers, none outside the marker range); `truth` lines of kind `continuous` (recording format 3) SHALL be used by position, interpolating between consecutive lines; inside the time range of the continuous lines they take precedence over markers, outside that range the marker rules apply. Per strategy the summary SHALL state: epochs, epochs with truth, valid and failed estimates, outage rate, mean, median, RMSE, P90, P95, maximum error, the shares within 2, 3 and 5 m, the number of consecutive pairs, jumps and the jump rate (definitions unchanged from `Positioning/Compare/ComparisonMetrics.swift` before this change; the moved unit tests SHALL pass unchanged). A recording without `truth` lines SHALL give zero epochs with truth, no accuracy figure and exit code 3.

#### Scenario: Hold between equal markers
- **GIVEN** truth markers M1 (1, 5) at t = 0 and M1 (1, 5) at t = 10
- **WHEN** the truth is read at t = 5
- **THEN** it is (1, 5)

#### Scenario: Missing truth
- **GIVEN** a recording with no `truth` line
- **WHEN** the command runs
- **THEN** positions are written, no accuracy figure is printed, the summary says that no evaluation is possible and the exit code is 3

### Requirement: Replay output is deterministic and labelled
Two runs with the same recording, layout, strategies and warm-up SHALL write byte-identical JSON, CSV and text files on the same platform. The SHA-256 of the recording SHALL be computed without CryptoKit, so that the command builds on Linux. A result whose `origin` is `simulated` or `external` SHALL carry the label SYNTHETIC in the text summary and the JSON `warnings` and SHALL state that it is not a measurement. A result with origin `unknown` SHALL show it in summaries and propagate it in machine output. The summary SHALL state role and scenario from the `session` line, or that they are missing.

#### Scenario: Same input twice
- **GIVEN** one recording, one layout and one strategy list
- **WHEN** the command runs twice
- **THEN** all written files are byte-identical

#### Scenario: Synthetic label
- **GIVEN** a recording whose session explicitly declares origin `simulated`
- **WHEN** the summary is printed
- **THEN** it starts with the label SYNTHETIC and the statement "not a measurement"

#### Scenario: SHA-256 without CryptoKit
- **GIVEN** the bytes `abc`
- **WHEN** the replay library hashes them
- **THEN** the result is `ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad`

### Requirement: Pre-registered decision rule compares strategies
`docs/pilot-readiness/hardware/POSITIONING_DECISION.md` SHALL state, before any real recording has been compared, which figures decide whether a candidate strategy replaces a baseline strategy, the minimum data (at least 3 explicitly measured evaluation runs, otherwise the result is exploratory and the decision is "not yet"), the tolerance below which two figures count as equal, the possible outcomes and the limits of the offline replay. The thresholds and the outcome table of the previous version SHALL stay unchanged by this change; only the roles `current` and `engine` are replaced by `baseline` and `candidate` (default baseline `trilateration`). The document SHALL be marked as a proposal until the team confirms it. An unknown origin SHALL NOT count toward the measured minimum. No build SHALL switch the default strategy as a result of this change.

#### Scenario: Fewer than three evaluation runs
- **GIVEN** two evaluation runs with a better candidate on all figures
- **WHEN** the rule is applied
- **THEN** the result is exploratory and the decision is "not yet"

#### Scenario: Single strategy in the output
- **GIVEN** a comparison file with only `trilateration`
- **WHEN** `scripts/field/positioning_verdict.py` runs
- **THEN** it prints the figures of the strategy and the line "no candidate strategy: no decision applicable" and exits with code 0

### Requirement: A weighted-centroid reference strategy exists for benchmarks

The navigation core SHALL provide a second strategy with id `weightedCentroid` that implements `PositionEstimating`. Its estimate SHALL be the centroid of the positions of the up to four beacons with the strongest fresh RSSI, weighted by linear received power, snapped to the nearest walkable cell. It SHALL report no aisle probability. It SHALL be selectable only through the replay CLI and test configuration. The app configuration SHALL reject it as `positioningStrategy`, so it can never become the shipped default. Its purpose is to be a simple reference in benchmarks: a candidate strategy that does not beat it has no justification.

#### Scenario: Centroid of two equal beacons
- **GIVEN** two beacons at (0, 0) and (4, 0) heard with the same RSSI within the freshness window and no other beacon
- **WHEN** the `weightedCentroid` strategy is asked for an estimate
- **THEN** the estimate is the walkable cell nearest to (2, 0) and the aisle probability is absent

#### Scenario: Not selectable in the app
- **GIVEN** the app configuration value `positioningStrategy = weightedCentroid`
- **WHEN** the app resolves its positioning strategy
- **THEN** it uses `trilateration` and logs that the configured strategy is reference-only

### Requirement: Non-finite figures are never computed

`scripts/field/positioning_verdict.py` SHALL treat a figure (`epochsWithTruth`, `median`, `p90`, `outageRate`, `jumpRate`) of the baseline or candidate strategy that is `NaN`, `Infinity`, `-Infinity` or an integer too large for a floating-point number like a missing figure. A run with such a figure, or with a non-finite difference, SHALL be rejected with the reason "nicht berechenbar" and SHALL NOT count toward the verdict. When no run is accepted the verdict SHALL be `EXPLORATIV`. The verdict `GLEICHWERTIG` SHALL NOT result from a figure that was not computed.

#### Scenario: NaN candidate figures

- **GIVEN** three measured evaluation runs with 200 epochs, a finite baseline, and `median` and `p90` NaN for the candidate
- **WHEN** `positioning_verdict.evaluate` runs
- **THEN** all three runs are rejected with a reason containing "nicht berechenbar", no run is accepted and the verdict is `EXPLORATIV`

#### Scenario: Infinite figure in either strategy

- **GIVEN** a run whose candidate `p90` is `Infinity`, and another whose baseline `median` is `-Infinity`
- **WHEN** `qualify` runs for each
- **THEN** each returns no run and a reason containing "nicht berechenbar"

#### Scenario: Non-finite epoch count

- **GIVEN** a run whose `epochsWithTruth` is NaN
- **WHEN** `qualify` runs
- **THEN** the run is rejected and does not count

#### Scenario: Integer beyond the float range

- **GIVEN** a run whose candidate `median` is the JSON integer `1` followed by 400 zeros
- **WHEN** `qualify` runs
- **THEN** it returns no run and a reason containing "nicht berechenbar" and raises no exception

#### Scenario: Legacy schema is covered

- **GIVEN** three measured `indooro-position-comparison/1` runs whose `engine` figures are NaN
- **WHEN** `positioning_verdict.evaluate` runs
- **THEN** no run is accepted and the verdict is `EXPLORATIV`

#### Scenario: Finite input is unchanged

- **GIVEN** three runs with identical finite figures
- **WHEN** `positioning_verdict.evaluate` runs
- **THEN** the verdict is `GLEICHWERTIG` as before

