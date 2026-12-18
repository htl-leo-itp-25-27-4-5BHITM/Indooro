# Audit 01: iOS positioning and navigation code

Scope: `swift/indooro-EinkaeuferFinal/` at worktree `docs/engineering-program` (HEAD `ea2a430e`, based on `main` `61a3ab4d`).
Method: code read plus actual `swift test` runs on macOS (Apple Swift 6.2.4, arm64). Read-only on product code.
Date: 2026-12-05. Paths below are relative to `swift/indooro-EinkaeuferFinal/` unless they start with `docs/` or `openspec/`.

Evidence legend: **[C]** confirmed by code (file:line), **[T]** confirmed by a test run I executed, **[S]** suspected (plausible from code, not measured), **[X]** not verified.
Abbreviations: `Nav` = `Packages/IndooroKit/Sources/IndooroNavigation`, `Pos` = `Packages/IndooroKit/Sources/IndooroPositioning`, `BM` = `indooroApp/Managers/BeaconManager.swift`.

## 0. Executive summary

1. The live positioning chain is one shared, pure-Swift pipeline (`PositioningPipeline.tick`, `Nav/PositioningPipeline.swift:107`) used by `BeaconManager` (live), `NavigationReplay` (tests/field), `PositioningEngine` (shadow) and the compare tool. There is only ONE algorithm in iOS: per-(beacon,source) Kalman on distance, weighted-centroid + damped Gauss-Newton solver, EMA + jump gate, nearest-graph-edge projection. [C]
2. The "second tree" `Positioning/Engine` is a verbatim copy (modulo `public` and `import` lines) of `Pos` (10 files) plus `Nav/LayoutGraphSnapshot.swift`. It is a leftover of a merge: the `Positioning/README.md` instruction "delete `Engine/` when `postpilot/ios-architecture` is merged" is now due, because that branch IS merged (commit `81477afa`). [C, diffed]
3. The "shadow engine" (`PositioningEngine`, `ShadowPositioning`) is not an alternative algorithm. It re-hosts the same `PositioningPipeline` behind a `BeaconRadio` protocol and an actor. The "pre-registered decision rule" comparing "current pipeline vs engine" therefore compares two wrappers of identical maths and cannot show accuracy gains. [C]
4. With the Info.plist flag `IndooroShadowPositioning` = true (default false, `indooroApp/Info.plist:7`) it is NOT only a shadow: `NavigationSession.attach` then takes route/progress ticks from the engine snapshot stream instead of from `BeaconManager` (`indooroApp/Utilities/NavigationSession.swift:97-111`), while the map marker still shows `BeaconManager.userPosition`. [C]
5. There is no real beacon recording in the repository; all accuracy numbers are synthetic. `NavigationFixtures/recordings` does not exist, the field tests are skipped (`FieldExportTests.swift:289,302`). [C,T]
6. Test status now: IndooroKit package 402 tests, 0 failures, 2 skipped; root package 144 tests, 0 failures. [T]
7. Linux: no target compiles on Linux today. Cheap blockers (`import simd`, `import CoreGraphics`, `import os`/`OSLog`, `URLSession`, `CryptoKit`) are small and mechanical. `IndooroUpsell` and, after two trivial edits, `IndooroModels`/`IndooroNavigation` are the plausible Linux targets. A real Linux build was NOT run (see section 9).
8. Biggest confirmed technical problems: heavy Kalman lag on distance (steady-state gain 0.068, about 5 s on RSSI ticks, about 15 s on 1 Hz ranging callbacks); synthetic test data that is circular and too clean; position frozen forever when fewer than 3 beacons are fresh; loose numeric beacon-identity fallback; iBeacon measured-power byte ignored; default TX power -72 dBm and path-loss 2.8 unmeasured; main OpenSpec spec describes the deleted old pipeline.

## 1. Data flow from BLE observation to displayed position

### 1.1 Sensors and APIs [C]

Two radio paths run in parallel in `BeaconManager` (live) and identically in `CoreLocationBeaconRadio` (engine):

| Path | API | Code | Observation content | Rate |
| --- | --- | --- | --- | --- |
| A (preferred) | CoreLocation iBeacon ranging (`CLBeaconIdentityConstraint`, `startRangingBeacons(satisfying:)`) | `BM:2141-2154`, delegate `didRange` `BM:2381-2395`, `handleRangedIBeacons` `BM:922-967` | per beacon: `uuid, major, minor, rssi, accuracy (m, Apple-computed), proximity` | CoreLocation default, about 1 Hz per beacon (not configurable; **[X]** not measured) |
| B (fallback) | CoreBluetooth `scanForPeripherals(withServices:nil, allowDuplicates:true)` | `BM:2197-2211`, `didDiscover` `BM:2242-2319` | `rssi`, manufacturer data parsed as iBeacon (uuid, major, minor), `CBAdvertisementDataTxPowerLevelKey`, local name | one callback per advertisement (advertising interval unknown, FACTS says undocumented) |

- iBeacon manufacturer data parser reads bytes 0..23 only (company 0x004C, type 0x02, len 0x15, uuid, major, minor): `BM:2450-2475`, `Pos/IBeaconAdvertisement.swift:6-25`. **The measured-power byte (index 24) is never read.** TX power comes from `CBAdvertisementDataTxPowerLevelKey` (normally absent for iBeacon frames) and otherwise falls back to the constant `defaultTxPowerDBm = -72`. [C]
- Frames with RSSI 0 or 127 are dropped (`BM:2249-2251`, `NavigationReplay.swift:686`). [C]
- A tick uses RSSI (path B) for a beacon only if that beacon has NO fresh ranging measurement (`BeaconMeasurementStore.shouldUseRSSI`, `Nav/BeaconMeasurementStore.swift:116`; `PositioningPipeline.swift:115`). [C]
- Name-based RSSI path: any advertisement whose local name contains "Indooro" is recorded under that name even without iBeacon identity (`BM:2306-2316`, `PositioningEngine.swift:221`). [C]

### 1.2 Beacon identity matching [C]

- Exact: `(uuid, major, minor)` equals the layout beacon (`BM:999-1005`, `Pos/BeaconCatalog.swift:48-52`).
- **Loose fallback for ranging only**: if no exact match, match a layout beacon whose name ends with an integer equal to both major and minor, then equal to minor, then equal to major (`BM:969-997`, `BeaconCatalog.swift:56-77`). The fallback applies to every ranged beacon of any UUID in the constraints (store-detection UUIDs are ranged UUID-wide, `BM:2040-2086`). A foreign beacon (other store or other UUID) whose minor equals the trailing number of a layout beacon name is attributed to it. [C]
- Missing major/minor in the layout JSON default to the trailing integer of the name for both (`BM:2018-2038`, `BeaconCatalog.swift:21-23`). [C]
- Advertisement path (B) uses the strict exact match only (`BM:2279-2284`; `PositioningEngine.swift:220`). [C]
- Unmatched iBeacons are recorded as `scan` lines in DEBUG recordings (diagnostic only). [C]

### 1.3 Pipeline (one tick every 0.35 s)

Timer: `Timer.scheduledTimer(0.35 s)` on the main run loop (`BM:582-590`). Warm-up 1.2 s measured from `BeaconManager` creation (`BM:598-600`, `startTime` `BM:249`), not from the scan start. [C]

| Stage | Detail | Constants | Evidence |
| --- | --- | --- | --- |
| 1 RSSI window (path B only) | samples buffered since previous tick (buffer holds max 12 per beacon, cleared after every tick), sort, drop min and max if n >= 5, mean | max 12, trim at n>=5 | `PositioningPipeline.swift:14-46, 232-269`; `RSSISampleBuffer.removeSamples` after tick `BM:615` |
| 2 RSSI to distance | `d = 10^((txPower - rssi) / (10 n))`, clamp | txPower = advertised or -72 dBm; n = 2.8; clamp 0.35..11 m | `PositioningPipeline.swift:272-276`; `StabilizedNavigationConfig.swift:37-38` |
| 2' Ranging distance | Apple `accuracy` used directly; valid only if `rssi < 0`, `accuracy` finite and > 0; clamp 0.35..11 | | `BeaconMeasurementStore.swift:84-113` |
| 3 Per-beacon filter | 1-D Kalman on distance, one filter per (beacon, source), reset when measurement is stale | process noise 0.02 (code calls it `R` but uses it as process noise, `Q` as measurement noise), measurement noise 4.0, init P = 1 | `BeaconMeasurementStore.swift:60`; `KalmanFilter.swift:23-56` |
| 4 Quality | RSSI: `0.42*stability + 0.33*sampleCount + 0.25*freshness`, stability = `1 - sigmaRSSI/9` (min 0.08), sampleCount = `n/6` (0.2..1). Ranging: `0.42*signal + 0.38*distance + 0.20*proximity`, signal = `(rssi+92)/34`, distance = `1 - acc/6`, proximity weights 1.0 / 0.8 / 0.28 / 0.05 | | `PositioningPipeline.swift:250-260, 279-300` |
| 5 Selection | per beacon: ranging while fresh (< 2.0 s old), else RSSI while fresh, else none. All fresh beacons with `0 < d < 11 m` and quality > 0 enter the solver (no "nearest K" selection) | stale 2.0 s | `BeaconMeasurementStore.swift:143-204` |
| 6 Minimum beacons | solver needs >= 3 usable; with fewer, `solve` returns nil and the tick has no position | 3 | `BeaconPositionSolver.swift:41-43`; `StabilizedNavigationConfig.swift:34` |
| 7 Solver | weighted centroid as seed (weights `quality / d * freshness`); start = `0.62*previousSolution + 0.38*centroid`; up to 10 damped Gauss-Newton steps (damping 0.55, Huber residual scale 0.85 m, weight `quality * huber * 1/max(0.4,d) * freshness`), clamp to layout bounds; take refined point if its weighted RMS residual <= centroid residual + 0.05 m | iterations 10, step stop 0.0001 (squared), damping 0.55, huber 0.85 | `BeaconPositionSolver.swift:45-81, 110-148` |
| 8 Confidence | `0.45*trackingConfidence + 0.55*solverConfidence`. Tracking: `0.30*count + 0.30*quality + 0.20*freshness + 0.20*proximity`. Solver: `0.24*count + 0.28*geometry + 0.24*quality + 0.24*residual` (residual score `1 - r/2.2`) | thresholds low 0.35, recover 0.55 | `PositioningPipeline.swift:144, 302-330`; `BeaconPositionSolver.swift:62-72` |
| 9 Estimator (smoothing + jump gate) | gate: hold solved point if `|solved - estimate| > 2.5 m/s * dt + 0.85 m` (dt = time since last ACCEPTED point, so the allowance grows while holding); a held point becomes a candidate; 3 candidates within 1.275 m of the first confirm the jump and the estimate JUMPS (no smoothing). Otherwise EMA `estimate += alpha*(solved-estimate)`, `alpha = 0.18 + (0.46-0.18)*confidence` | see provisional table | `PoseFusionService.swift:45-103` |
| 10 Projection | nearest point on any graph edge (no distance limit, no history, no heading). "Walkable area" = lines connecting free 1 m cell centers | | `WalkableProjector.swift:14-19`; `IndoorGraph.swift:143-170` |
| 11 Output | `PositioningTick{solvedPoint, confidence, wasHeld, projectedPoint}`; `BeaconManager.publish` sets `rawUserPosition` = solved and `userPosition` = projected; marker animation provides display smoothing | | `BM:666-708` |

### 1.4 Sticky/hold/timeouts [C]

- No explicit "sticky" or display hold. State that persists: the estimator estimate (never cleared except by `calibrate`/layout change), `lastSolvedPoint` (seed).
- Beacon timeout: measurement dropped and its Kalman filter reset after 2.0 s without update (`expireStaleMeasurements`, `BeaconMeasurementStore.swift:170-176`).
- **When fewer than 3 beacons are fresh, `projectedPoint == nil`, and `BeaconManager.publish` only writes `userPosition` when a projection exists (`BM:704-708`). The marker therefore freezes at the last position indefinitely; only `isPositionTrusted` drops and the UI shows a hint (`StoreMapPage.swift:729`).** The engine behaves the same (`PositioningEngine.swift:292-294`). `NavigationSessionCore` sets low confidence from the tracking confidence only (`applyConfidence`). [C]
- Jump gate holds a candidate for >= 3 ticks (about 1 s at 0.35 s); during that time the displayed position stays at the old estimate. [C]

### 1.5 Latency budget (derived) [C, arithmetic]

Kalman steady state with R=0.02, Q=4.0: predicted variance `Pp = (R + sqrt(R^2 + 4RQ))/2 = 0.293`, gain `K = Pp/(Pp+Q) = 0.068` per update. Time constant about 14.7 updates. For path B (one update per 0.35 s tick) that is about 5 s of lag on distance; for path A (the filter is updated per ranging callback, about 1 Hz) it is about 15 s. This is before the EMA (alpha 0.18..0.46) and the 3-tick jump confirmation. `docs/archive/NAVIGATION_REVIEW.md` and BASELINE.md already mention "mehrere Meter hinter der Wahrheit"; the 15 s figure for ranging is derived here and not measured. [C for formula, X for field]

## 2. The two trees

| Item | `Packages/IndooroKit/Sources/IndooroPositioning` (+ `IndooroNavigation`) | `Positioning/Engine` | `Positioning/Compare`, `Positioning/CLI` |
| --- | --- | --- | --- |
| Build | SwiftPM package `IndooroKit` (tools 6.0), linked into the app (`MCindooroApp.xcodeproj`) | compiled only into root SwiftPM target `IndooroNavigationCore` (`Package.swift`, `sources: [... "Positioning/Engine", "Positioning/Compare"]`); NOT in the Xcode project (README line 3) | `Compare` in `IndooroNavigationCore`; `CLI/main.swift` = executable `compare-positioning` (`ComparePositioningCLI`) |
| Content | 16 files incl. CoreLocation/CoreMotion radios, `LayoutRepository`, `StoreDetectionService`, `SnapshotTickAdapter` | 11 files + `MainCompat.swift` | `ComparisonPaths`, `ComparisonMetrics`, `TruthTrack`, writers; CLI prints summary, writes CSV/JSON/TXT |
| Origin | merged from `postpilot/ios-architecture` | "copy of the engine core of `postpilot/ios-architecture` at 75ec224f" (`Positioning/README.md`), created in #217 (`d7efc854`) | #217 (`d7efc854`), openspec `compare-positioning-pipelines` |

Facts:
- Duplicates: 10 files identical after removing `public ` and `import` lines (`BeaconCatalog, BeaconRadio, HeadingFusion, HeadingProvider, IBeaconAdvertisement, MotionProvider, PositionSnapshot, PositioningClock, PositioningEngine, StreamBroadcaster`) plus `LayoutGraphSnapshot`. Checked with `diff` after `perl -pe 's/\bpublic (?=\w)//g'`. `PositioningEngine.swift` is 359 lines in both. [C]
- `Positioning/Engine/MainCompat.swift` only adds `activeMeasurementCount(at:)` and `IndoorGraph: @unchecked Sendable`, both already part of `Nav` now (`BeaconMeasurementStore.swift:180`, `IndoorGraph: Sendable` `IndoorGraph.swift:44`). Obsolete. [C]
- The test helper files `SyntheticRecording.swift`, `SyntheticWalk.swift`, `SeededRandom.swift`, `TestLayouts.swift` are also duplicated byte-identically between `Tests/IndooroNavigationCoreTests/` and `Packages/IndooroKit/Tests/IndooroNavigationTests/`. [C, diff -q]
- Live in the app: `BeaconManager` (legacy owner of radio, timer, publish) running `PositioningPipeline` from `IndooroNavigation`. `ShadowPositioning` + `PositioningEngine` exist in the app target but are off by default (`Info.plist:7-8`, `AppEnvironment.isShadowPositioningEnabled`, DEBUG env `INDOORO_SHADOW_POSITIONING=1`). [C]
- Shadow behaviour: with the flag on, `PositioningEngine` starts with `trackingMode == .beacon` (`BM:535`), gets layouts (`BM:1637`) and calibrations (`BM:753`), runs its own CoreLocation/CoreBluetooth radio (so two radio stacks run), logs the distance to the legacy position every 5 s (`ShadowPositioning.swift:20, 68-86`), and (flag on) feeds `NavigationSession` (see summary item 4). [C]
- `StoreDetectionService` and `LayoutRepository` (in `Pos`) are not used by the app target: the app still has the legacy `BeaconManager.handleDetectedStoreBeacon` and its own layout loading (grep shows only `AppDependencies` and `ShadowPositioning` reference the engine side). [C]
- `compare-positioning` replays one `indooro-recording` through `CurrentPipelinePath` (calls `PositioningPipeline.tick` like `BeaconManager`) and `EnginePath` (calls `PositioningEngine.ingest` + `runTick` with a manual clock) and computes metrics per path (`Positioning/Compare/ComparisonPaths.swift`, `ComparisonMetrics.swift`). Both paths run the same `PositioningPipeline`; differences can arise only from beacon-name mapping (`unmappedMeasurements`), warm-up, calibration handling. [C]

## 3. Coordinate system

- Layout JSON `LayoutData{shopName, gridSize{width,height}, elements[]}` (`IndooroModels/LayoutData.swift`). Element fields: `id, type, beaconId, beaconUUID, beaconMajor, beaconMinor, x, y, width, height, rotation, accessAngle, category, meter, label, anchorId`. [C]
- Unit: 1 grid cell = 1 m (documented in FACTS and `docs/pilot-readiness`; the code treats map units as meters: distances in meters are compared directly with map coordinates, e.g. `BeaconPositionSolver` residuals, `maxDistanceMeters`). There is NO scale factor anywhere in the Swift code. [C]
- Origin top-left, y downwards (`RotatedRectGeometry` comment in `IndoorGraph.swift`, `LayoutGraphSnapshot.bounds` "Ursprung links oben"). Graph node for cell (x,y) at `(x+0.5, y+0.5)`, id `y*gridWidth + x` (`IndoorGraph.swift:81-87`). Beacon positions are the raw continuous `x,y` of the beacon element (`BM:1660-1664`, `NavigationReplay.layoutBeacons` `:566-571`); the admin coverage tool maps beacons with the same `-0.5` cell-center convention (`admin-ui/src/editor/coverage.ts:190`), so no offset defect found. [C]
- How beacons reach the app: layout JSON from the backend (`/mobile/stores/.../layout`, `layout/current`, history/version endpoints, `BM:1273-1620`), cached offline in `LayoutCacheStore`, fallback bundle layout. Beacons are layout elements `type == "beacon"` with `beaconId` (name), `beaconUUID`, `beaconMajor`, `beaconMinor` (aliases `uuid/major/minor/identityKey` accepted by the decoder `LayoutData.swift:121-170`). There is no separate beacon API. [C]
- Layout size is read from `gridSize` and only used as solver bounds `CGRect(0,0,w,h)` and graph size. [C]
- Stop target point = shelf center `(x + width/2, y + height/2)` (`indooroApp/Managers/ShoppingListManager.swift:285-288`), then A* targets the nearest graph node (`IndoorGraph.shortestRoute(from:to:)` `:229-232`). `accessAngle` is decoded but never used in iOS (`grep accessAngle` hits only the model). There is no "shelf access point" concept: the route ends at whichever free cell is nearest to the shelf center. [C]

## 4. Routing

- Graph: `IndoorGraphBuilder.fromLayout` (`IndoorGraph.swift:448-562` region): blocked cells = all elements except `beacon`, `entrance`, anchors; axis-aligned rectangles use `floor(x), floor(y), ceil(width), ceil(height)`; rotated rectangles use a separating-axis test with epsilon 1e-6 (`RotatedRectGeometry`). 4-neighbour edges between free cells, cost = Euclidean length 1.0 each; single floor 0; edge types `corridor/door/stairs` exist but only `corridor` is built. [C]
- A*: states `(node, direction sector 1..8)`, binary heap, Euclidean heuristic, turn penalty 1.5 m per direction change (provisional), deterministic tie-break `f, g, node id, direction` (`IndoorGraph.shortestRoute` `:258-344`). Distance matrix for planning via Dijkstra (`distances(fromNodeID:)`). [C]
- Start/end: `nearestNode` (`:107`) does a linear scan with strict `<` over `nodesByID.values`; ties are resolved by Swift's per-process randomized dictionary order. For a point equidistant to several nodes (typical: shelf center with symmetric free cells on both sides) the chosen access cell can differ between runs. The A* itself is deterministic given the node pair. [C for code, S for field effect]
- No walkable-area polygon: "walkable" = graph edges. Projection onto the nearest edge picks the nearest free cell line, including across a shelf (a point inside a 2-cell-deep shelf snaps to the nearer side). No topological map matching. [C]
- Session core (`Nav/NavigationSessionCore.swift`, pure struct): owns plan, active stop, route, progress, off-route evidence; position ticks change only progress and off-route; Stop changes only through events (`stopCompleted/stopSkipped/listChanged/replanRequested/...`); counter `stopChangeWithoutEventCount` asserts the invariant. Progress = arc length of the closest point on the route polyline, never decreases unless the projection is > 3.0 m behind the maximum. Off-route: projected position farther than 4.0 m from the route and not low-confidence, for 2.5 s, then rebuild the route from the projected position (single rule). Without trusted position the route starts at the entrance (or last completed stop). [C]
- Tour planning (`Nav/TourPlanner.swift`): distance matrix + nearest neighbour with tie-break (orderSeed, title) + 2-opt on the open path; only on planning events. Measured in BASELINE: 25 stops, 55.8 ms debug, NN 271.8 m vs NN+2-opt 251.3 m. [C]
- A* time: about 4.9 ms per route on the 40 x 60 demo layout (debug) per BASELINE.md; planning runs synchronously on main. [C]

## 5. Recorder and replay

### 5.1 Format `indooro-recording/2` (JSON Lines, sorted keys, one object per line) [C]
Types and fields (`Nav/NavigationReplay.swift:6-390`):

| `type` | Fields |
| --- | --- |
| `session` (first line) | `t, schema ("indooro-recording/2"), app (version string), deviceModel (utsname machine, sanitized), os ("iOS x.y.z"), scenario? (S1..S4), role? (calibration/evaluation)` |
| `layout` | `t, layoutId?, revision, shopName?` |
| `measurement` | `t, source (rssi/ranging), beacon (layout name), rssi, accuracy?, proximity? (immediate/near/far/unknown), txPower?` |
| `scan` | `t, major, minor, rssi` (unmatched iBeacon, at most 1 per second per key; ignored by replay) |
| `event` | `t, kind (startTour, stopDone, stopSkipped, listChanged, replan, routeModeToggled, calibrate, stopTour, setTarget, clearTarget), plan? [{id,title,x,y}], x?, y?, optimize?` (`optimize` is never written by the app) |
| `truth` | `t, x, y, marker? (^M[0-9]{1,3}$)` (long-press on the map in debug mode) |
| `step` | `t, steps (cumulative), distance?, source ("pedometer")` |
| `heading` | `t, degrees, accuracy, source ("compass")` |
| `sync` | `t, label (^sync-[0-9]{1,4}$)` |

Unknown line types are skipped when parsing; broken known lines throw (`parse` `:405-416`). Schema v1 recordings (no session line) remain readable. Timestamps are Unix seconds from `Date()`. [C]

Recorder (`indooroApp/Utilities/NavigationRecorder.swift`): `#if DEBUG` only, `Documents/NavigationRecordings/<ISO8601>.jsonl`, buffered, flushed every 2 s, CMPedometer started with the recording, no network upload. Not present in Release builds (so a field-day needs a DEBUG build; this matches open PR #226 "field-day debug build"). [C]

### 5.2 Replay [C]
`NavigationReplay.run(recording:layout:config:entrance:)` (`NavigationReplay.swift:540-837`): virtual clock ticks every `updateIntervalSeconds` starting at the first line; lines up to the tick time are applied first; measurement lines feed `RSSISampleBuffer` / `BeaconMeasurementStore.recordRanging`; then `PositioningPipeline.tick` and `NavigationSessionCore.tickUpdated`. No warm-up (differs from the app; the compare tool adds warm-up). `step`/`heading` lines only enter the timeline when `motionAided` is true. Events drive the session. Replay is deterministic apart from `planningSeconds` (wall time).

Metrics (`ReplayMetrics`): `tickCount, durationSeconds, rerouteCount, reroutesPerMinute, activeStopChangesWithoutEvent, projectedJumps, maxProjectedStepMeters, meanLagMeters, p95LagMeters (projected position vs truth, evaluated at the first tick after a truth marker), offRouteDetectionDelays, lowConfidenceToggles, planningSeconds, routeBuildCount`. **No aisle-correctness metric exists in iOS code** (grep `aisle` finds nothing in `Packages/IndooroKit/Sources`, `Positioning`, `indooroApp`). Field export adds a tick CSV `t,truth_x,truth_y,est_x,est_y,proj_x,proj_y,confidence,beacons_used,route_rebuild,stop_change` (`csvHeader` `:426`). [C]

`Positioning/Compare` metrics (`ComparisonMetrics.swift`): `epochs, epochsWithTruth, validEstimates, failedEstimates, outageRate, mean, median, rmse, p90, p95, max, within2/3/5 (share of all truth epochs), pairs, jumps, jumpRate (speed > 2 m/s between consecutive positions, gap <= 2 s)`. Definitions mirror `tools/beacon-lab/docs/METRICS.md`. Still no aisle metric. [C]

### 5.3 Fixtures and baseline [C]
- `NavigationFixtures/synthetic/`: `layout-synthetic-testraum.json` (12 x 10 grid, entrance at (0,8), 4 beacons `Indooro1..4` at (2,1.5), (10,1.5), (2,8.5), (10,8.5)) and `synthetic-testraum-2026-10-19-1.jsonl` (generated by `scripts/field/make_synthetic_walk.py`, "NOT a measurement"). Used by `Tests/IndooroPositioningCompareTests`.
- `Packages/IndooroKit/Tests/IndooroNavigationTests/Resources/layout-demosupermarkt.json` (40 x 60) plus an injected 8 m beacon raster (`TestLayouts.demoSupermarket(beaconSpacing: 8)`), `store-layout-with-anchors.json`.
- `NavigationFixtures/BASELINE.md`: before/after tables of defects from `NAVIGATION_REVIEW.md` (lag 5.9 m to 0.53 m at 1.3 m/s, stand jitter, A* shape count 4 to 1, MapMatcher stuck aisle 55.5 to 59.5, planning 55.8 ms) and the motion-aided synthetic numbers.
- Scenarios in `NavigationReplayTests` (10 `REPLAY` reports; the spec numbers scenarios 1 to 8): `entranceStart`, `stationary60s` (two equidistant stops, sigma 0.5 m, 60 s, 0 reroutes, p95 < 3 m), `walkClean` / `walkOutliers` (6 m spike every 9th tick), `wrongAisle` (17 m truth jump through blackout, expect exactly 1 reroute, `projectedJumps == 1`), `dropout` (35 % beacon dropout), `longBlackout` (5 s, expect `lowConfToggles == 2`), `events`, `determinism` (replay twice equal), `rssiOnly` (mean lag < 4 m).
- Synthetic noise (`SyntheticRecording.swift:9-99`): one measurement set per 0.35 s tick for all beacons within 10.5 m; ranging accuracy = true distance + Gaussian(sigma 0.3 m default, 0.5 in the stationary test), floor 0.4 m, RSSI = `-55 - 4 d` (cosmetic); RSSI mode = `-72 - 28 log10(d) + N(0, 1.5 dB)` with 3 samples per tick; dropout probability and range spikes optional; SplitMix64 seeded. Weaknesses: **(a)** the RSSI generator uses exactly the solver's model (-72 dBm, exponent 2.8 = 28/10), so the test is circular; **(b)** ranging callbacks come every tick (2.9 Hz) while real CoreLocation is about 1 Hz, which hides about 3x of the Kalman lag; **(c)** no bias, multipath, body shadowing or per-beacon offsets; sigma 0.3 m is far below indoor BLE reality (**[S]**: typical 2 to 4 dB RSSI jitter gives 20 to 50 percent distance error at n=2.8). The test numbers are regression tests, not accuracy evidence. [C]

## 6. Motion and PDR (`improve-positioning-with-motion`)

- Flag `MotionConfig.motionAided` default false (`StabilizedNavigationConfig.swift:17`); property is `internal` (not settable from the app) and `StabilizedNavigationConfig.default` is used by both `BeaconManager` and `PositioningEngine`. [C]
- Implemented behind the flag: `MotionTracker` (cumulative steps, standing = no new step for 1.5 s, heading validity), `PositioningPipeline.motionAid` (standing lowers EMA alpha x0.2 and raises jump confirmations to 12; step displacement = new steps x 0.7 m along the outgoing graph edge best aligned with the compass heading within 60 degrees), `PoseFusionService.update(... motion:)` (displacement applied as prior before gate/EMA). Steps arriving in a tick without BLE solution are discarded. [C]
- Wiring: the recorder writes `step` and `heading` lines (DEBUG only). `BeaconManager` does NOT call `recordStep`/`recordHeading` (grep); the live sensor feed is not wired (design.md says so). `PositioningEngine.ingest` forwards steps/headings to the pipeline, but with the flag off they are no-ops. So PDR is replay-only. [C]
- No heading-to-layout-north offset; compass convention `map = pi - bearing` (`MotionTracker.swift:66-70`). [C]
- Evidence: only synthetic (standing path 2.92 m to 0.87 m, mean lag 3.22 m to 2.01 m); group 4 (real recordings) open (0/3 tasks in section 4). [C]
- Classification: prototype (5).

## 7. Parameters marked `// provisional`

All in `Nav/StabilizedNavigationConfig.swift` unless noted. All are unvalidated by real data (no recordings exist).

| Group | Parameter | Value | Line |
| --- | --- | --- | --- |
| Motion | `motionAided` (flag) | false | 17 |
| Motion | `standingAfterSeconds` | 1.5 s | 18 |
| Motion | `standingAlphaFactor` | 0.2 | 19 |
| Motion | `stepLengthMeters` | 0.7 m | 20 |
| Motion | `headingToleranceRadians` | pi/3 (60 deg) | 21 |
| Motion | `standingJumpConfirmations` | 12 | 22 |
| Motion | `headingMaxAccuracyDegrees` | 25 deg | 24 |
| Motion | `headingMaxAgeSeconds` | 2.0 s | 25 |
| Estimator | `estimatorHighConfidenceAlpha` | 0.46 | 45 |
| Estimator | `estimatorLowConfidenceAlpha` | 0.18 | 46 |
| Estimator | `maxPlausibleSpeed` | 2.5 m/s | 49 |
| Estimator | `jumpMargin` | 0.85 m | 50 |
| Estimator | `jumpConfirmations` | 3 | 51 |
| Estimator | `jumpClusterRadius` | 1.275 m | 52 |
| Route | `defaultTurnPenaltyMeters` / `turnPenaltyMeters` | 1.5 m | 57, 59 |
| Route | `progressBacktrackToleranceMeters` | 3.0 m | 61 |
| Route | `offRouteDistanceMeters` | 4.0 m | 64 |
| Route | `offRouteHoldSeconds` | 2.5 s | 65 |
| Planning | `twoOptMinimumGainMeters` | 0.01 m | 76 |
| Planning | `twoOptMaxPasses` | 50 | 77 |
| App | `ArrivalSuggestionConfig.defaultDwellSeconds` | 5 s (radius = max(3 m, measured median error), suppression 30 s not marked) | `indooroApp/Utilities/ArrivalSuggestionDetector.swift:14` |

Not marked provisional but equally uncalibrated (no field basis): `BeaconPositioningConfig` (update 0.35 s, warm-up 1.2 s, stale 2.0 s, min beacons 3, distance clamp 0.35..11 m, path-loss exponent 2.8, default TX power -72 dBm, solver residual scale 0.85, damping 0.55), `ConfidenceConfig` (low 0.35, recover 0.55, min beacons for tracking 3, unused), the confidence formula weights (0.24/0.28/0.30/0.20/0.45/0.55), the quality formulas, Kalman 0.02/4.0, solver seed mix 0.62/0.38, Huber constants. The `StabilizedNavigationConfig.confidence.minBeaconCountForTracking` field is defined but never read (grep). [C]

## 8. Defects and architectural problems

### Confirmed by code [C] or test [T]

| # | Finding | Evidence | Effect |
| --- | --- | --- | --- |
| D1 | Position frozen without time limit when < 3 beacons fresh (or no projection). Marker stays at last point, only a trust flag changes. | `BM:704-708`, `PositioningEngine.swift:292-294`, `PositioningPipeline.swift:130-141` | "Position stuck too long": a customer can walk several aisles while the dot stays; the route progress also stops (session receives nil) |
| D2 | Kalman on distance is too slow: steady gain 0.068 per update (R 0.02, Q 4.0). Ranging path updates the filter per callback (about 1 Hz) so about 15 s time constant | `BeaconMeasurementStore.swift:60,101`; arithmetic in 1.5 | Position trails the walker, then catches up by jump gate (sawtooth); BASELINE "Sagezahn" at confidence 0.2 |
| D3 | Jump gate: after 3 confirmations the estimate jumps unsmoothed to the new point; projected 17 m jump is accepted exactly once (test `wrongAisle`) | `PoseFusionService.swift:88-94`; `NavigationReplayTests.swift:105-125` [T] | Aisle changes appear as a teleport after about 1 s plus filter lag; no intermediate positions |
| D4 | Projection is "nearest graph edge" without topology, history or shelf semantics; aisle assignment inherits the solver's lateral error (typical aisle width 2 to 3 m is smaller than expected BLE error) | `WalkableProjector.swift`, `IndoorGraph.swift:143-170` | Wrong-aisle display likely whenever solver error > half the aisle width; no metric detects it (no aisle metric) |
| D5 | Source switching ranging <-> RSSI uses two different distance models (Apple `accuracy` vs path-loss -72/2.8) and cold RSSI filters | `BeaconMeasurementStore.swift:158-167` | Step in per-beacon distance when ranging goes stale > 2 s (S for the field size) |
| D6 | Loose numeric beacon-identity fallback (`trailing integer == minor/major`), ranging only, applies to foreign UUIDs of store detection too | `BM:969-997`, `BeaconCatalog.swift:56-77` | Wrong beacon mapping: foreign or mis-registered beacon with minor N is treated as layout beacon "...N" and pulls the solution towards a wrong anchor. Wrong mapping has no detector except DEBUG `scan` lines |
| D7 | iBeacon measured-power byte ignored; TX power from rarely present AD field or constant -72 dBm; exponent 2.8 fixed; none validated | `BM:2450-2475`, `PositioningPipeline.swift:248,272` | Systematic range bias: e.g. a beacon calibrated at -59 dBm @1 m reads 0.34 m where the real distance is 1 m (factor 10^(13/28) = 2.9 [C arithmetic]); hardware model unknown [X] |
| D8 | Solver uses all fresh beacons up to 11 m (no outlier gating beyond Huber, no nearest-K); bounds clamp at layout rectangle only; weighted centroid fallback biases to beacon cloud center | `BeaconPositionSolver.swift:34-81` | Far beacons with large relative error pull toward the centroid; with 3 near-collinear beacons geometry is poor (only reduces confidence) |
| D9 | Synthetic fixtures are circular and cleaner than reality, ranging at 2.9 Hz vs about 1 Hz real (see 5.3) | `SyntheticRecording.swift:79-93` | All published accuracy and "lag 0.53 m" numbers are not evidence for the field |
| D10 | Spec drift: `openspec/specs/mobile-positioning-navigation/spec.md` (lines 146-205, 231-236) still describes the deleted pipeline (state machine, iBeacon blend alpha 0.28 and 2.2 m accuracy jump, 1.0 s display filter, MapMatcher radii, 20 Hz prediction, 1.45 m/s speed cap) | compare spec text with `Nav/*` | Spec is not a valid source of truth until the pending delta is archived |
| D11 | Duplicate code trees and duplicate test helpers; stale README | section 2 | Maintenance risk; Engine copy can silently diverge |
| D12 | Shadow flag also reroutes `NavigationSession` to engine ticks while map marker stays on `BeaconManager` | `NavigationSession.swift:97-111` | With flag on, route progress and displayed marker come from two parallel pipelines with separate state |
| D13 | `nearestNode` tie resolved by randomized dictionary order; route start/target access cell may vary between runs for equidistant cases | `IndoorGraph.swift:107-124` | Non-deterministic route origin/target in symmetric cases (BASELINE notes deterministic A* only after node choice) |
| D14 | `BeaconManager` is a 2485-line `ObservableObject` mixing radio, layout loading, store detection, display heading, calibration; Combine + main-thread timers; two radio stacks with the flag | `BM` | Hard to test; only the extracted pipeline is tested |
| D15 | Tick processing, A* and tour planning run on the main thread | `BM:582-590`; `NAVIGATION_REVIEW.md` C.10 | Not measured on device [X] |
| D16 | No Linux/headless tooling for recordings other than the macOS-only `swift run compare-positioning` | `Package.swift` | See section 9 |

### Suspected only [S]
- S1: at 11 m distance clamp with n=2.8 the usable range assumes adequate RSSI floor; real iPhone RSSI below -90 dBm is noisy; the 11 m limit is unmeasured.
- S2: Warm-up measured from app launch means it is nearly always zero effective warm-up after a store change.
- S3: Position quality at aisle changes ("aisle change behaviour") is dominated by D2+D3: expect delayed teleport; cannot be quantified without real data.
- S4: CoreLocation ranging rate and latency on iOS 18.5 differ by device; the 15 s lag in D2 depends on it.

## 9. Linux / cloud testability (verified on macOS, Linux NOT executed)

### 9.1 Test runs (macOS arm64, Swift 6.2.4)

| Package | Command | Result |
| --- | --- | --- |
| IndooroKit | `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test` | `Executed 402 tests, with 2 tests skipped and 0 failures (0 unexpected) in 20.000 (20.029) seconds`, wall about 76 s incl. build; exit 0. Per target: Models 43, Navigation 144, Networking 104, Persistence 33, Positioning 52, Upsell 26 (from `swift test list`). The 2 skips are the real-recording field tests. |
| Root `IndooroNavigationCore` | `cd swift/indooro-EinkaeuferFinal && swift test` | `Executed 144 tests, with 0 failures (0 unexpected) in 4.034 (4.045) seconds`, wall 38 s; exit 0. Per target: IndooroNavigationCoreTests 103, IndooroPilotSupportTests 15, IndooroPositioningCompareTests 26. |

CI (`.github/workflows/ios.yaml:68-74`) runs both `swift test` invocations on macOS. No Linux job exists.

### 9.2 Non-Foundation imports per module (grep of `import`)

| Target (SwiftPM) | Imports besides Foundation / own modules | `#if` guards |
| --- | --- | --- |
| IndooroModels | `CoreGraphics` (1 file: `ShoppingModels.swift:2`, uses `CGPoint`) | none |
| IndooroNavigation | `simd` (11 files), `CoreGraphics` (5 files: `LayoutGraphSnapshot, NavigationReplay, IndoorGraph, PositioningPipeline, BeaconPositionSolver`) | none. `simd_*` calls used: `simd_length` 22x, `simd_length_squared` 7x, `simd_dot` 4x, `simd_normalize` 1x |
| IndooroNetworking | `OSLog` (`APIClient.swift:2`), OpenAPIRuntime + swift-openapi-generator plugin; `URLSession`/`URLSessionConfiguration` used in `APIClient`, `APIEnvironment` | none |
| IndooroPersistence | `os` (`LayoutCacheStore.swift`, `PersistenceLog.swift`) | none |
| IndooroPositioning | `simd` (5), `CoreLocation` (2), `CoreMotion` (1), `CoreBluetooth` (1): in `CoreLocationBeaconRadio`, `CoreLocationHeadingProvider`, `CoreMotionStepProvider` | those 3 files are wrapped in `#if os(iOS)`; rest depends on Navigation, Networking, Persistence, Models |
| IndooroUpsell | none (Foundation only) | none |
| IndooroTestSupport | depends on IndooroPositioning; Foundation; `.copy` resources | none |
| Tests (all) | `XCTest`, `simd` (Navigation, Positioning, Core tests) | none |
| Root `IndooroPilotSupport` | Foundation; `StudySessionStore.swift` imports `Combine` | none |
| Root `IndooroNavigationCore` | `os` (`AppLog.swift`), `simd` (`AnchorPayload`, `ArrivalSuggestionDetector`), `CoreGraphics` (`Engine/LayoutGraphSnapshot`), `CryptoKit` (`Compare/PositioningComparison.swift`) | none |
| `ComparePositioningCLI` | Foundation | none |

No `import SwiftUI`, `UIKit` or `Combine` in `Packages/IndooroKit/Sources` or `Positioning/` (grep). Combine appears only in the app (`NavigationSession`, `NavigationRecorder`, `BeaconManager`) and in `IndooroPilotSupport` (`StudySessionStore`). Tools versions: IndooroKit tools 6.0 (Nav target pinned to Swift 5 mode), root tools 5.10, platforms `iOS 18.5/macOS 14` and `macOS 14/iOS 17` (ignored on Linux).

### 9.3 Verdict

- **Compiles on Linux as is: none.** I did not run a Linux toolchain: Docker is installed on this Mac, but running it needs a pull of an official Swift image (about 1 GB), which I did not do without your approval.
- Plausible with the open-source toolchain, with the listed fixes:
  - `IndooroUpsell` (Foundation only): should compile and test as is. [S, plausible]
  - `IndooroModels`: replace `import CoreGraphics` by `import Foundation` (swift-corelibs-foundation provides `CGPoint`/`CGFloat`) or guard with `#if canImport(CoreGraphics)`. 1 line.
  - `IndooroNavigation` (the whole pipeline, solver, replay, session core, planner): blocked by `import simd` (no `simd` module on Linux; `SIMD2<Float>` itself is in the standard library) and `import CoreGraphics`. Needs a small `#if !canImport(simd)` shim for the four functions (`simd_length`, `simd_length_squared`, `simd_dot`, `simd_normalize`; about 20 lines) and `CoreGraphics` -> `Foundation`. Everything else is `Foundation`, `Dispatch`, `pow/atan2/cos`, `String(format:)`, which exist in swift-corelibs-foundation. Tests: XCTest + `simd` import (same shim), `Bundle.module` resources (works in SwiftPM on Linux). This is the pipeline the field data would be analysed with, so it is the high-value Linux target.
  - `IndooroPersistence`: `import os` (os.Logger) blocks; needs `#if canImport(os)` or swift-log.
  - `IndooroNetworking`: `OSLog` plus `URLSession` (needs `import FoundationNetworking` on Linux). OpenAPIRuntime and the generator plugin support Linux. Not needed for the navigation pipeline.
  - `IndooroPositioning`: its Apple frameworks are already inside `#if os(iOS)`, so only `simd` plus its dependencies Networking and Persistence block it. Not needed to run the pure replay if the replay stays in `IndooroNavigation`.
  - Root package: `CryptoKit` (use swift-crypto), `os` in `AppLog`, `Combine` in `StudySessionStore` block `IndooroNavigationCore`, `IndooroPilotSupport` and the `compare-positioning` CLI; the `Positioning/Engine` copy would disappear after the cleanup in section 2.
- Hard blockers to run the app itself in cloud: CoreLocation/CoreBluetooth/CoreMotion, SwiftUI/UIKit, simulator. Not testable without macOS runners. Replay/pipeline tests do not need them.
- Recommended approach for the program (suggestion): run a one-time Linux container experiment (`swift:6.x` image, build `IndooroNavigation` + `IndooroNavigationTests` with the two shims) to confirm; or keep CI on macOS runners (already in place).

## 10. Status classification per feature

Scale: 1 fully implemented and proven; 2 implemented but undertested; 3 partial; 4 spec only; 5 prototype; 6 planned; 7 defective/architecturally problematic; 8 superseded; 9 not needed. "Proven" means unit/replay tests plus field data; with zero field data nothing can reach 1 for accuracy-relevant features.

| Feature | Class | Rationale |
| --- | --- | --- |
| Beacon processing (ingest, matching, selection) | 7 | Works and has tests, but loose numeric fallback (D6), measured-power byte ignored (D7), no wrong-mapping detector beyond DEBUG `scan` lines |
| RSSI filter (trimmed mean + Kalman 0.02/4.0) | 2 (with 7 aspect for lag) | Unit-tested; parameters unvalidated; lag D2 |
| Distance estimation (path loss -72 dBm, n 2.8; ranging accuracy) | 3 | Both models implemented; no calibration, no per-beacon/per-device calibration, measured power unused. `PARAMETER_ANALYSIS.md`/lab exist outside iOS |
| Position solver (weighted centroid + damped Gauss-Newton + Huber) | 2 | Tested on synthetic data only; no outlier gating beyond Huber |
| Sticky / hold | 7 | Implicit unbounded freeze when < 3 beacons (D1); no explicit policy |
| Jump handling (gate + 3 confirmations) | 2 | Tests incl. 17 m jump and BASELINE tables; sawtooth/teleport behaviour known (D3); parameters provisional |
| Beacon selection | 3 | "All fresh beacons <= 11 m, >= 3", no nearest-K/geometry selection |
| Map matching / projection | 3 (with 7 aspect) | `WalkableProjector` deterministic and tested; nearest-edge only, no topology (D4); replaced the defective `MapMatcher` |
| Routing (grid graph, A*, tour planner) | 2 | Well tested (RoutingTests, TourPlannerTests, determinism); 4-neighbour 1 m grid, nearest-node tie issue (D13), no shelf access point (`accessAngle` unused) |
| Off-route | 2 | Single rule, replay scenario `wrongAisle`; thresholds provisional |
| Recorder | 2 | DEBUG-only, complete schema v2 + tests (`RecordingMetadataTests`, `FieldExportTests`); never used on real data in the repo |
| Replay | 2 | Deterministic, tested; no aisle metric; warm-up not modelled in `NavigationReplay` (modelled in Compare) |
| Shadow engine (`PositioningEngine`, `ShadowPositioning`) | 5 (also 8 by design) | Same maths in a new host; flag default off; its duplicate tree is superseded; not an independent algorithm |
| PDR / motion-aided | 5 | Flag off, replay-only, not wired live, synthetic evidence only |
| Confidence | 2 | Implemented, hysteresis 0.35/0.55 tested; weights unvalidated; not calibrated to error |
| Store detection | 3 | Legacy `BeaconManager` path live; new `StoreDetectionService` + `LayoutRepository` implemented and tested but not wired (3) |
| Compare tool (`compare-positioning`) | 2 | Works (26 tests), but compares identical maths (see summary 3) |
| Heading (compass/movement) | 2 | Display-only; no per-layout north offset |
| Ranging quality/arrival detection | 2 | `ArrivalSuggestionDetector` tested; dwell 5 s provisional |

## 11. Open questions

1. Which beacon hardware (iBKS?) and what real measured power and advertising interval? Needed for -72 dBm and n=2.8 (FACTS says unverified).
2. Real CoreLocation ranging rate on target devices (about 1 Hz assumed).
3. Is the Engine copy (`Positioning/Engine`) to be deleted now (README says yes after merge)? Who owns compare-positioning after that?
4. Should the shadow flag keep rerouting `NavigationSession` (D12), or only shadow-log?
5. What is the intended aisle-correctness acceptance metric (none in iOS; check whether `tools/beacon-lab` has one)?
6. Do spec deltas of `stabilize-ios-navigation-pipeline` replace the old requirements before archive (D10)?
7. Linux CI: is a Linux Swift job wanted (needs the two shims)? Decision pending.

## 12. Key files

- Pipeline: `Packages/IndooroKit/Sources/IndooroNavigation/{PositioningPipeline,BeaconMeasurementStore,BeaconPositionSolver,PoseFusionService,WalkableProjector,KalmanFilter,StabilizedNavigationConfig,NavigationSessionCore,IndoorGraph,NavigationReplay,MotionTracker,TourPlanner}.swift`
- Live app: `indooroApp/Managers/BeaconManager.swift` (582-708, 922-1005, 1618-1664, 1975-2086, 2119-2240, 2242-2319, 2381-2395), `indooroApp/Utilities/NavigationSession.swift`, `indooroApp/Utilities/NavigationRecorder.swift`, `indooroApp/Managers/ShadowPositioning.swift`, `indooroApp/App/AppEnvironment.swift:41`
- Engine: `Packages/IndooroKit/Sources/IndooroPositioning/*`; duplicate `Positioning/Engine/*`; compare `Positioning/Compare/*`, `Positioning/CLI/main.swift`
- Tests/fixtures: `Packages/IndooroKit/Tests/IndooroNavigationTests/{NavigationReplayTests,SyntheticRecording,TestLayouts,RoutingTests,PoseEstimatorTests,MotionAidedTests}.swift`, `Tests/IndooroPositioningCompareTests`, `NavigationFixtures/{BASELINE.md,synthetic/}`
- Packages: `Package.swift`, `Packages/IndooroKit/Package.swift`
- Docs/specs: `docs/archive/NAVIGATION_REVIEW.md`, `openspec/specs/mobile-positioning-navigation/spec.md`, `openspec/changes/{stabilize-ios-navigation-pipeline,improve-positioning-with-motion}/design.md`
