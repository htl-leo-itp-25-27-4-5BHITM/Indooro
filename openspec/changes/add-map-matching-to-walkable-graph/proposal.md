## Why

The position the app shows and routes from is `PositioningTick.projectedPoint`. Today it is produced by `WalkableProjector` (`swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/WalkableProjector.swift`), which calls `IndoorGraph.nearestProjection` and is deliberately history-free (requirement "Projected position is history-free and unbiased" of `stabilize-ios-navigation-pipeline`). Consequences, verified in the code and the existing test `Tests/IndooroNavigationTests/WalkableProjectorTests.swift`:

- A smoothed estimate that lies inside a shelf block is moved to the nearest walkable point. In the demo layout the shelf "Käse & Wurst" (`x 29..38, y 56..59`, 3 m deep, aisle cells at `y = 55.5` above and `y = 59.5` below) has its midline at `y = 57.5`. An estimate that wobbles around that midline is projected alternately into the aisle above and below, so the shown position jumps across the shelf although a customer needs a long walk around the block to get there (the graph has no diagonal edges and no edge through a blocked cell, `IndoorGraphBuilder.fromLayout`).
- The EMA and the jump gate in `PoseFusionService` limit how fast the estimate moves in Euclidean distance, not along walkable paths. A step of 2 m through a shelf is "plausible" for the gate.
- `ReplayMetrics.projectedJumps` counts steps larger than the gate (`maxPlausibleSpeed * dt + jumpMargin`) but no metric counts a step that passes through a blocked cell. The behaviour "no jumps through shelves" is therefore neither guaranteed nor measured.
- AD-2 and AD-3 (`docs/engineering/ARCHITECTURE-DECISIONS.md`) say a confident wrong dot is the worst failure and the map must be used in estimation. `add-grid-bayes-position-estimator` (EP-06) does this inside one strategy. The default strategy `trilateration` and any later strategy that does not constrain itself (weighted centroid, particle filter, PDR fusion) have no map constraint except the memoryless nearest-point snap.

This change adds an optional, deterministic map-matching stage that replaces the memoryless snap with a snap that knows the previous matched position, the walking-speed limit along graph paths and a hysteresis between competing candidates. It is off by default so that all existing behaviour and golden traces stay identical (AD-2: candidate behind a flag, decided by benchmark and real recordings).

## What Changes

- New pure-Swift type `MapMatcher` with configuration `MapMatchingConfig` (field `mapMatching` of `StabilizedNavigationConfig`, `enabled` default `false`). Per tick it takes the smoothed estimate, the tick time and an optional spread radius and returns a point on the walkable graph (an `IndoorEdgeProjection`) plus a status (`free`, `held`, `relocated`).
- Algorithm (design D2 to D5): candidate edges around the estimate, graph distance from the previous matched location (bounded Dijkstra), reachability within `maxSpeed * dt + margin`, preference for reachable candidates, a switch margin (hysteresis) before a competing candidate may even start a relocation, relocation only after N consistent ticks, deterministic ties.
- `IndoorGraph` gets a small additive helper: `distances(fromNodeID:maxCost:)` (Dijkstra with a cost cut-off). No existing function changes.
- `PositioningPipeline` uses the matcher instead of `WalkableProjector` when `mapMatching.enabled`; `calibrate`, `clearSolverSeed` and layout rebuild reset it. `PositioningTick` gets an optional `mapMatch` status (nil when disabled). With the flag off the code path is the existing one.
- Replay: new metrics `projectedShelfCrossings` (steps of the projected position that pass through a blocked cell), `mapMatchHeldTicks`, `mapMatchRelocations`; config reaches the replay through the existing `config` parameter; the `indooro-replay` option `--map-matching on|off` is added if `add-positioning-strategy-interface` is merged.
- Tests: synthetic scenarios on the demo layout (shelf-midline wobble, aisle change around the shelf end, outlier burst, dropout and recovery, manual calibration, determinism), flag-off identity against the existing replay tests.
- Documentation of the parameters as provisional with a tuning rule, in `swift/indooro-EinkaeuferFinal/TESTING.md`.

## Capabilities

### New Capabilities

- `map-matching`: the optional stage, its algorithm and guarantees (on-graph, reachable, hysteresis, confirmed relocation, determinism, reset rules), its configuration and metrics.

### Modified Capabilities

- None. The requirement "Projected position is history-free and unbiased" is defined by the unarchived change `stabilize-ios-navigation-pipeline` and is not yet in `openspec/specs/`. It stays true while `mapMatching.enabled` is false (the default); the new capability states that explicitly. When that change is archived and this one is later made default, a follow-up change modifies the requirement.

## Impact

- Swift (`swift/indooro-EinkaeuferFinal/Packages/IndooroKit`): new `Sources/IndooroNavigation/MapMatcher.swift`; changed `Sources/IndooroNavigation/{IndoorGraph,PositioningPipeline,StabilizedNavigationConfig,NavigationReplay}.swift`; new tests `Tests/IndooroNavigationTests/{MapMatcherTests,MapMatcherScenarioTests,IndoorGraphBoundedDistanceTests}.swift`; docs `swift/indooro-EinkaeuferFinal/TESTING.md`. If `add-positioning-strategy-interface` is merged: `Sources/IndooroNavigation/TrilaterationStrategy.swift` (pass-through of the status) and the `indooro-replay` option. App wiring (`indooroApp/App/AppEnvironment.swift`, `indooroApp/Managers/BeaconManager.swift`) is tagged local.
- No backend, API, OpenAPI, layout JSON or migration change. The matcher reads only the existing `IndoorGraph`.
- Dependencies by id: `add-positioning-strategy-interface` (EP-05: the seam where the stage is selected and the replay CLI), `define-spatial-store-model` (EP-02: the graph semantics the matcher relies on, 4-neighbour cells, no edge through blocked cells). Soft: `fix-positioning-pipeline-defects` (EP-04: `PositionDisplay.unknown` resets the matcher; the projector is touched by its access-cell task), `add-grid-bayes-position-estimator` (EP-06: its output is already on walkable cells, matching is not applied to it, see design D7), `use-aisle-confidence-in-navigation` (EP-07: consumes the matched point as `projected`, adds no dependency). `port-navigation-core-to-linux` (EP-01) is a transitive precondition through EP-05; `Package.swift` already builds the core on Linux.
- Boundary to EP-07: this change does geometry only (position on the graph with continuity). It has no aisle ids, no posterior, no route knowledge, no UI and no off-route rule. EP-07 decides what navigation does with confidence and aisle evidence. Boundary to EP-06: the grid Bayes filter constrains its own state; this change neither modifies it nor runs on top of it. Boundary to EP-04: the estimator, the solver and the hold and age-out rules are not changed here.
- Shared files that can conflict: `PositioningPipeline.swift` (EP-04, EP-05, EP-07, EP-34: both EP-34 and this change add fields to `PositioningTick`, additive, merge order free), `StabilizedNavigationConfig.swift` (EP-04, EP-06, EP-07), `NavigationReplay.swift` (EP-03, EP-04, EP-05, EP-07), `IndoorGraph.swift` (EP-01, EP-02, EP-04). Lane `swift`: one writing session at a time.
- Cloud class 2: the stage, the tests and the replay metrics run on Linux; the Xcode build of the app target, the app flag and the walk with a real iPhone are local (tagged in `tasks.md`).
- Not in this change: switching the flag on by default, any change of estimator, solver, EMA or jump gate, a path-following glide after relocation, aisle labels and aisle hysteresis (EP-07), matching for `gridBayes`, 0.5 m cells, multi-floor graphs, AR, any accuracy claim. Every number in the change is provisional and unmeasured; synthetic results are labelled `simulated`.
