## Context

Verified against the worktree (base `main` `61a3ab4d`). Paths are relative to `swift/indooro-EinkaeuferFinal/` unless they start with `openspec/` or `docs/`. `Nav` = `Packages/IndooroKit/Sources/IndooroNavigation`, `Pos` = `Packages/IndooroKit/Sources/IndooroPositioning`, `BM` = `indooroApp/Managers/BeaconManager.swift`.

### Relation to `stabilize-ios-navigation-pipeline` (active, 85/93)

| Audit defect | Owner | Status |
| --- | --- | --- |
| Session owns plan, stop, route; no re-planning on position updates (review C.1) | stabilize | done, in `Nav/NavigationSessionCore.swift` |
| One source per beacon, filter per (beacon, source), solve on tick only (C.7) | stabilize | done (`BeaconMeasurementStore.selection`, `solveTick`) |
| Estimator `PoseFusionService` EMA + jump gate (D3), projection `WalkableProjector` (D4) | stabilize | done; replaced as a strategy by EP-06, not changed here |
| Deterministic turn-averse A*, single off-route rule, low-confidence suspension | stabilize | done; aisle-aware off-route belongs to EP-07 |
| Recorder `indooro-recording/2`, replay `NavigationReplay` | stabilize | done; format `/3` is EP-03 |
| Kalman constants 0.02 / 4.0 kept "until calibrated" (D2) | stabilize keeps them | **this change D4** |
| Frozen position below three beacons (D1) | none | **this change D1** |
| Numeric identity fallback, name path (D6) | none (permanent requirement unchanged by stabilize) | **this change D2** |
| Measured-power byte ignored, constant −72 dBm (D7) | none | **this change D3** |
| Circular fixtures (D9) | stabilize created them | **this change D5** |
| `accessAngle` unused, `nearestNode` tie (D13) | none; tie-break code is EP-01 | **this change D6** (access cell), EP-01 (tie-break) |
| Stale requirements in the permanent spec (D10) | stabilize replaces 10 of them | **this change D7** replaces the remainder that stabilize does not touch |
| D5 source switching with different distance models, D8 no outlier gating | none | not here: structural, solved by the RSSI-domain likelihood of EP-06 |

Stabilize's task list ends with field tasks (12.1 to 12.5, 13.6) and archiving (14.1, 14.2). Its `design.md` Open Questions say the Kalman values stay provisional. This change does not edit any file of stabilize.

### Current code facts

- `Nav/PositioningPipeline.swift`: `tick(beaconNames:samples:at:)` returns `PositioningTick{timestamp, solvedPoint, confidence, wasHeld, projectedPoint}`; `solve(measurements:timestamp:)` returns a tick with `projectedPoint == nil` when `solver.solve` returns nil (fewer than `minBeaconCountForSolution` = 3 measurements). `estimator` (`PoseFusionService`) keeps its estimate; `reset(to:)` exists (`Nav/PoseFusionService.swift:37`). `clearSolverSeed()` exists.
- `BM:publish` (about line 666-708) ends with `if let projectedPoint = tick.projectedPoint { publishUserPosition(...) }`; no else branch. `userPosition` is `CGPoint?` (`BM:187`). The unit test target cannot reach `BeaconManager`; `PositioningEngine` (`Pos/PositioningEngine.swift:280-310`) maps a missing projection to status `.searching` and `displayedPoint: nil`.
- `Nav/KalmanFilter.swift`: fixed-gain scalar Kalman, created as `KalmanFilter(processNoise: 0.02, measurementNoise: 4.0)` in `BeaconMeasurementStore.syncBeacons` for each (beacon, source). `recordRSSI(beaconName:rawDistance:rssi:quality:timestamp:)` and `recordRanging(beaconName:accuracy:rssi:quality:timestamp:)` apply it to a distance in metres.
- `Nav/PositioningPipeline.swift` `processRSSIWindow`: `txPower = samples.txPower[name] ?? config.beacon.defaultTxPowerDBm`; `rssiDistance(rssi:txPower:config:)` clamps to 0.35 to 11 m.
- `Pos/IBeaconAdvertisement.swift` and the private `DetectedStoreBeacon.init(manufacturerData:)` in `BM` (around line 2440) both require `bytes.count >= 25` and read 0..23; byte 24 is never read.
- `LayoutElement` (`Packages/IndooroKit/Sources/IndooroModels/LayoutData.swift`) has `beaconId, beaconUUID, beaconMajor, beaconMinor, accessAngle` and no power field. The demo layout `IndooroTestSupport/Resources/store-layout-current.json` has three beacons with three different UUIDs (`...1c15`, `...1c13`, `...1c12`), one of them without major/minor: there is no single "project UUID", so the identity rule below is per beacon.
- Next free Flyway number is irrelevant here (no backend change).

## Goals / Non-Goals

**Goals**
- One requirement and one regression test per defect D1, D2, D6, D7, D9, D13, plus the residual stale spec text (D10). Each fix is separately mergeable (task groups 2 to 8) and has a switch or a pure-function seam.
- No hidden behaviour change of the baseline strategy except where stated, and every numeric change measured with replay and recorded in `NavigationFixtures/BASELINE.md`.

**Non-Goals**
- No new estimator, no change of jump gate, EMA, projection or solver (EP-06, stabilize).
- No `nearestNode` tie-break code, no deletion of `Positioning/Engine` (EP-01).
- No claim about real-world accuracy: all fixtures are synthetic or simulated; field thresholds stay provisional (AD-1: no metre target is promised).

## Decisions

### D1 Position ages out to an explicit state (D1)

New public type in `Nav/PositioningPipeline.swift`:

```swift
public enum PositionDisplay: Equatable, Sendable {
    case live(SIMD2<Float>)                       // projected point of this tick
    case lastKnown(SIMD2<Float>, ageSeconds: TimeInterval)  // no solution, within hold time
    case unknown                                  // no solution for longer than the hold time, or never had one
}
```

`PositioningTick` gets `public let display: PositionDisplay`; existing fields are unchanged (`projectedPoint` stays nil without solution, so `NavigationSessionCore.tickUpdated` and replay metrics behave as before). `BeaconPositioningConfig` gets `positionHoldSeconds: TimeInterval = 6.0 // provisional`. Rationale for the default: it must be clearly larger than `staleMeasurementSeconds` (2.0 s) so a short dropout does not flip the state, and short enough that the dot does not outlive a walk through an aisle (about 8 m at 1.3 m/s). It is unmeasured; the replay metric below is how it will be judged.

Pipeline state: `lastLiveAt: TimeInterval?` and `lastLivePoint`. Tick rules:
1. Solution and projection exist: `display = .live(projected)`, remember point and time.
2. No solution: `age = timestamp - lastLiveAt`. If `lastLiveAt != nil && age <= positionHoldSeconds` then `.lastKnown(lastLivePoint, age)`; otherwise `.unknown`.
3. On the first tick that returns `.unknown` after a `.lastKnown`/`.live` (edge, executed once): `estimator.reset(to: nil)`, `clearSolverSeed()`. Effect: the first new solution is accepted without jump-gate hold and without smoothing from the stale estimate (`PoseFusionService.update` takes the `estimate == nil` branch).
4. `reset`/`clearMeasurements` paths (calibration, layout change, mode switch) clear `lastLiveAt`.

Hosts: `BeaconManager.publish` sets `userPosition` from `.live`/`.lastKnown` and, for `.unknown`, sets BOTH `userPosition` and `rawUserPosition` to `nil` (`MapView.swift:34` draws `userPosition ?? rawUserPosition`, so clearing only `userPosition` would leave the stale raw point on the map); `isTrusted` is false for `.lastKnown` and `.unknown`; the status text for `.unknown` is „Position unbekannt - Standort setzen oder QR-Code scannen“ (shown in the existing `untrustedPositionBanner`, `StoreMapPage.swift:774`). `PositioningEngine` maps `.unknown` to status `.searching` with `displayedPoint: nil` (as today) and `.lastKnown` to `.searching` with the last point as `displayedPoint`. A manual calibration or QR anchor sets the position as today and is not affected (`manualPositionHolds`).

Replay (`Nav/NavigationReplay.swift`): `ReplayMetrics` gets `unknownSeconds` (sum of tick intervals with `.unknown`) and `maxLastKnownSeconds` (longest consecutive `.lastKnown` run); both are deterministic and part of `==`. `ReplayTick` gets `display`.

Alternative rejected: clear the position immediately when fewer than three beacons are fresh. Short dropouts (35 % dropout scenario) would make the dot flicker; the audit's complaint is the unbounded freeze, not the first seconds.

### D2 Identity matching (D6)

Single implementation in `Pos/BeaconCatalog.swift`; `BeaconManager.matchingBeaconName(for:)` and `matchingBeaconName(uuid:major:minor:)` call `BeaconCatalog(beacons: beacons)` (public init exists). New API:

```swift
public enum BeaconMatch: Equatable, Sendable { case exact(String), fallback(String), unmatched }
public func match(_ identity: BeaconIdentity) -> BeaconMatch
```

Rules, in order:
1. Exact: UUID, major and minor equal (as today).
2. Fallback only among layout beacons with `beaconUUID == identity.uuid` (a layout beacon without UUID is never a fallback candidate): trailing integer equals both major and minor; else equals minor; else equals major (as today, within the restricted set).
3. Otherwise `.unmatched`.

`rangingName(for:)` and `explicitName(for:)` stay as thin wrappers (`fallback`/`exact` → name) so existing tests keep compiling. Unmatched identities: `BeaconManager` keeps `unmatchedBeaconCounts: [BeaconIdentityKey: Int]` and writes the five most frequent into the existing debug log line (`appendDebugLog`); DEBUG recordings keep the `scan` line (`NavigationRecorder.recordUnmatchedBeacon`). Fallback matches also write one debug log line per identity so a wrong registration is visible. No new Release-visible UI.

Name path (`BM:2306-2316`, `PositioningEngine.swift:221`): the "name contains Indooro" sample is recorded only when the frame has NO iBeacon manufacturer identity. A frame with an unmatched iBeacon identity returns before the name path. Required as a pure helper `BeaconCatalog.acceptsNamePath(identity: BeaconIdentity?) -> Bool` so it is testable.

### D3 Measured power and reference RSSI (D7)

- `IBeaconAdvertisement.parse(_ data: Data) -> (identity: BeaconIdentity, measuredPowerDBm: Int?)?`: byte 24 as `Int8`; valid range −100...−20 dBm (`measuredPowerValidRange`, provisional: covers vendor values from the iBKS105 datasheet table, −57 to −92 dBm at 1 m; 0 and positive values are not valid RSSI references). `identity(fromManufacturerData:)` stays and calls `parse`. `DetectedStoreBeacon` in `BM` is replaced by the shared parser.
- `LayoutElement` gets `measuredPowerDbm: Int?` decoded from the optional key `measuredPowerDbm` (absent in all current layouts and fixtures; decoding stays tolerant). `BeaconCatalog`/`IndooroBeacon` carry `referenceRSSIDBm: Double?`.
- Precedence for the reference RSSI `txPower` in `rssiDistance` (one function `BeaconCatalog.referenceRSSI(for:advertisedMeasuredPower:advertisedTxLevel:default:)`, pure):
  1. layout/registry value (`measuredPowerDbm`),
  2. measured-power byte of a received frame of that beacon (latest valid),
  3. `CBAdvertisementDataTxPowerLevelKey` value as today (kept; its semantics (transmit level, not RSSI at 1 m) is doubtful, see Open Questions),
  4. `defaultTxPowerDBm` (−72, unchanged, unmeasured).
- `RSSISampleBuffer` already keeps a `txPower` per beacon; it is filled with the result of 2 or 3. The layout value is applied in `PositioningPipeline.processRSSIWindow` via a `referenceRSSI: [String: Double]` dictionary given at `syncBeacons` time.
- Ranging path (CoreLocation `accuracy`): unchanged; Apple converts with the frame's own measured power. The reference RSSI is exposed for the grid Bayes strategy (EP-06), which uses RSSI directly.

### D4 Time-based per-beacon filter (D2)

New `Nav/TimeConstantFilter.swift` (pure, no Foundation beyond `exp`):

```
state s, last time t0 (nil when not initialised)
update(z, t): if nil -> s = z
              else   dt = clamp(t - t0, 0, staleMeasurementSeconds); K = 1 - exp(-dt / tau); s += K (z - s)
              t0 = t; return s
reset(): nil
```

Domain: RSSI path filters the window-mean RSSI in dB, then converts the filtered value with `rssiDistance`. Ranging path filters `z = 10 log10(accuracyClamped)` and returns `10^(s/10)` metres. Filtering in the logarithmic domain makes a constant relative distance error a constant dB error (log-normal shadowing is additive in dB), and removes the dependence of the lag on callback rate: the time constant is `tau = BeaconPositioningConfig.distanceFilterTimeConstantSeconds = 2.0 // provisional`. Arithmetic (not a measurement): for a step input the filter reaches 63 % after 2.0 s and 95 % after 6.0 s regardless of the update rate; with 1 Hz samples of 4 dB standard deviation, `K = 0.39` and the stationary output deviation is `4 · sqrt(K / (2 − K)) ≈ 1.96 dB`. Compared with the legacy filter: step response about 15 s at 1 Hz ranging, about 5 s at 0.35 s ticks (audit 01, section 1.5).

`BeaconPositioningConfig.filterKind: BeaconFilterKind = .timeConstant` with the legacy `.kalman` kept so the replay/benchmark can quantify the change. The legacy case and `KalmanFilter` are deleted by a later change once the first benchmark baseline (EP-09) contains both. The `ranging` quality formula, clamps (0.35 to 11 m), stale handling (`reset()` on expiry) and the "one source per beacon" rule are unchanged. `syncBeacons` creates the filter per (beacon, source) as before; `expireStaleMeasurements` resets it.

### D5 Non-circular synthetic fixtures (D9)

`Tests/IndooroNavigationTests/SyntheticRecording.swift` (and its duplicate under root `Tests/` until EP-01 deletes it) gets a `SignalTruth` value with constants that are NOT the solver's defaults: reference RSSI −65 dBm at 1 m, exponent 2.3, per-beacon offset drawn from N(0, 1.5 dB) (fixed seed), fast fading N(0, 3.5 dB) per packet, packets every 0.5 s, packet loss 10 %, sensitivity −95 dBm, ranging aggregated once per second (mean of the packets of the window, rounded), RSSI-only mode delivers the same packets. These numbers are the simulator defaults from `docs/engineering/research/beacon-signal/PARAMETERS.md` and are labelled assumptions. Apple's algorithm for the ranging `accuracy` is not public, therefore the generator uses `accuracy = 10^((-59 - rssi) / (10 · 2.0))` with a comment "illustrative, not Apple's algorithm". A guard test asserts `abs(truth.p1m - config.beacon.defaultTxPowerDBm) >= 5` and `truth.exponent != config.beacon.pathLossExponent`, so the circularity cannot return. Existing scenario tests in `NavigationReplayTests` keep their names; their thresholds are re-measured with the new generator, and every changed threshold is written next to the old one in `NavigationFixtures/BASELINE.md` ("fixtures now realistic, numbers are regression values, not field evidence"). A threshold is only loosened with an entry in that file; scenario intent (0 reroutes on route, 1 reroute in the wrong aisle) is not relaxed. The Python generator of EP-08 replaces this later; this is the minimal in-package fix.

### D6 Route destination uses the shelf access cell (D13)

Depends on `define-spatial-store-model` (EP-02), which defines the access cell per shelf (uses `accessAngle` when present, else nearest walkable cell to the long side). This change only consumes it: `IndoorGraph.shortestRoute(from:to:floor:turnPenalty:)` receives the access node for a shelf target (new `IndoorGraph.accessNode(forElementID:)` backed by the EP-02 derivation) and `ShoppingListManager`'s stop target stays the shelf centre for display. Stops whose shelf has no access cell are reported as unreachable through the existing `unreachableShelves` path. The `nearestNode` tie-break is not implemented here; a regression test (task 8.3) runs the same route request 20 times with differently ordered node insertion and asserts identical node pairs, and is skipped with a pointer to EP-01 until its tie-break is merged.

### D7 Permanent spec alignment (D10)

The delta modifies, in `mobile-positioning-navigation`, only requirements that `stabilize-ios-navigation-pipeline` does not touch (`Blue Dot requires enough fresh beacon data`, `Layout beacons are matched by identity with numeric fallback`, `Routes recalculate when the user leaves the path`, `Positioning quality targets are explicit`) and, based on stabilize's post-archive text, the three it modifies (`Positioning pipeline parameters have documented defaults`, `RSSI samples are windowed and filtered per beacon`, `iBeacon ranging measurements are stabilized`). Still stale after this change and owned elsewhere: the two comparison requirements (EP-05). The requirement `Positioning is smoothed and confidence-aware` is left as is; its optional sensor-fusion sentence is permissive ("may") and is covered by `improve-positioning-with-motion`. Merge the deltas in this order: archive `stabilize-ios-navigation-pipeline` first, verify the three permanent requirement blocks against the copied source text in that archived delta, then merge this delta. Stop and report any mismatch before proceeding.

## Risks / Trade-offs

- Time-constant filter changes baseline numbers; mitigated by keeping `.kalman` selectable and by measuring both in replay before changing defaults. Risk that τ = 2.0 s is too short for noisy RSSI (jitter up): the replay metric `projectedJumps` and stationary jitter in `stationary60s` decide; the value stays provisional.
- `positionHoldSeconds` 6 s is arbitrary; wrong choice shows as flicker (too short) or long freeze (too long). Judged by `unknownSeconds` / `maxLastKnownSeconds` on the 35 % dropout and blackout scenarios and later on real recordings.
- Fixtures with realistic noise may make existing replay thresholds fail. That is the point; thresholds are re-derived, documented, and never claimed as field accuracy.
- The mobile layout key `measuredPowerDbm` is shared with `unify-beacon-registry-identity`.
- Restricting the fallback by UUID can unmatch beacons that were deliberately registered with a different UUID than the layout says: they were wrong before; they are now visible in the unmatched list.

## Migration Plan

Each task group is a separate PR/commit and can be reverted alone. No persisted data changes; the new layout key is optional. Order: tests first (groups 1, 5), then D1 (2), D2 (3), D3 (4), D4 (6), docs/spec (7), D6 (8, after EP-02). Rollback: revert the group commit; `filterKind = .kalman` restores the old distance filter without a code revert. `positionHoldSeconds = .infinity` restores the old freeze behaviour in the pipeline (the host still maps `.lastKnown`).

## Test Strategy

- Linux cloud (after EP-01; before that on macOS CI): all pipeline tests in `Packages/IndooroKit/Tests/IndooroNavigationTests` and `IndooroPositioningTests`: `PositionAgeOutTests`, `BeaconIdentityMatchingTests`, `IBeaconMeasuredPowerTests`, `ReferenceRSSITests`, `TimeConstantFilterTests`, `SyntheticFixtureConstantsTests`, replay scenarios, `AccessCellRouteTests`. Command: `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test`.
- macOS/Xcode: `BeaconManager` wiring, banner text, `xcodebuild build`, root package `swift test`, UI test run in CI `ios.yaml`.
- Device (iPhone + beacons): walk with the debug recorder, check that the dot disappears after about 6 s without beacons and that a foreign beacon with a colliding minor is listed as unmatched.

## Definition of Done

- Every requirement in the delta has at least one automated test named in `tasks.md` and green; `swift test` green in both packages.
- `BASELINE.md` lists old and new values for every changed threshold and for `.kalman` versus `.timeConstant` on the replay scenarios.
- `npx -y @fission-ai/openspec@1.3.1 validate fix-positioning-pipeline-defects --strict` passes.
- The device check (task 9.4) is either done or explicitly listed as open in the PR; no field accuracy is claimed.

## Open Questions

- Is `CBAdvertisementDataTxPowerLevelKey` (transmit level) a valid substitute for the RSSI at 1 m? It is kept at precedence 3 to avoid a silent change; probably it should be dropped once beacons deliver the measured-power byte. Decision after the first real recording shows which of the sources are present.
- BLOCKER for group 8 only: the access-cell API of EP-02 (name and signature) must exist.
