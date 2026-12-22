# iOS positioning, navigation and routing — agent guide

Verified against commit 57ba5533 (2026-12-12). If code moved, fix this page in the same PR.

## 1 What it is
- The beacon-based indoor positioning, graph, A* routing, tour planning and replay code of the iOS app. Core lives in the SwiftPM package `swift/indooro-EinkaeuferFinal/Packages/IndooroKit` (module sources in its `Sources` directory, one folder per module); glue lives in the app target `swift/indooro-EinkaeuferFinal/indooroApp`.
- **No real-world accuracy evidence exists.** The repo holds no real beacon recording. Every metric, golden trace and benchmark number is simulated or from an external dataset; they prove determinism and internal consistency, not accuracy in a store. The spec target "about 1 m" is unmeasured. Hardware constants (path loss n=2.8, txPower -72) are unvalidated defaults, and many constants are marked provisional-comment.
- Positioning is OFF at app start (`BeaconManager.trackingMode = .debugNoBeacons`, "Ohne Ortung"); the user must pick "Mit Ortung" in `SettingsSheet`. Release builds run only the `trilateration` strategy.
- NOT here: app UI (see `docs/agents/ios-app.md`), lab simulators `tools/sim-lab`, `tools/beacon-lab`.

## 2 Layout
| Path | Role | Tested where |
|---|---|---|
| `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation` | pipeline, store, solver, pose fusion, strategies, graph, A*, session core, tour planner, guidance model, replay parser | `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Tests/IndooroNavigationTests` (portable) |
| `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/GridBayes` | `gridBayes` strategy | `GridBayes*Tests` |
| `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/StoreEntry` | `StoreEntryTracker` (NOT WIRED) | `StoreEntryTrackerTests` |
| `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroPositioning` | Apple-only: CoreLocation radio, `BeaconCatalog`, shadow `PositioningEngine`, duplicate `StoreDetectionService`, `LayoutRepository` | `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Tests/IndooroPositioningTests` |
| `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroReplay`, `IndooroReplayCLI`, `IndooroDeviceOffsetsCLI` | headless replay, comparison metrics, CLI `indooro-replay`, `indooro-device-offsets` | `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Tests/IndooroReplayTests` |
| `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigationTestKit`, `IndooroPropertyKit` | synthetic walks/layouts, property runner (test only) | used by all |
| `swift/indooro-EinkaeuferFinal/indooroApp/Managers/BeaconManager.swift` | ranging, store detection, heading, calibration, position; calls the strategy (floor plan comes from `StoreContext`) | NO unit tests (only `BeaconManagerAdapterParityTests` covers the call sequence) |
| `swift/indooro-EinkaeuferFinal/indooroApp/Utilities/NavigationSession.swift` | app wrapper around `NavigationSessionCore`; publishes route state | `ArrivalSuggestionSessionTests` (app) |
| `swift/indooro-EinkaeuferFinal/indooroApp/Utilities/NavigationRecorder.swift` | DEBUG recorder | none |
| `swift/indooro-EinkaeuferFinal/NavigationFixtures` | golden (12 traces), synthetic, device-offsets, `BASELINE.md` | `GoldenTraceTests` |
| `spatial/vectors`, `spatial/reference`, `spatial/DIVERGENCES.md` | shared spatial conformance vectors and Python reference | `Spatial*VectorTests` |
| `recording/schema`, `recording/conformance` | recording format 3 schema and conformance | `RecordingConformanceTests`, `recording/conformance/run_conformance.py` |

Two packages: `swift/indooro-EinkaeuferFinal/Package.swift` (name `IndooroNavigationCore`, root) compiles six app utility files plus `IndooroPilotSupport` for `swift test` on app helpers. `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Package.swift` is the real core. `BeaconManager` and `NavigationSession` are in no SwiftPM target; only the Xcode project builds them.

Linux-portable set (`coreOnly`: Linux, or `INDOORO_CORE_ONLY=1`): `IndooroModels`, `IndooroNavigation`, `IndooroNavigationTestKit`, `IndooroPropertyKit`, `IndooroTestSupport`, `IndooroReplay`, both CLIs, `IndooroUpsell`, `IndooroOfflinePackage`, `IndooroUITestReadiness`. Apple-only: `IndooroNetworking`, `IndooroPersistence`, `IndooroPositioning`, `IndooroPositioningTestSupport`. Guard: `.github/workflows/swift-linux.yaml` (image `swift:6.2-noble`, fails if fewer than 200 tests ran, replay smoke run twice with byte diff). Rules for portable code: `swift/indooro-EinkaeuferFinal/TESTING.md` section "Linux (portable core)" (no unconditional `CoreGraphics`, `os`, `CryptoKit`, `Combine`, `SwiftUI`).

## 3 Entry points and data flow
Symbols per step (Release default, `trilateration`):

| Step | Symbol |
|---|---|
| 1 Signal in | `BeaconManager` `locationManager(_:didRange…)` -> `handleRangedIBeacons` -> `matchBeacon` (`BeaconCatalog.match`); BLE advert path `centralManager(_:didDiscover…)` -> `recordBeaconSample` |
| 2 Hand to strategy | `positioningStrategy.observe(BeaconObservation)` (`PositionEstimating`, `BeaconObservation.swift`) |
| 3 Measurement store | `BeaconMeasurementStore.recordRanging` (clamp 0.35-11 m, `TimeConstantFilter` in dB; Kalman only if `filterKind == .kalman`); RSSI: last 12 samples -> `PositioningPipeline.processRSSIWindow` -> `recordRSSI` |
| 4 Tick (0.35 s, after 1.2 s warm-up, only `trackingMode == .beacon`) | `BeaconManager.processBufferAndCalculate` -> `positioningStrategy.estimate(at:)` -> `TrilaterationStrategy.estimate` -> `PositioningPipeline.tick` |
| 5 Solve | `expireStaleMeasurements` (>= 2.0 s) -> `solveTick` -> `BeaconPositionSolver.solve` (>= 3 beacons, weighted Gauss-Newton, centroid fallback); confidence mix of tracking and solver |
| 6 Position | `PoseFusionService.update` (jump gate, EMA) -> `WalkableProjector.project` (`IndoorGraph.nearestProjection`) -> `PositionDisplay` live / lastKnown (hold 6 s) / unknown -> `PositionEstimate` |
| 7 Publish | `BeaconManager.publish` -> `position` (`ShopperPosition` with source and trust), `navigationSamples` (Combine) |
| 8 Session | `NavigationSession` subscribes in its `init` -> `NavigationSessionCore.applyPosition` |
| 9 Graph | `StoreContext` builds the `LayoutGraphSnapshot` (once per layout revision) -> `BeaconManager.use(_:)` -> `updatePositioningStrategy` |
| 10 Route | `IndoorGraph.shortestRoute` (A*, state = node + direction, turn penalty, total-order tie-break); origin fallback entrance / last stop; tour order `TourPlanner` (nearest neighbour + 2-opt), stops `ShoppingStopResolver` |
| 11 Off-route | `NavigationSessionCore.evaluateOffRoute` (below) |
| 12 Guidance | model exists (`GuidanceInstructions`, `GuidanceText`, `GuidanceAnnouncementScheduler`, `GuidanceBannerState`) but the app has no consumer: NOT WIRED |
| 13 UI | `NavigationSession` `@Published` (`navigationRoute`, `remainingRoute`, `routeProgress`, `isLowConfidence`, `statusMessage`) -> `StoreMapPage`, `MapView` |

Where `BeaconManager` glue starts: everything in steps 1, 2, 4 (timer), 7, 9 is app target, untested except the parity test. Steps 3, 5, 6, 8, 10, 11 are in `IndooroNavigation` and tested.

Store detection (separate path, all inside `BeaconManager`): `refreshStoreDetectionBeaconsIfNeeded` -> `handleDetectedStoreBeacon` -> `useDetectedStore`. The lookup goes through `APIStoreDetectionBackend` with the injected API client; the store itself is loaded by `StoreContext`. In pilot it only sets `suggestedStore`.

Side branches, OFF by default: aisle confidence (`AppEnvironment.isAisleConfidenceEnabled`, DEBUG UserDefaults only, `NavigationQualityConfig.aislePosteriorEnabled = false`); shadow engine (`AppEnvironment.isShadowPositioningEnabled`, `IndooroShadowPositioning` plist = false, DEBUG env `INDOORO_SHADOW_POSITIONING=1`) -> `ShadowPositioning.swift` -> `PositioningEngine` -> `SnapshotTickAdapter` into `NavigationSession`. The engine calls the same `PositioningPipeline.tick`.

## 4 Feature map
| Feature | Status | Key files and symbols | Spec | Tests |
|---|---|---|---|---|
| iBeacon ranging + identity match | UNVERIFIED (device) | `BeaconManager`, `BeaconCatalog.swift` | `mobile-positioning-navigation` | `BeaconIdentityMatchingTests` |
| RSSI window, path loss, ranging clamp | WORKS (synthetic) | `PositioningPipeline`, `BeaconMeasurementStore` | same | `RSSIWindowFilterTests`, `ReferenceRSSITests`, `BeaconMeasurementStoreTests` |
| Stale expiry (2.0 s) | WORKS | `expireStaleMeasurements` | same | `PositionAgeOutTests` |
| Outlier rejection (18 % rule) | PLANNED | none | `add-positioning-outlier-and-stale-beacon-handling` | none |
| Solver, pose fusion, projection | WORKS (synthetic) | `BeaconPositionSolver`, `PoseFusionService`, `WalkableProjector` | same | `TrilaterationStrategyTests`, `PoseEstimatorTests`, `GoldenTraceTests` |
| Strategy interface, registry | WORKS | `PositionEstimating.swift`, `PositioningStrategyRegistry.swift` | `positioning-strategy` | `PositionEstimatingTests`, `BeaconManagerAdapterParityTests` |
| `gridBayes` | UNVERIFIED, DEBUG only | the `GridBayes` directory | `positioning-strategy` | `GridBayes*Tests` |
| Aisle posterior, quality, halo | PARTIAL, DEBUG toggle, no view | `PositionQuality.swift`, `AisleTracker.swift` | none (change only) | `NavigationQualityTests`, `AisleTrackerTests` |
| PDR / motion-aided | PARTIAL (flag off; app never feeds steps) | `MotionTracker.swift`, `MotionConfig.motionAided` | none | `MotionAidedTests`, golden `walk-motion-aided` |
| Particle filter, fingerprint, map matching, PDR strategy | PLANNED | no code | `add-particle-filter-position-estimator`, `add-fingerprint-radio-map-estimator`, `add-map-matching-to-walkable-graph`, `add-pdr-fusion-strategy` | none |
| Device RSSI offsets | NOT WIRED (replay/CLI) | `DeviceRSSIOffsets.swift`, `DeviceCalibratedStrategy.swift` | none | `DeviceRSSIOffset*Tests` |
| Graph from layout | WORKS | `IndoorGraph.swift`, `LayoutGraphSnapshot.swift`, `AccessCells.swift` | `spatial-store-model` | `GraphTotalityTests`, `ElementGeometryTests`, `RotatedShelfTests`, `Spatial*VectorTests` |
| A* routing | WORKS | `IndoorGraph.shortestRoute` | `mobile-positioning-navigation` | `RoutingTests`, `GraphRoutingPropertyTests`, `RouteEndpointDeterminismTests` |
| Tour planning | WORKS | `TourPlanner`, `ShoppingStopResolver` | same | `TourPlannerTests`, `TourOrderPropertyTests`, vectors `spatial/vectors/route-order.json` |
| Off-route reroute | PARTIAL | `evaluateOffRoute` | same (spec stale) | `NavigationSessionTests`, `RouteAisleEvidenceTests`, golden `off-route-reroute`; spec requirement "Off-route rerouting is rate-limited" in `mobile-positioning-navigation` (name historical: no rate limit exists) |
| Guidance model | NOT WIRED | `Guidance*.swift` | none | `Guidance*Tests` |
| Store entry tracker | NOT WIRED | `StoreEntryTracker` | none | `StoreEntryTrackerTests` |
| Recording writer / readers | PARTIAL (writer /2, readers /2 and /3) | `NavigationRecorder`, `NavigationReplay.swift` | `recording-format` | `RecordingMetadataTests`, `RecordingProvenanceTests`, `RecordingConformanceTests` |
| Replay + CLI | WORKS (synthetic) | the `IndooroReplay` module, `IndooroReplayCLI` | `positioning-strategy` | `StrategyRunTests`, `ReplayCLIExitCodeTests` |
| Linux portability | WORKS (CI) | `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Package.swift` | `swift-navigation-core-portability` | `swift-linux.yaml` |

## 5 How to …
**Change a pipeline constant safely**
1. Constants are in `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/StabilizedNavigationConfig.swift` (`BeaconPositioningConfig`, `PoseFusionConfig`, `MotionConfig`, route/confidence configs; most marked provisional-comment). Key values now: update 0.35 s, warm-up 1.2 s, stale 2.0 s, path loss 2.8, hold 6.0 s, off-route 4.0 m / 2.5 s, low-confidence 0.35 / recover 0.55. The spec lists different (old) numbers; the code wins.
2. Run `swift test --filter IndooroNavigationTests` in the IndooroKit package directory. Expect to move: `GoldenTraceTests` (golden files), `ReplayQualityMetricsTests`, `NavigationSessionTests`, `BeaconManagerAdapterParityTests` only if the legacy copy in the test also needs the constant.
3. Goldens: `UPDATE_GOLDEN=1 swift test --filter GoldenTraceTests` rewrites `swift/indooro-EinkaeuferFinal/NavigationFixtures/golden`. Re-record only with a written change note in `swift/indooro-EinkaeuferFinal/TESTING.md` ("Golden traces"); a diff after a refactor means behaviour changed. Files were recorded on Linux; expect macOS tolerance classes.
4. Run the benchmark gate (below) if estimators changed; update `tools/sim-lab/benchmark/baseline.json` only with the documented procedure in `tools/sim-lab/docs/BENCHMARK.md`.
5. The number stays provisional until real recordings exist; do not claim accuracy.

**Add a positioning strategy**
1. Class implementing `PositionEstimating` in `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation` (see `TrilaterationStrategy.swift`, `WeightedCentroidStrategy.swift`).
2. Add `PositioningStrategyID` constant (`PositionEstimating.swift`) and an entry in `registerProduction()` in `PositioningStrategyRegistry.swift`. `appSelectable: true` makes it reachable from the app; `false` keeps it replay/benchmark only.
3. Selection in app: `PositioningStrategyID.resolveForApp` via `AppEnvironment.positioningStrategyID`: DEBUG settings picker (`SettingsSheet`, key `IndooroPositioningStrategyOverride`), DEBUG env `INDOORO_POSITIONING_STRATEGY`, Info.plist key `IndooroPositioningStrategy` (absent). Release ignores env and override, so `trilateration` is the only Release strategy. To ship another one you must set the plist key (human decision).
4. Tests: strategy tests, a replay test through `StrategyRun`, golden policy (new golden file or none), and add to the benchmark estimator list. Test-only strategies go in `IndooroNavigationTestKit` and a test registry instance.
5. Replay it with the command in "Replay a recording" below, `--strategies trilateration,<id>`.

**Change routing or graph rules**
1. Rules in `IndoorGraph.swift` (`hasUsableGeometry`, `footprintCells`, `RotatedRectGeometry`, `shortestRoute`, `turnPenaltyMeters`) and `AccessCells.swift`. Grid is 1 m cells.
2. A rule change is a cross-client change: update the JSON files in `spatial/vectors` and the Python reference `spatial/reference/spatial_model.py` first (command python3 with `spatial/reference/run_vectors.py`, invocation UNVERIFIED), then the Swift runners `SpatialGridVectorTests`, `SpatialAccessVectorTests`, and the backend/web clients that use the vectors. Vectors are never edited from the Swift side alone.
3. Known divergences are the dictionary `SpatialGridVectorTests.knownDivergences` plus `spatial/DIVERGENCES.md`. A listed case must still differ; if you fix it the test fails until you remove the entry.
4. Run `swift test --filter 'RoutingTests|GraphTotalityTests|ElementGeometryTests|RotatedShelfTests|GraphRoutingPropertyTests|Spatial'`. Goldens may move (route in `off-route-reroute`, `tour-stop-done`).
5. Determinism: the A* comparator is a total order (f, g, node, direction); CI repeats nav tests in separate processes. Do not iterate dictionaries/sets in route code.

**Wire an existing library feature into the app (glue)**
Pattern, using guidance banner or quality halo as example:
1. Core state already exists in `IndooroNavigation` (pure, tested). The app consumer is `NavigationSession`: it owns a `NavigationSessionCore`, subscribes in its `init`, and `publish()` copies core fields into `@Published` properties.
2. Add the `@Published` property in `NavigationSession`, fill it in `publish()` (or the `handle(_:)` path) from the core.
3. Read it in `StoreMapPage` (view in `swift/indooro-EinkaeuferFinal/indooroApp/Views/Components`, e.g. `GuidanceBannerView`), add accessibility identifiers.
4. If it needs new radio/strategy input, the call goes in `BeaconManager` next to `positioningStrategy.observe` (step 2 above). `BeaconManager` has no unit tests: keep the glue to one line and put logic in the Kit module.
5. Gate by profile (`AppEnvironment.allowsExtendedFeatures`) if not ready for pilot users. Add a UI test against `scripts/dev/mock_mobile_api.py`. Active changes: `add-ios-guidance-banner-ui`, `add-positioning-quality-indicator`, `add-store-entrance-detection`.

**Add a recording field**
1. Writer: `NavigationRecorder.swift` (DEBUG only; writes schema indooro-recording/2, so app recordings resolve to origin `unknown`). Reader/parser and `RecordingMetadata` in `NavigationReplay.swift` (`supportedSchemas` /2 and /3).
2. Schema: `recording/schema/indooro-recording-3.schema.json`; samples in `recording/schema/samples`; check `recording/conformance/run_conformance.py`.
3. There are three parsers (Swift, TypeScript, Python under `scripts/field`); change all and the conformance vectors together.
4. Tests: `RecordingMetadataTests`, `RecordingProvenanceTests`, `RecordingParserPropertyTests`, `RecordingConformanceTests`; run pytest on `recording/conformance` and `scripts/field` (see section 8).
5. Raising the writer to /3 is open (`extend-recording-format-provenance`, not in the active list; check `openspec/changes/archive`).

**Replay a recording**
```
swift run --package-path swift/indooro-EinkaeuferFinal/Packages/IndooroKit indooro-replay \
  <recording.jsonl> --layout <layout.json> --out /tmp/replay [--strategies trilateration,gridBayes] [--warmup SECONDS]
```
Exit 0 done, 2 bad call or unknown strategy, 3 no epoch with truth. Output indooro-position-comparison/2 (json, csv, txt). Origin comes only from an explicit `origin` in a /3 session line; `synthetic-*` files print SYNTHETIC. Details: `swift/indooro-EinkaeuferFinal/TESTING.md`, "Positioning strategies and indooro-replay".

**Run the benchmark gate locally**
```
pip install -c tools/sim-lab/constraints.txt -e "tools/sim-lab[dev]"
swift build -c release --product indooro-replay --package-path swift/indooro-EinkaeuferFinal/Packages/IndooroKit
simlab benchmark run --suite smoke --out out/smoke --work out/work
simlab benchmark check --result out/smoke/result.json     # exit 4 regression, 5 stale baseline
```
CI: `.github/workflows/benchmark.yaml` (smoke on PRs touching IndooroKit sources, `recording/`, `spatial/`; scoring nightly). Needs the built `indooro-replay` (check the workflow for how the binary path is passed). Results are SIMULATED. Doc: `tools/sim-lab/docs/BENCHMARK.md`.

## 6 Patterns that must be followed
- Positioning code goes behind `PositionEstimating`; the app talks to the interface, not to the pipeline (`BeaconManager.positioningStrategy`).
- Keep core logic in portable `IndooroNavigation`: no Apple-only imports; Linux CI must stay green.
- Deterministic code: no `Date()`/random inside the core; clocks and `SplitMix64` seeds are injected (`IndooroNavigationTestKit`).
- Tuning constants live in `StabilizedNavigationConfig.swift` with provisional-comment; do not scatter literals.
- Synthetic data must be labelled: file names `synthetic-*`, recordings `origin: simulated`.

## 7 Traps
- `poi` elements block grid cells in iOS but not in the spec/vectors (`footprintCells` excludes only beacon, entrance, anchor). Registered divergence in `SpatialGridVectorTests.knownDivergences` and `spatial/DIVERGENCES.md`. Routes can differ between clients.
- `BeaconManagerAdapterParityTests` compares the strategy path bit-for-bit against `LegacyChain` (a test-local copy of the old `BeaconManager` code). Changing pipeline behaviour on purpose breaks it; update the copy deliberately, not the tolerance.
- Golden traces (`swift/indooro-EinkaeuferFinal/NavigationFixtures/golden`) change on any behaviour change; never regenerate to "make green" without a change note.
- Shadow `PositioningEngine` stack (`swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroPositioning`, about 1900 lines) is off in every shipped config. Its `StoreDetectionService` and `LayoutRepository` duplicate logic that `BeaconManager` implements itself; the app does not use them. `StoreDetectionServiceTests` test the unused copy.
- Stale docs: `docs/engineering/FACTS.md` says Positioning/Engine is a verbatim copy; that directory was deleted (#611). `compare-positioning` is gone; use `indooro-replay`. Root `swift/indooro-EinkaeuferFinal/Package.swift` still lists `"Positioning"` in `exclude` (dead). `.github/workflows/benchmark.yaml` path filter mentions a `Positioning` glob (dead).
- Spec `openspec/specs/mobile-positioning-navigation/spec.md` is stale for constants and removed parts (MapMatcher, display filter, state machine, prediction, 18 % ranging rule, off-route 8 m/6 s/20 s). Do not implement from it; read `StabilizedNavigationConfig.swift`.
- `NavigationSessionCore` is `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/NavigationSessionCore.swift`; `aisleEvidenceHolds` there returns true unless `aislePosteriorEnabled` is on (default false in `StabilizedNavigationConfig.swift`; `NavigationSession` sets it when aisle confidence is enabled); tests `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Tests/IndooroNavigationTests/RouteAisleEvidenceTests.swift`.
- Off-route as implemented: distance to route > 4.0 m, held 2.5 s, not low confidence, aisle evidence holds -> rebuild route to active stop, `rerouteCount += 1`. No cooldown, no minimum movement, no replace threshold; a persistent bias can reroute repeatedly (`add-reroute-on-deviation`, PLANNED).
- Positioning off at start: no beacon store detection either (`centralManager(_:didDiscover)` and ranging need `.beacon`).
- App writes recordings as schema /2 without `origin`; field data from the app is `unknown` until the writer is raised.
- `weightedCentroid` is `appSelectable: false` (benchmark reference). `registry` comment saying `gridBayes` is selectable "via Info.plist" is misleading: the key is not set.
- `swift test` in the IndooroKit package fails locally on Xcode 27.2 / SwiftPM 6.4.2 (40 fixture-path failures, `TestFixtures.swift`); CI is green.
- `KalmanFilter` parameter names R/Q are swapped vs convention and the filter is not the default (`filterKind = .timeConstant`).
- A* and graph build run synchronously on the main actor (main-thread cost UNVERIFIED; Instruments task open).

## 8 Tests
```
cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit
swift test                              # full, macOS (see local failure above)
INDOORO_CORE_ONLY=1 swift test          # portable set, same as Linux CI
swift test --filter GoldenTraceTests
swift test --filter 'Spatial'           # INDOORO_SPATIAL_VECTORS_DIR=<dir> overrides the vector directory
swift test --skip-build --filter IndooroNavigationTests   # run twice to check determinism
cd swift/indooro-EinkaeuferFinal && swift test            # root package
docker run --rm -v "$PWD":/w -w /w/swift/indooro-EinkaeuferFinal/Packages/IndooroKit swift:6.2-noble swift test
python3 spatial/reference/run_vectors.py
python3 -m pytest recording/conformance scripts/field
```
- No test touches a real device; CoreLocation/CoreBluetooth behaviour, heading and permission flow are device-only and UNVERIFIED.
- `FieldExportTests` replays a real recording only if env `FIELD_REPLAY_RECORDING` and `FIELD_EXPORT_LAYOUT` are set; none is in the repo.

## 9 Read next
- `docs/agents/ios-app.md` (app shell, profile, UI tests).
- Specs: `openspec/specs/mobile-positioning-navigation/spec.md` (stale parts), `openspec/specs/positioning-strategy/spec.md`, `openspec/specs/recording-format/spec.md`, `openspec/specs/spatial-store-model/spec.md`, `openspec/specs/swift-spatial-conformance/spec.md`, `openspec/specs/swift-navigation-core-portability/spec.md`, `openspec/specs/positioning-benchmark/spec.md`, `openspec/specs/mobile-store-detection/spec.md`.
- `docs/archive/NAVIGATION_REVIEW.md`, `swift/indooro-EinkaeuferFinal/TESTING.md`, `swift/indooro-EinkaeuferFinal/NavigationFixtures/BASELINE.md`, `spatial/README.md`, `recording/README.md`, `docs/pilot-readiness/hardware/DEVICE_RSSI_OFFSETS.md`.
