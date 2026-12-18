## Why

The app measures steps and compass heading but no estimator uses them to follow a walking shopper. `CoreMotionStepProvider` and `CoreLocationHeadingProvider` (`Packages/IndooroKit/Sources/IndooroPositioning/`) exist, `NavigationRecorder` records `step` and `heading` lines (`indooroApp/Utilities/NavigationRecorder.swift`), and the replay format has `StepRecord` and `HeadingRecord` (`NavigationReplay.swift`). The pipeline ignores them: `PositioningPipeline.recordStep` and `recordHeading` return at once unless the flag `MotionConfig.motionAided` is on (default off), and `BeaconManager` never calls them (only the recorder does). BLE-only estimates lag (Kalman and EMA, `docs/archive/NAVIGATION_REVIEW.md` C.3), jitter while the shopper stands, and jump when beacons drop out (audit `docs/engineering/audit/01-ios-positioning.md`, AD-2 defects "frozen marker under three beacons" and "delayed teleport on aisle change").

`improve-positioning-with-motion` (7/10, gated on five real recordings) addresses a part of this inside the trilateration pipeline: it damps the EMA when standing and shifts the estimate by steps before the jump gate. It does not fuse the two sources with an uncertainty model, cannot carry the position through a beacon outage, and cannot be compared with `trilateration` as a separate strategy in the benchmark (AD-2 amendment: candidates behind the strategy interface, decided by benchmark and real recordings). This change adds that candidate as a strategy `pdrFusion` that runs on top of any BLE strategy, moves along the walkable graph (no walking through shelves), reports an honest spread, and stays off by default.

## What Changes

- New strategy `pdrFusion` in `IndooroNavigation` (`PDRFusionStrategy`, pure Swift, Foundation and `simd` guard only) behind the `PositionEstimating` interface of `add-positioning-strategy-interface` (EP-05). It wraps an inner BLE strategy (default `trilateration`) and consumes `MotionObservation.steps` and `.heading`.
- Algorithm (capability `pdr-fusion-position-estimator`): state is a walkable point plus an isotropic variance; prediction advances the point along the walkable graph by `steps x step length` in the compass direction (pure function `GraphAdvance`, 4-neighbour `IndoorGraph`, heading tolerance, deterministic tie-break, stops at dead ends); variance growth for step length error, heading error, standing and missing sensors; correction with the inner BLE estimate as a measurement (Kalman gain, 3-sigma innovation gate, re-initialisation after three consistent outliers, at most one update per second); graceful fallback without step data (output follows the BLE estimate); no estimate once the variance exceeds a limit.
- Outputs for EP-07: `point`, `rawPoint`, `spreadMeters` (square root of the variance), `confidence` from the spread, `wasHeld`; no aisle values (EP-07 or EP-06 own aisle posterior).
- Motion input is never forwarded to the inner strategy, so `motionAided` of `improve-positioning-with-motion` stays untouched and off. The replay delivers `step` and `heading` lines to a strategy that consumes motion even when `motionAided` is off.
- Configuration `PDRFusionConfig` in `StabilizedNavigationConfig` (all values `provisional`, documented). Default strategy stays `trilateration` (AD-2, AD-3); `pdrFusion` is selectable in DEBUG and by `indooro-replay --strategy pdrFusion`.
- Tests on Linux with scripted inner estimates and synthetic step and heading streams generated in the test target; no dependency on EP-27 for the unit tests. A replay check with the EP-27 simulator streams and the benchmark comparison are tasks that start once EP-27 and EP-09 are merged.

## Capabilities

### New Capabilities

- `pdr-fusion-position-estimator`: strategy registration, input handling, state model, graph advance, variance model, BLE correction and gating, outputs, fallback, determinism, evidence rules for acceptance.

### Modified Capabilities

- None. The interface (`positioning-strategy`, EP-05) and the motion flag requirements (`mobile-positioning-navigation`, `improve-positioning-with-motion`) are not changed; this change only adds a registry entry, a config field and one replay condition that is stated in the new capability.

## Impact

- New files under `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/PDR/`: `PDRFusionStrategy.swift`, `PDRFusionConfig.swift`, `GraphAdvance.swift`. New tests under `Tests/IndooroNavigationTests/`: `GraphAdvanceTests.swift`, `PDRFusionFilterTests.swift`, `PDRFusionReplayTests.swift`, helper `PDRTestStreams.swift`.
- Touched shared files: `StabilizedNavigationConfig.swift` (one field `pdr`, shared with EP-04, EP-06, EP-07), the strategy registry from EP-05 (one case), `NavigationReplay.swift` (the timeline filter at the `step`/`heading` case, shared with EP-01, EP-03, EP-04, EP-05, EP-07), `swift/indooro-EinkaeuferFinal/TESTING.md` (strategy notes), `Positioning` docs only by reference.
- Dependencies by id: EP-05 `add-positioning-strategy-interface` (hard). Soft: EP-27 `add-motion-simulation-for-pdr` (simulated step and heading streams for the replay check), EP-09 (benchmark for the acceptance comparison), EP-06 (a `gridBayes` inner strategy; not required, the default inner is `trilateration`), EP-02 (walkable cells; not used, this change uses `IndoorGraph`).
- Boundary: `improve-positioning-with-motion` keeps the flag `motionAided` inside the trilateration pipeline; this change does not edit `PositioningPipeline.swift`, `PoseFusionService.swift`, `MotionTracker.swift` or the flag. It reuses `MotionTracker` (module-internal) for step counting, standing detection and compass conversion. EP-06 keeps its prediction hook for steps; this change does not use it. EP-07 (navigation use of spread and aisle), EP-32 (map matching with hysteresis) and EP-39 (reroute) are separate.
- Cloud class 2: all core code, tests and replay run on Linux after EP-01 and EP-05. Local: feeding live `MotionObservation` from the app (`BeaconManager`, `(Lokal: macOS/Xcode)`), the macOS suites; device: one recorded walk with steps and heading (`(Gerät: iPhone + Beacons)`); team: compass-to-map orientation and the acceptance rule (`(Mensch: Team)`).
- Not in the change: switching the default strategy, aisle posterior, map matching with hysteresis, step length learning, gyroscope or accelerometer processing (CoreMotion already delivers steps), floor changes, UI, Android, a new dependency, any measured accuracy claim.
