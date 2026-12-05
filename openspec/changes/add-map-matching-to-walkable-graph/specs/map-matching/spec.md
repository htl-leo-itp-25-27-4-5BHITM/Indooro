## ADDED Requirements

### Requirement: Map matching is an optional stage and off by default
The iOS navigation core SHALL provide a map-matching stage that can replace the memoryless projection of the smoothed position estimate onto the walkable graph. It SHALL be controlled by `StabilizedNavigationConfig.mapMatching.enabled`, whose default SHALL be `false`. With the flag off, `PositioningPipeline` SHALL use `WalkableProjector` exactly as before, `PositioningTick.mapMatch` SHALL be nil, and the replay of every existing recording SHALL give the same ticks and the same `ReplayMetrics` as without this change. The stage SHALL be implemented in the module `IndooroNavigation` with Foundation only (`simd` only under `#if canImport(simd)`).

#### Scenario: Default configuration
- **GIVEN** a freshly constructed `StabilizedNavigationConfig`
- **WHEN** `mapMatching.enabled` is read
- **THEN** it is `false`

#### Scenario: Flag off keeps the replay unchanged
- **GIVEN** a recording and its layout from `NavigationFixtures` and the default configuration
- **WHEN** `NavigationReplay.run` runs before and after this change
- **THEN** every tick (`solved`, `projected`, `confidence`, `beaconsUsed`, `routeRebuild`, `stopChange`) and `ReplayMetrics` are equal, and every `PositioningTick.mapMatch` is nil

#### Scenario: Flag on uses the matcher
- **GIVEN** `mapMatching.enabled` is `true`
- **WHEN** the pipeline produces a tick with a solution
- **THEN** `projectedPoint` is the matcher's output and `mapMatch` is not nil

### Requirement: The matched position lies on the walkable graph
Every position returned by the matcher SHALL be a point on the polyline of an edge of the `IndoorGraph` it was built for, together with that edge's id and the along-edge distance. A non-finite estimate SHALL yield no position and SHALL leave the matcher state unchanged. A graph without nodes SHALL yield no position.

#### Scenario: Estimate inside a shelf
- **GIVEN** the demo layout and an estimate at `(33.5, 57.5)` inside the shelf `x 29..38, y 56..59`, no previous location
- **WHEN** the matcher projects it
- **THEN** the result lies on an edge of the graph and its `y` is `55.5` or `59.5`

#### Scenario: Non-finite estimate
- **GIVEN** a matcher with a previous location
- **WHEN** it is called with `x = NaN`
- **THEN** it returns nil and the next call behaves as if the NaN call had not happened

### Requirement: Moves are limited to what can be walked along the graph
For every call after the first, the matcher SHALL compute the allowance `A = maxSpeedMetersPerSecond * dt + transitionMarginMeters`, where `dt` is the time since the last accepted location (not reduced while the matcher holds, never negative). A candidate position SHALL be reachable if its graph distance from the previous location, measured along edges (including the offsets within the start and end edges), is at most `A`. When the nearest point on the graph to the estimate is reachable, the matcher SHALL return it. Otherwise it SHALL NOT return an unreachable point unless a relocation is confirmed (see below). Because graph edges never cross blocked cells, a step that is not a relocation SHALL NOT pass through a blocked cell.

#### Scenario: Wobble on a shelf midline
- **GIVEN** the demo layout, the previous matched location on the aisle row `y = 55.5` above the shelf `x 29..38, y 56..59`, and estimates alternating between `(33.5, 57.4)` and `(33.5, 57.6)` every 0.35 s
- **WHEN** the matcher runs for 20 ticks
- **THEN** every matched point stays on the row `y = 55.5`, no status is `relocated`, and the memoryless `WalkableProjector` on the same estimates changes between the two aisle rows at least once

#### Scenario: Walking around the end of the shelf
- **GIVEN** a synthetic walk at 1.2 m/s along `y = 59.5` from `x = 33.5` west to `x = 28.5`, up the free column `x = 28.5` to `y = 55.5` and east along `y = 55.5` to `x = 33.5`, estimates equal to the truth
- **WHEN** the matcher runs over the walk
- **THEN** every matched point is within 0.5 m of the truth, no status is `relocated` or `held`, and `projectedShelfCrossings` is 0

#### Scenario: Ordinary walking equals the memoryless projection
- **GIVEN** estimates on an open aisle moving 0.4 m per tick along the aisle with 0.3 m lateral noise
- **WHEN** the matcher and `WalkableProjector` process the same estimates
- **THEN** the matched points are equal to the projected points (distance below 1e-4 m) and all statuses are `free`

### Requirement: A clearly better unreachable candidate is needed before the matcher reacts
When the nearest point is not reachable, the matcher SHALL compare it with the best reachable candidate within the radius `max(candidateRadiusMeters, spread)`. With `sigma = max(observationSigmaMeters, spread or 0)`, it SHALL stay with the best reachable candidate (status `free`, no vote) as long as `(dReachable^2 - dNearest^2) / sigma^2 <= switchMargin`. If no reachable candidate exists the advantage SHALL count as infinite. Ties between candidates at equal distance (difference at most 1e-5 m) SHALL go to the smaller edge id, independent of dictionary order.

#### Scenario: Equal distance to two aisles
- **GIVEN** a previous location in the upper aisle and an estimate exactly on the shelf midline
- **WHEN** the matcher runs with the default configuration
- **THEN** it returns a point in the upper aisle with status `free` and records no vote

#### Scenario: Spread widens the tolerance
- **GIVEN** an estimate whose advantage for the unreachable aisle is 3.0 with `sigma = 1.5 m` and `switchMargin = 2.0`
- **WHEN** the same call is made with `spread = 2.5 m` (so `sigma = 2.5 m`, advantage 1.08)
- **THEN** the matcher stays with the reachable candidate and records no vote

### Requirement: Relocation needs consecutive confirmation and is flagged
When the nearest point is not reachable and its advantage exceeds `switchMargin` (or no reachable candidate exists), the matcher SHALL count a vote for it. Votes SHALL accumulate only while the nearest points of successive calls stay within `relocateClusterRadiusMeters` of the first vote's point; any call that is decided without a vote, or a vote outside the cluster radius, SHALL restart the count. After `relocateConfirmations` votes the matcher SHALL return the nearest point with status `relocated` and clear the votes. Before that it SHALL return the best reachable candidate (status `free`) or, if none exists, the previous location unchanged (status `held`) without updating the time of the last accepted location.

#### Scenario: Confirmed move to the other aisle
- **GIVEN** a previous location in the upper aisle and a steady estimate at `(33.5, 58.8)` for 3 consecutive ticks (default `relocateConfirmations` 3)
- **WHEN** the matcher runs
- **THEN** ticks 1 and 2 return a point in the upper aisle with status `free`, tick 3 returns a point on the row `y = 59.5` with status `relocated`

#### Scenario: Single outlier does not relocate
- **GIVEN** a previous location in the upper aisle, one estimate at `(33.5, 58.8)` and the next estimates back at `(33.5, 55.9)`
- **WHEN** the matcher runs
- **THEN** no status is `relocated` and the matched points stay in the upper aisle

#### Scenario: No reachable candidate holds the position
- **GIVEN** a previous location and an estimate more than the candidate radius away from every reachable edge but near an unreachable one
- **WHEN** the matcher runs for the first of the confirming ticks
- **THEN** it returns the previous location with status `held` and the next call's allowance includes the elapsed time since the last accepted location

### Requirement: The matcher state is reset by position resets
`PositioningPipeline.calibrate(to:at:)` SHALL set the matcher location to the effective calibrated point and clear votes. `PositioningPipeline.clearSolverSeed()` SHALL clear the matcher location and votes. A new pipeline (layout rebuild) SHALL start with an empty matcher. The first call after an empty state SHALL return the nearest point on the graph with status `free`. When the position display becomes `unknown` through `fix-positioning-pipeline-defects`, the pipeline SHALL clear the matcher as well.

#### Scenario: Manual calibration
- **GIVEN** the matcher has a location in the upper aisle
- **WHEN** the pipeline is calibrated to a point in the lower aisle and the next estimate is near that point
- **THEN** the next matched point is near the calibrated point with status `free` and no relocation counted

#### Scenario: Empty state
- **GIVEN** a matcher after `reset(to: nil)`
- **WHEN** it is called with an estimate
- **THEN** it returns the same projection as `graph.nearestProjection` for that estimate

### Requirement: The matcher is deterministic and bounded
For the same graph, configuration, estimates, times and spreads the matcher SHALL return the same outputs, independent of dictionary order, wall clock and platform within the float tolerance of the repository. It SHALL NOT use randomness. Its graph search SHALL be cut off at the allowance `A` so that the cost of a call does not grow with the size of the graph beyond the scan that `IndoorGraph.candidateEdges` already performs. `IndoorGraph.distances(from:maxCost:)` SHALL never return a node whose cost exceeds `maxCost` and SHALL leave the existing `distances(fromNodeID:)` unchanged.

#### Scenario: Two runs are identical
- **GIVEN** a seeded synthetic walk with noise and outliers on the demo layout
- **WHEN** the matcher processes it twice in separate instances
- **THEN** all outputs and statuses are equal

#### Scenario: Cut-off distance
- **GIVEN** a straight corridor graph of 10 nodes at 1 m spacing and source node 0 with initial cost 0.3
- **WHEN** `distances(from:maxCost: 3.0)` is called
- **THEN** the result contains nodes 0 to 2 with costs 0.3, 1.3, 2.3 and no other node

### Requirement: Replay reports shelf crossings and matcher statuses
`ReplayMetrics` SHALL provide `projectedShelfCrossings`, the number of steps between consecutive projected positions (not across a `calibrate` event) whose straight segment, sampled every 0.25 m including both ends, contains a point in a grid cell without a graph node; `mapMatchHeldTicks`, the number of ticks with status `held`; and `mapMatchRelocations`, the number of ticks with status `relocated`. The last two SHALL be 0 when the stage is disabled. The three fields SHALL NOT take part in `ReplayMetrics` equality. When `add-positioning-strategy-interface` is merged, `indooro-replay` SHALL accept `--map-matching on|off` (default off) and print the three values in its text summary for the `trilateration` strategy.

#### Scenario: Metric counts a shelf crossing
- **GIVEN** projected positions `(33.5, 55.5)` then `(33.5, 59.5)` with the demo layout
- **WHEN** the metric is evaluated for this step
- **THEN** `projectedShelfCrossings` is 1

#### Scenario: Wobble scenario with the stage off and on
- **GIVEN** a seeded synthetic walk along `y = 55.5` with an estimate bias that moves the smoothed estimate onto the shelf midline for 10 s
- **WHEN** the replay runs with the flag off and then on
- **THEN** with the flag off `projectedShelfCrossings` is at least 1, with the flag on it is 0 and `mapMatchRelocations` is 0

### Requirement: Parameters are named, provisional and documented
The matcher parameters SHALL be named fields of `MapMatchingConfig` with a `// provisional` marker, SHALL NOT be hard-coded inside the algorithm, and SHALL be documented in `swift/indooro-EinkaeuferFinal/TESTING.md` together with the tuning rule: values change only with replay results on named recordings, each labelled by origin (`measured`, `external`, `simulated`). No document of this change SHALL state that the stage improves accuracy; results from synthetic walks SHALL be labelled `simulated`.

#### Scenario: No literal tuning values in the algorithm
- **GIVEN** the source file `MapMatcher.swift`
- **WHEN** it is searched for the default numbers of `MapMatchingConfig`
- **THEN** they appear only in the declaration of the configuration
