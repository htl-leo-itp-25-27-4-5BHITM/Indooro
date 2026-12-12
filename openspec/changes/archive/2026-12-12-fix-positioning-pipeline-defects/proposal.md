## Why

Audit 01 (`docs/engineering/audit/01-ios-positioning.md`, section 8) confirmed defects of the current iOS positioning pipeline by code reading and test runs. The active change `stabilize-ios-navigation-pipeline` (85/93 tasks, only field tasks open) already fixes the structural problems (session owner, one measurement source per beacon, tick-only solving, estimator with jump gate, history-free projection, deterministic turn-averse A*, single off-route rule, recorder and replay). It deliberately keeps the Kalman constants, the numeric identity fallback and the constant default TX power. The defects below are NOT covered by it and are still present on `main` (`61a3ab4d`):

- **D1 frozen marker.** With fewer than three fresh beacons `PositioningPipeline.solve` returns `projectedPoint == nil`; `BeaconManager.publish` (`indooroApp/Managers/BeaconManager.swift`, around line 704) only writes `userPosition` when a projection exists, so the Blue Dot stays at the last point indefinitely. Only `isPositionTrusted` changes. The estimator also keeps its stale estimate, so the first solution after a long gap is smoothed from the old point.
- **D6 loose identity fallback.** `BeaconManager.matchingBeaconName(for:)` (duplicated in `Packages/IndooroKit/Sources/IndooroPositioning/BeaconCatalog.swift` `rangingName(for:)`) attributes a ranged beacon of ANY UUID to a layout beacon whose name ends with an integer equal to its minor or major. Store detection ranges whole foreign UUIDs, so a foreign beacon with minor 3 is treated as `Indooro3`. The name path (`didDiscover`, `local name contains "Indooro"`) also accepts a frame that carries an unmatched foreign iBeacon identity.
- **D7 unused measured power.** The iBeacon frame carries a signed measured-power byte (index 24 of the manufacturer data). `IBeaconAdvertisement.identity` and `DetectedStoreBeacon.init(manufacturerData:)` read bytes 0..23 only. The RSSI path uses `CBAdvertisementDataTxPowerLevelKey` (normally absent) or the constant −72 dBm. A beacon calibrated at −59 dBm at 1 m is read 2.9 times too close (audit 01, D7).
- **D2 filter time constant.** The per-beacon Kalman filter (process 0.02, measurement 4.0) has a steady-state gain of 0.068 per update (audit 01, section 1.5): about 5 s lag on RSSI ticks and about 15 s on 1 Hz ranging callbacks, depending on the update rate instead of on time.
- **D9 circular fixtures.** `SyntheticRecording` generates RSSI with exactly the solver's constants (−72 dBm, exponent 2.8), ranging callbacks every tick (2.9 Hz instead of about 1 Hz), sigma 0.3 m, no bias or per-beacon offset. All published lag numbers are regression values, not evidence.
- **D13 access cell.** Routes end at whichever free cell is nearest to the shelf centre; `LayoutElement.accessAngle` is decoded and never used. `IndoorGraph.nearestNode` breaks ties by randomised dictionary order (the tie-break itself is owned by `port-navigation-core-to-linux`, EP-01).
- **D10 stale permanent spec.** `openspec/specs/mobile-positioning-navigation/spec.md` still describes the deleted pipeline in requirements that `stabilize-ios-navigation-pipeline` does not touch (`Blue Dot requires enough fresh beacon data`, `Layout beacons are matched by identity with numeric fallback`, `Routes recalculate when the user leaves the path` mentions a cooldown, `Positioning quality targets are explicit` promises about one metre).

## What Changes

- Position ages out: `PositioningTick` gets `display: PositionDisplay` (`live`, `lastKnown(age)`, `unknown`). After `positionHoldSeconds` without a solution the display is `unknown`, the estimator and solver seed are reset, `BeaconManager` clears `userPosition`, and the map shows „Position unbekannt“. Replay metrics `maxLastKnownSeconds` and `unknownSeconds` are added.
- Identity fallback is restricted to layout beacons whose UUID equals the ranged UUID; unmatched identities are counted and listed in the debug status; the name path never overrides an unmatched iBeacon identity. One implementation in `BeaconCatalog` replaces the duplicate in `BeaconManager`.
- Measured power: `IBeaconAdvertisement` parses byte 24; `LayoutElement` gets optional `measuredPowerDbm`; the per-beacon reference RSSI follows a documented precedence (layout/registry, advertisement byte, advertised TX level, `defaultTxPowerDBm`).
- Per-beacon filter becomes time-based: exponential filter with a time constant in seconds in the logarithmic domain (RSSI in dB, ranging accuracy as 10·log10 of metres). The legacy Kalman stays selectable for A/B replay until the first benchmark baseline exists.
- Test fixtures: `SyntheticRecording` generates with constants that differ from the solver's, ranging at 1 Hz, per-beacon offsets, and a test asserts the difference. Replay thresholds are re-measured and documented, not silently relaxed.
- Route destination uses the shelf access cell defined by `define-spatial-store-model` (EP-02), with `accessAngle` when present.
- The stale requirements listed above are modified in the permanent capability so it matches the pipeline after `stabilize-ios-navigation-pipeline`.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `mobile-positioning-navigation`: position age-out and explicit display state; identity matching restricted by UUID with unmatched report; measured-power parsing and reference-RSSI precedence; time-constant distance filter; non-circular synthetic fixtures; shelf access cell as route destination; corrected stale requirements (Blue Dot, identity fallback, route recalculation, quality targets, parameter defaults, RSSI and ranging filter text).

## Impact

- Swift (`swift/indooro-EinkaeuferFinal`): `Packages/IndooroKit/Sources/IndooroNavigation/{PositioningPipeline,BeaconMeasurementStore,KalmanFilter,StabilizedNavigationConfig,NavigationReplay,IndoorGraph}.swift`, `IndooroPositioning/{BeaconCatalog,IBeaconAdvertisement,PositioningEngine}.swift`, `IndooroModels/LayoutData.swift`, `indooroApp/Managers/BeaconManager.swift`, `indooroApp/Views/Main/StoreMapPage.swift` (banner text only), tests in `Packages/IndooroKit/Tests/IndooroNavigationTests` and `IndooroPositioningTests`, `NavigationFixtures/BASELINE.md`.
- Backend and OpenAPI: none. The layout key `measuredPowerDbm` is optional and decoded only; its server side is owned by `unify-beacon-registry-identity` (EP-14).
- Dependencies by id: `stabilize-ios-navigation-pipeline` must be merged and its delta archived before this change is archived (the MODIFIED requirements below are based on its text). `port-navigation-core-to-linux` (EP-01) for Linux test runs and the `nearestNode` tie-break. `define-spatial-store-model` (EP-02) for task group 8 only; groups 1 to 7 do not need it. `unify-beacon-registry-identity` (EP-14) is a soft dependency for the layout key name.
- Not in this change: the jump gate and EMA (owned by `stabilize-ios-navigation-pipeline`, replaced as a strategy by `add-grid-bayes-position-estimator`), projection semantics, outlier gating in the solver, removal of `Positioning/Engine` and the tie-break (EP-01), the comparison tool and its two stale requirements `Offline comparison of the current pipeline and the positioning engine` and `Pre-registered decision rule for the positioning engine` (owned by `add-positioning-strategy-interface`, EP-05).
- Shared files that can conflict: `BeaconManager.swift` and `StoreMapPage.swift` (also `stabilize-ios-navigation-pipeline`, `modernize-ios-client-architecture`, PR #226), `PositioningPipeline.swift` and `NavigationReplay.swift` (also EP-05, EP-07), `SyntheticRecording.swift` (duplicate removed by EP-01, merge after it or rebase), `LayoutData.swift` (EP-14).
- Cloud class 2: all logic and tests run on Linux once EP-01 is merged; `BeaconManager`/UI wiring and a device check need macOS/Xcode and an iPhone with beacons.
