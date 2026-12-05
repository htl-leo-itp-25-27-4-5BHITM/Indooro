## Why

Every position the app shows carries one scalar, `confidence`, and nothing that says why. `PositioningPipeline.solve` mixes beacon count, geometry, measurement quality and solver residual into one number (`0.45 * baseConfidence + 0.55 * solved.confidence`, `Packages/IndooroKit/Sources/IndooroNavigation/PositioningPipeline.swift`), and `BeaconPositionSolver` computes `residualMeters`, `geometryScore` and `usedBeaconCount` in `BeaconPositionEstimate` but throws all of them away at the module boundary (the type is internal, `PositioningTick` has only `timestamp`, `solvedPoint`, `confidence`, `wasHeld`, `projectedPoint`). Consequences, verified in the code and the audit (`docs/engineering/audit/01-ios-positioning.md`):

- Nobody reading a replay, a field recording or the app can tell "three stale beacons" from "five fresh beacons with a large residual"; both show a confidence around 0.5. `ReplayTick` has only `confidence` and `beaconsUsed` (`NavigationReplay.swift`).
- The age of the measurements behind a position is invisible. `BeaconAnchorMeasurement.ageSeconds` exists inside the pipeline, but the position of a tick built from 1.9 s old measurements looks identical to one from 0.1 s old ones.
- The strategy seam of EP-05 (`add-positioning-strategy-interface`) defines `PositionEstimate` with `confidence`, `spreadMeters`, `beaconsUsed` and `wasHeld`, but no strategy-neutral, explainable quality. EP-07 (`use-aisle-confidence-in-navigation`) needs a quality input and plans its own state machine, but explicitly does not define the descriptive components.
- Field testing (`establish-pilot-field-measurement`) and the Positioning Lab need a readable per-tick quality column to find out when the position is trustworthy; today only the app's DEBUG diagnosis lists raw beacon values.

This change adds a small, pure, memoryless value `EstimateQuality` (score 0 to 1, a grade, and the components that explain it) to every estimate. It does not change any position, confidence, route or threshold of existing behaviour.

## What Changes

- New value types in `IndooroNavigation`: `EstimateQuality` (`score`, `grade`, `components`), `EstimateQualityComponents` (`beaconCount`, `residualMeters?`, `spreadMeters?`, `meanMeasurementAgeSeconds?`, `wasHeld`), `EstimateQualityGrade` (`none`, `poor`, `fair`, `good`) with German labels, and `EstimateQualityConfig` (named provisional constants).
- New pure function `EstimateQualityModel.evaluate(_:config:)`: no state, no clock, no I/O; the same inputs always give the same output.
- `PositioningTick` gets three additive fields filled by `PositioningPipeline`: `beaconCount`, `solverResidualMeters` (nil without solution), `meanMeasurementAgeSeconds` (nil without measurements). Existing fields and their values do not change.
- `PositionEstimate` (EP-05) gets one additive field `quality: EstimateQuality`. `TrilaterationStrategy` computes it from the tick; any other strategy computes it with the same model from what it has (beacon count, age, spread). No strategy fills fields it does not have.
- `ReplayTick` gets `quality`. The CSV columns of `NavigationReplay.csv`, `ReplayMetrics` and the golden traces of EP-05 stay unchanged.
- App (tagged local): the DEBUG-only "Diagnose" section of `SettingsSheet.swift` shows the live grade, score and components in German. No change to the customer UI, the marker or routing.

## Capabilities

### New Capabilities

- `positioning-quality`: the quality value, its inputs, scoring rule, grades, determinism, additive carriage on tick, estimate and replay tick, no-behaviour-change guarantee, and the debug display.

### Modified Capabilities

- None. (`positioning-strategy`, which defines `PositionEstimate`, is added by EP-05 and is not yet in `openspec/specs/`; this change adds one field to it by its own new capability and states the boundary in `design.md`.)

## Impact

- Swift (`swift/indooro-EinkaeuferFinal`): new `Packages/IndooroKit/Sources/IndooroNavigation/EstimateQuality.swift`; changed `PositioningPipeline.swift` (three tick fields), the EP-05 files `PositionEstimating.swift` (field `quality`), `TrilaterationStrategy.swift`, and `NavigationReplay.swift` (`ReplayTick.quality`); `StabilizedNavigationConfig.swift` (new `quality` member, see design D6); tests `Packages/IndooroKit/Tests/IndooroNavigationTests/{EstimateQualityTests,PositioningTickQualityTests,QualityReplayTests}.swift`; app `indooroApp/Managers/BeaconManager.swift` (publish the latest quality, DEBUG-relevant only) and `indooroApp/Views/Main/SettingsSheet.swift` (DEBUG "Diagnose" section).
- No backend, API, OpenAPI, layout, recording-format or Flyway change. No new dependency.
- Depends on (by id): EP-05 `add-positioning-strategy-interface` (hard: `PositionEstimate`, `TrilaterationStrategy`). Soft: EP-04 `fix-positioning-pipeline-defects` (also adds a field to `PositioningTick`, `display`; independent, merge order free), EP-06 `add-grid-bayes-position-estimator` (gets quality for free through the neutral inputs), EP-07 `use-aisle-confidence-in-navigation` (consumer, see boundary).
- Boundary to EP-07: EP-07 owns the position-quality *state machine* (`unknown`/`degraded`/`tracking` with hysteresis and dwell time), the spread derived from the residual, the halo and every navigation rule. EP-34 owns only the descriptive, memoryless value and its components. EP-34 never fills `spreadMeters` for `trilateration` and never decides when navigation reacts. EP-07 may use `EstimateQuality.grade` or `score` as an input; it must not redefine the components. The file name `PositionQuality.swift` planned by EP-07 is not used here (this change uses `EstimateQuality.swift`) to avoid a clash.
- Boundary to the existing `confidence`: unchanged and still the only value navigation consumes (`PoseFusionService`, `NavigationSessionCore`). The quality does not feed back into any estimator.
- Shared files that can conflict: `PositioningPipeline.swift` (EP-04, EP-05 reads only), `NavigationReplay.swift` (EP-03, EP-04, EP-05, EP-07), `PositionEstimating.swift` and `TrilaterationStrategy.swift` (EP-05, EP-06, EP-07), `BeaconManager.swift` (EP-04, EP-05, EP-07), `StabilizedNavigationConfig.swift` (EP-04, EP-06, EP-07). Lane `swift`: one writing session at a time, after EP-05 is merged.
- Cloud class 2: model, pipeline fields, strategy and replay tests run on Linux; the `BeaconManager` publication and the `SettingsSheet` display need Xcode (tagged `(Lokal: macOS/Xcode)`). No device task is required; a walk with the display is an optional `(Gerät: iPhone + Beacons)` task.
- Out of scope: any change of positions, `confidence` or thresholds; a state machine or hysteresis (EP-07); customer-facing UI, halo or text (EP-07); filling `spreadMeters` or aisle values; adding quality to `indooro-position-comparison/2` JSON or the replay CSV (open question OQ-1, separate follow-up); the Lab reader (EP-11); calibrating the provisional weights against recordings (needs `measured` data, not claimed here).
