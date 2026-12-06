## ADDED Requirements

### Requirement: PDR fusion is a selectable strategy and not the default
The module `IndooroNavigation` SHALL provide a position estimation strategy with id `pdrFusion` (class `PDRFusionStrategy`) behind the `PositionEstimating` interface, registered in `PositioningStrategyRegistry` of `add-positioning-strategy-interface` under the id `pdrFusion`. The id resolved when no option, environment variable or Info.plist value is set SHALL remain `trilateration`. Selection SHALL be possible in DEBUG builds (environment variable `INDOORO_POSITIONING_STRATEGY`) and by the replay command line option `--strategy pdrFusion`; no Release default SHALL change. The strategy SHALL wrap one inner strategy chosen by `PDRFusionConfig.innerStrategy` (default `trilateration`) and SHALL be constructible only when the inner id is registered. The source files of the strategy SHALL import no Apple-only framework (`simd` only under `#if canImport(simd)`).

#### Scenario: Default is unchanged
- **GIVEN** no command line option, no environment variable and no Info.plist value
- **WHEN** `PositioningStrategyID.resolve(option:environment:infoValue:)` runs
- **THEN** the result equals `trilateration`

#### Scenario: Unknown inner strategy is rejected
- **GIVEN** `PDRFusionConfig.innerStrategy` names an id that is not registered
- **WHEN** the registry makes `pdrFusion`
- **THEN** it fails with an error that names the missing id and returns no strategy

### Requirement: Motion input is consumed by the fusion and never forwarded to the inner strategy
`PDRFusionStrategy` SHALL forward every `BeaconObservation` to the inner strategy unchanged and SHALL NOT forward any `MotionObservation`. It SHALL process `MotionObservation.steps(cumulative:t:)` and `.heading(degrees:accuracy:t:)` itself with the semantics of `MotionTracker`: the first step observation sets the base, a decreasing counter resets the base, and a heading is valid only when `0 <= accuracy <= MotionConfig.headingMaxAccuracyDegrees` and not older than `MotionConfig.headingMaxAgeSeconds`. The compass degrees SHALL be converted to a map direction as `MotionTracker` does (0 degrees = map up, y down, direction `(sin(pi - bearing), cos(pi - bearing))`). The flag `MotionConfig.motionAided` SHALL have no effect on `pdrFusion`.

#### Scenario: Inner strategy never sees motion
- **GIVEN** a `pdrFusion` strategy over a recording inner strategy
- **WHEN** step and heading observations are delivered
- **THEN** the inner strategy has received zero motion observations and all beacon observations in the original order

#### Scenario: Compass east is map east
- **GIVEN** a valid heading of 90 degrees with accuracy 10
- **WHEN** the fusion converts it
- **THEN** the map direction is `(1, 0)` within 1e-6, and 0 degrees gives `(0, -1)`

### Requirement: Replay delivers motion lines to a strategy that consumes motion
`NavigationReplay` SHALL keep `step` and `heading` lines in the timeline when the selected strategy consumes motion observations, even when `MotionConfig.motionAided` is false, and SHALL deliver them to the strategy as `MotionObservation` in time order. For a strategy that does not consume motion and for `motionAided` false, the timeline filter SHALL behave exactly as before (golden traces of `trilateration` unchanged).

#### Scenario: Trilateration replay is unchanged
- **GIVEN** a recording with `step` and `heading` lines and the strategy `trilateration` with `motionAided` false
- **WHEN** the replay runs before and after this change
- **THEN** all ticks and metrics are equal (the golden traces of EP-05 pass)

#### Scenario: Motion lines reach the fusion
- **GIVEN** the same recording and the strategy `pdrFusion`
- **WHEN** the replay runs
- **THEN** the fusion has received every `step` and `heading` line of the recording, in time order

### Requirement: The state is a walkable point with an isotropic variance
The strategy SHALL keep a state `(p, v)` where `p` is a map point on the walkable graph (a projection by `WalkableProjector`) and `v` is a variance in square metres, or no state. The first valid BLE measurement SHALL set `p` to its projection and `v` to the measurement variance `r`. A state SHALL be absent before the first measurement and after `reset()`. `calibrate(to:at:)` SHALL calibrate the inner strategy, set `p` to the projected point, set `v` to `PDRFusionConfig.calibrationVariance` (default 1.0) and discard unconsumed steps.

#### Scenario: Cold start
- **GIVEN** no state and an inner estimate with raw point (6.2, 4.4) and confidence 1.0 without spread
- **WHEN** `estimate(at:)` is called
- **THEN** `p` is the walkable projection of (6.2, 4.4), `v` equals 6.25 (`r` = (2.5 / 1.0)^2), and `spreadMeters` equals 2.5

#### Scenario: Reset clears the state
- **GIVEN** a strategy with a state
- **WHEN** `reset()` is called and `estimate(at:)` is called with an inner strategy that has no solution
- **THEN** `point` is nil and `spreadMeters` is nil

### Requirement: Steps advance the point along the walkable graph
For each tick, the strategy SHALL consume the new steps `n` since the last tick and, when `n > 0` and a valid heading exists, advance `p` by the distance `d = n * stepLengthMeters` (default 0.7 m from `MotionConfig.stepLengthMeters`) with the pure function `GraphAdvance.advance(graph:from:heading:distance:toleranceRadians:)`. The function SHALL start at the nearest projection of `p` on an edge; choose the travel direction along that edge by the larger dot product with the heading, moving only if the cosine of the angle is at least `cos(MotionConfig.headingToleranceRadians)`; walk along the polyline; at an end node choose among the outgoing edges except the one just used the one with the largest dot product, requiring the same cosine bound, ties broken by the smaller neighbour node id and then the smaller edge id; stop at the node when no edge qualifies or after 64 edges; and return the end point and the travelled distance. The result SHALL never lie off the walkable graph. A position SHALL NOT move when no valid heading exists.

#### Scenario: Straight advance
- **GIVEN** a free 12 x 3 grid graph, `p` = (2.5, 1.5), heading 90 degrees (east), three steps of 0.7 m
- **WHEN** the tick advances
- **THEN** `p` is (4.6, 1.5) within 1e-4 and the travelled distance is 2.1 m

#### Scenario: Blocked cell stops the walk
- **GIVEN** the same grid with the cell (4, 1) blocked, `p` = (2.5, 1.5), heading east, distance 3.0 m
- **WHEN** `GraphAdvance.advance` runs
- **THEN** it returns (3.5, 1.5) and a travelled distance of 1.0 m

#### Scenario: Heading against the corridor does not move
- **GIVEN** a corridor along x (a free 12 x 1 grid), `p` = (5.5, 0.5), heading 0 degrees (map up)
- **WHEN** `GraphAdvance.advance` runs with distance 1.4 m
- **THEN** it returns `p` unchanged and a travelled distance of 0

#### Scenario: Tie at a junction is deterministic
- **GIVEN** a free grid, `p` at the node (2.5, 2.5) and a heading exactly between east and south (135 degrees compass)
- **WHEN** `GraphAdvance.advance` runs twice
- **THEN** both runs choose the east neighbour (smaller node id) and return equal results

### Requirement: Variance grows with every source of motion uncertainty
After each prediction the strategy SHALL add to `v`: for an advance of travelled distance `d` with heading accuracy `a` degrees, `d^2 * (sigmaLen^2 + sin(max(a, headingSigmaFloorDegrees) in radians)^2)` with `sigmaLen` = 0.15 and `headingSigmaFloorDegrees` = 8; for the unmoved part of a requested distance `u` (no valid heading, blocked, outside tolerance), `u^2`; while standing (no step for `MotionConfig.standingAfterSeconds`), `standingVariancePerSecond * dt` (default 0.01); and, when the strategy has never received a step observation, `(fallbackSpeedMps * dt)^2` with `fallbackSpeedMps` = 1.0 so that the output follows the BLE estimate. `dt` is the time since the last tick. All constants SHALL be fields of `PDRFusionConfig`, marked `provisional`.

#### Scenario: One step with a good heading
- **GIVEN** a state with `v` = 1.0 and one step advanced fully (d = 0.7) with heading accuracy 10 degrees
- **WHEN** the prediction runs
- **THEN** `v` equals 1.0258 within 1e-4

#### Scenario: Steps without heading
- **GIVEN** a state with `v` = 1.0 and two new steps (1.4 m) but no valid heading
- **WHEN** the prediction runs
- **THEN** `p` is unchanged and `v` equals 2.96 within 1e-4

#### Scenario: No step data at all
- **GIVEN** a state with `v` = 1.0 and no step observation ever received
- **WHEN** a tick of 0.35 s runs
- **THEN** `v` equals 1.1225 within 1e-4

### Requirement: The inner BLE estimate corrects the state with a gated Kalman update
The strategy SHALL use the inner `PositionEstimate` as a measurement `z` only when `rawPoint` (else `point`) is non-nil, `wasHeld` is false, and at least `PDRFusionConfig.bleUpdateIntervalSeconds` (default 1.0) have passed since the last accepted update. The measurement variance `r` SHALL be `spreadMeters^2` when the inner estimate has a spread, else `(bleSigmaMeters / max(confidence, confidenceFloor))^2` with `bleSigmaMeters` = 2.5 and `confidenceFloor` = 0.2. With `m = |z - p| / sqrt(v + r)`: when `m <= gateSigmas` (default 3) the strategy SHALL apply `K = v / (v + r)`, `p = project(p + K (z - p))`, `v = max((1 - K) v, minVariance)` with `minVariance` = 0.25. When `m > gateSigmas` the strategy SHALL keep `p`, set `wasHeld` true and count the outlier; after `outlierConfirmations` (default 3) consecutive outliers whose points lie within `outlierClusterRadiusMeters` (default 2.0) of their running mean, it SHALL re-initialise `p` to the projected mean and `v` to the mean of the three `r` values. An accepted update SHALL reset the outlier count.

#### Scenario: Equal variances split the difference
- **GIVEN** `p` = (5.0, 3.0), `v` = 4.0, and a measurement at (7.0, 3.0) with `r` = 4.0
- **WHEN** the update runs on a graph where both points are walkable
- **THEN** the new `p` is (6.0, 3.0), the new `v` is 2.0, and `wasHeld` is false

#### Scenario: A single outlier is held
- **GIVEN** `v` = 4.0, `r` = 4.0 and a measurement 9 m away (gate 3 x 2.83 = 8.49 m)
- **WHEN** the update runs
- **THEN** `p` and `v` are unchanged, `wasHeld` is true

#### Scenario: Three consistent outliers re-initialise
- **GIVEN** three measurements, 1.0 s apart, each about 12 m from `p` and within 2 m of each other
- **WHEN** the third is processed
- **THEN** `p` is the projection of their mean and `v` is the mean of the three `r`

#### Scenario: Updates are rate limited
- **GIVEN** an accepted update at t = 10.0 s
- **WHEN** the inner strategy delivers a new estimate at t = 10.35 s
- **THEN** the state is not corrected and only the prediction runs

### Requirement: Standing keeps the estimate still and walking follows the steps
While the shopper stands (no step for `standingAfterSeconds`) and the BLE estimate scatters, the fused `point` SHALL scatter less than the inner `point`. During a walk with steps and valid heading, the fused point SHALL advance between BLE updates by the step distance.

#### Scenario: Standing jitter is lower than the inner jitter
- **GIVEN** a scripted inner strategy that returns a point scattered with a fixed pseudo-random sequence (sigma 1.5 m) around (8.5, 4.5) for 60 s while the step counter stays constant after one initial step observation (so that step data exists and standing is detected)
- **WHEN** the fusion runs
- **THEN** the standard deviation of the fused `point` over the last 30 s is below half of the standard deviation of the inner raw points

#### Scenario: Walking is smoother than BLE alone
- **GIVEN** a synthetic walk of 20 m at 1.2 m/s with steps every 0.58 s, exact heading, and an inner strategy delivering the truth plus noise of 1.5 m sigma once per second
- **WHEN** the fusion runs
- **THEN** the mean distance of the fused `point` to the truth is smaller than that of the inner raw points, and the maximum step-to-step displacement of the fused point is below 2.0 m per second

### Requirement: Outputs are honest about uncertainty
`estimate(at:)` SHALL return `point` (the walkable projection of `p`), `rawPoint` (the state before the last projection, or nil), `spreadMeters = sqrt(v)`, `confidence = clamp(1 - spreadMeters / confidenceSpreadMeters, 0, 1)` with `confidenceSpreadMeters` = 6, `beaconsUsed` of the inner estimate, `wasHeld` (inner held or outlier held), strategy `pdrFusion`, `aisleID` nil and `aisleProbability` nil. When `v` exceeds `maxVariance` (default 36), the strategy SHALL return `point` nil, `rawPoint` nil and `confidence` 0 until a measurement is accepted again. Without any inner solution the position SHALL be carried by steps but SHALL NOT be reported as more certain than the variance allows.

#### Scenario: Confidence from the spread
- **GIVEN** `v` = 2.25
- **WHEN** `estimate(at:)` is called
- **THEN** `spreadMeters` is 1.5 and `confidence` is 0.75

#### Scenario: Dead reckoning has a limit
- **GIVEN** a state and an inner strategy without solution for 120 s while the shopper walks (steps every 0.58 s) and no valid heading exists
- **WHEN** the variance passes 36
- **THEN** `point` is nil and `confidence` is 0, and the first accepted measurement afterwards restores a point with `v` = `r`

### Requirement: Fallback when sensors are missing
When the strategy has never received a step observation, it SHALL behave as a smoother of the inner estimate (variance growth by the fallback speed, so that the Kalman gain stays high) and its output SHALL stay within 1.0 m of the inner `point` when the inner strategy returns a constant point. When steps arrive and the heading is not valid, the point SHALL NOT move by steps and the variance SHALL grow as specified.

#### Scenario: No pedometer
- **GIVEN** an inner strategy returning the constant point (6.5, 2.5) with confidence 0.8, no step or heading observation, 30 ticks of 0.35 s
- **WHEN** the fusion runs
- **THEN** every fused `point` is within 1.0 m of the walkable projection of (6.5, 2.5)

### Requirement: Determinism
For a given recording, layout, configuration and inner strategy, `PDRFusionStrategy` SHALL produce byte-identical `PositionEstimate` sequences in repeated runs on one platform. It SHALL use no random numbers, no wall clock and no unordered iteration that affects results. Tie-breaks SHALL be as stated in the graph advance requirement.

#### Scenario: Two runs are equal
- **GIVEN** a synthetic recording with beacon, step and heading lines
- **WHEN** the replay runs twice with `pdrFusion`
- **THEN** both tick sequences are equal field by field

### Requirement: Evidence rules for acceptance
Any statement about the quality of `pdrFusion` SHALL carry the origin of its data (`simulated`, `external` or `measured`). The strategy SHALL NOT become the default and SHALL NOT be used by navigation decisions (off-route, instructions) until a benchmark report on real Swift code and real recordings with step and heading lines shows, relative to `trilateration` on the same inputs, a lower standing jitter and no higher wrong-aisle rate, jump rate or failure rate; the team confirms the rule before use. Results from simulated motion streams SHALL be labelled `simulated` and SHALL NOT be called accuracy.

#### Scenario: Simulated report is labelled
- **GIVEN** a benchmark report produced with EP-27 streams
- **WHEN** the report is written
- **THEN** every table carries the label `simulated` and no sentence calls the numbers measured accuracy
