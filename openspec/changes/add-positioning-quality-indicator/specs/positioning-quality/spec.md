## ADDED Requirements

### Requirement: Every position estimate carries an explainable quality value
The module `IndooroNavigation` SHALL define the value type `EstimateQuality` with the fields `score` (Float, 0 to 1), `grade` (`EstimateQualityGrade`: `none`, `poor`, `fair`, `good`, in this order) and `components` (`EstimateQualityComponents`: `beaconCount` Int, `residualMeters` optional Float, `spreadMeters` optional Float, `meanMeasurementAgeSeconds` optional Float, `wasHeld` Bool). `PositionEstimate` (defined by `add-positioning-strategy-interface`) SHALL carry a non-optional `quality` field, and `ReplayTick` SHALL carry the quality of its tick. The types SHALL import no Apple-only framework and SHALL build on Linux without a platform guard. The quality SHALL describe the estimate only; it SHALL NOT be an input to any estimator, route, off-route rule or confidence value.

#### Scenario: Estimate without observations
- **GIVEN** a freshly created strategy `trilateration` and no observation
- **WHEN** `estimate(at:)` is called
- **THEN** `quality.grade` is `none`, `quality.score` is 0 and `quality.components.beaconCount` is 0

#### Scenario: Interface builds on Linux
- **GIVEN** the Linux CI job `swift-linux.yaml`
- **WHEN** `swift build --build-tests` and `swift test` run for `Packages/IndooroKit`
- **THEN** the quality types and their tests compile and pass without a platform guard

### Requirement: The quality score follows one pure, documented rule
`EstimateQualityModel.evaluate(_:hasPosition:config:)` SHALL be a pure function: no stored state, no clock, no randomness, the same inputs give the same output bit for bit. It SHALL compute the component scores `beaconScore = clamp(beaconCount / fullBeaconCount)`, `accuracyScore` from `residualMeters` as `clamp(1 - residual / residualFullPenaltyMeters)` and from `spreadMeters` as `clamp(1 - spread / spreadFullPenaltyMeters)` (the smaller one if both are present, absent if neither), and `freshnessScore = clamp(1 - meanMeasurementAgeSeconds / staleSeconds)` (absent without an age). The score SHALL be the mean of the present component scores weighted 0.35, 0.40 and 0.25 and renormalised over the present ones, capped at `heldScoreCap` when `wasHeld` is true, and exactly 0 when `hasPosition` is false. The grade SHALL be `none` when `hasPosition` is false, otherwise `good` for a score of at least `goodAtScore`, `fair` for at least `fairAtScore`, else `poor`. A component value that is not finite SHALL be treated as absent and a negative age as 0. All constants SHALL be named members of `EstimateQualityConfig`, marked provisional, with the defaults `fullBeaconCount` 5, `residualFullPenaltyMeters` 2.2, `spreadFullPenaltyMeters` 4.0, `staleSeconds` 2.0, `heldScoreCap` 0.5, `goodAtScore` 0.70, `fairAtScore` 0.40.

#### Scenario: Five fresh beacons with a small residual
- **GIVEN** components `beaconCount` 5, `residualMeters` 0.2, `meanMeasurementAgeSeconds` 0.2, `wasHeld` false, and `hasPosition` true
- **WHEN** the model evaluates them with the default config
- **THEN** the score is `(0.35 * 1 + 0.40 * (1 - 0.2/2.2) + 0.25 * (1 - 0.2/2.0)) / 1.0`, about 0.94, and the grade is `good`

#### Scenario: Three stale beacons with a large residual
- **GIVEN** `beaconCount` 3, `residualMeters` 2.0, `meanMeasurementAgeSeconds` 1.8, `wasHeld` false, `hasPosition` true
- **WHEN** the model evaluates them
- **THEN** the score is about 0.27 (0.35 * 0.6 + 0.40 * 0.0909 + 0.25 * 0.1) and the grade is `poor`

#### Scenario: Held estimate is capped
- **GIVEN** components that alone would score 0.94 and `wasHeld` true
- **WHEN** the model evaluates them
- **THEN** the score is 0.5 and the grade is `fair`

#### Scenario: No position gives no quality
- **GIVEN** `beaconCount` 2 and `hasPosition` false
- **WHEN** the model evaluates them
- **THEN** the score is 0, the grade is `none` and the components are returned unchanged

#### Scenario: Missing components are renormalised
- **GIVEN** `beaconCount` 5, no residual, no spread, no age, `hasPosition` true
- **WHEN** the model evaluates them
- **THEN** the score is 1.0 (only the beacon component is present) and the grade is `good`

#### Scenario: Boundaries and invalid values
- **GIVEN** a score of exactly 0.70, a score of exactly 0.40, and a residual of NaN
- **WHEN** the model grades them
- **THEN** 0.70 is `good`, 0.40 is `fair`, and the NaN residual is treated as absent without a crash

#### Scenario: Determinism
- **GIVEN** the same components evaluated twice, in separate processes
- **WHEN** the results are compared
- **THEN** score, grade and components are equal bit for bit

### Requirement: The trilateration pipeline exposes the inputs of the quality
`PositioningTick` SHALL gain the additive fields `beaconCount` (number of fresh measurements used at the tick), `solverResidualMeters` (the solver residual, nil when there is no solution) and `meanMeasurementAgeSeconds` (mean `ageSeconds` of the used measurements, nil when there are none). The values of the existing fields `timestamp`, `solvedPoint`, `confidence`, `wasHeld` and `projectedPoint` SHALL NOT change for any input. `TrilaterationStrategy` SHALL build `PositionEstimate.quality` from these fields with `hasPosition` equal to `projectedPoint != nil`, and its `beaconCount` SHALL equal `PositionEstimate.beaconsUsed`. The strategy SHALL NOT fill `spreadMeters`.

#### Scenario: Fields on a solved tick
- **GIVEN** the synthetic test room of `NavigationFixtures` with four fresh beacons
- **WHEN** one tick solves
- **THEN** `beaconCount` is 4, `solverResidualMeters` is non-nil and finite, `meanMeasurementAgeSeconds` is between 0 and `staleMeasurementSeconds`, and the quality grade is not `none`

#### Scenario: Fields on a tick without solution
- **GIVEN** only two fresh beacons (fewer than `minBeaconCountForSolution`)
- **WHEN** a tick runs
- **THEN** `solvedPoint` and `projectedPoint` are nil, `solverResidualMeters` is nil, `beaconCount` is 2 and the quality grade is `none`

#### Scenario: Replay output does not change
- **GIVEN** every recording of the golden-trace set of `add-positioning-strategy-interface`
- **WHEN** `NavigationReplay` runs before and after this change
- **THEN** all ticks (`t`, `solved`, `projected`, `confidence`, `beaconsUsed`, `routeRebuild`, `stopChange`) and every `ReplayMetrics` value are identical, and the golden files are not rewritten

#### Scenario: Replay tick carries the quality
- **GIVEN** a replay of `synthetic-testraum-2026-10-19-1.jsonl`
- **WHEN** `onTick` receives the ticks
- **THEN** each `ReplayTick.quality` equals the quality of the estimate of the same tick, ticks with `projected == nil` have grade `none`, and `NavigationReplay.csv(ticks:)` keeps its existing header and columns

### Requirement: Other strategies compute the quality from the same model
A strategy other than `trilateration` SHALL fill `PositionEstimate.quality` by calling `EstimateQualityModel.evaluate` with the components it has: it SHALL pass nil for a component it cannot provide and SHALL NOT invent a residual. No change of the model SHALL be needed to add a strategy.

#### Scenario: Test strategy without residual
- **GIVEN** a test-local stub strategy (defined in the test file; `NearestBeaconStrategy` of `IndooroNavigationTestKit` has no spread) that reports a position, a spread of 1.0 m, three beacons and no residual
- **WHEN** it estimates
- **THEN** its quality uses the spread for the accuracy component, `residualMeters` is nil and the score equals the rule of the model for those components

### Requirement: The debug diagnosis shows the quality
In DEBUG builds the app SHALL show the latest quality in the "Diagnose" section of the settings sheet: the German grade label (`none` "Keine Ortung", `poor` "Schwach", `fair` "Mittel", `good` "Gut"), the score with one decimal (decimal comma), and a line with beacon count, residual and measurement age, leaving out absent components. The quality SHALL NOT be shown in release builds, SHALL NOT change the position marker, route or any navigation behaviour, and the grade SHALL NOT be signalled by colour alone. The text SHALL be described as an indicator, never as an accuracy or error estimate.

#### Scenario: German summary text
- **GIVEN** an `EstimateQuality` with grade `fair`, score 0.55, `beaconCount` 4, `residualMeters` 1.2, `meanMeasurementAgeSeconds` 0.6
- **WHEN** `germanSummary` is built
- **THEN** it is exactly "Mittel (0,6) · 4 Beacons, Restfehler 1,2 m, Alter 0,6 s" (decimal comma fixed, independent of the device locale; rounding half away from zero to one decimal) and a nil component is omitted together with its separator

#### Scenario: Release build
- **GIVEN** a release build of the app
- **WHEN** the settings sheet is shown
- **THEN** no quality row exists (the code is inside `#if DEBUG`)

#### Scenario: Live display on a walk
- **GIVEN** a DEBUG build on an iPhone in the test room with beacons
- **WHEN** a beacon is covered
- **THEN** the displayed beacon count drops and the grade does not rise (tagged device task, not claimed by the routine)
