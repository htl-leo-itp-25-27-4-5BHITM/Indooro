## Why

AD-3 (`docs/engineering/ARCHITECTURE-DECISIONS.md`): routing and UI must consume confidence and aisle state, because a confident wrong dot is the worst failure for trust and the single off-route rule reacts to lateral noise. Verified state of the code (base `main` `61a3ab4d`, `swift/indooro-EinkaeuferFinal`):

- `NavigationSessionCore.evaluateOffRoute` (`Packages/IndooroKit/Sources/IndooroNavigation/NavigationSessionCore.swift`) decides only by distance from the projected position to the route polyline (`offRouteDistanceMeters` 4.0 m) for `offRouteHoldSeconds` 2.5 s while `!isLowConfidence`. Aisles are 2 m wide in the demo layout (AD-1), so a lateral error of a few metres puts the projected point 4 m from the route although the customer is in the right aisle, and the rule can neither tell "right aisle, noisy" from "wrong aisle".
- Confidence has two levels with thresholds 0.35 / 0.55. The existing `UserLocationMarker.swift` draws a dashed uncertainty ring at low trust. The ring uses a 3 m radius when map scale is available.
- Navigation consumes only `NavigationSample{projectedPosition, confidence, timestamp, isTrusted}` (`indooroApp/Utilities/NavigationSession.swift:266`, `IndooroPositioning/SnapshotTickAdapter.swift`). The aisle posterior and spread that `add-grid-bayes-position-estimator` produces would have no consumer, and the trilateration strategy has no spread at all.
- The text fallback exists in the product already as `ShelfLocationDescriptor` (label, „<fach>. Boden von unten · Position <reihe>“; requirement „Shelf location is described in customer words“); a layout label such as „Gang 4 · links · Backwaren“ is part of the shelf label, there is no separate aisle name.

This change makes navigation use the estimator's outputs with explicit hysteresis, named configurable thresholds and a defined tuning procedure. It does not decide the values: they are provisional placeholders until benchmark and field data exist (AD-3, AD-1).

## What Changes

- New navigation input `NavigationEstimateQuality` (spread radius, confidence, aisle distribution) next to the existing tick; the existing call `tickUpdated(projected:confidence:at:trusted:)` stays and behaves exactly as today when no quality input is given.
- Position quality state machine in `NavigationSessionCore`: `unknown`, `degraded`, `tracking`, with enter/exit thresholds, a minimum dwell time and a manual-position rule; published to the app together with `haloRadiusMeters`.
- Aisle tracking with hysteresis and the off-route aisle condition use a default-off flag gated by benchmark calibration and real iPhone recordings for field use.
- Off-route rule extended by an aisle-evidence condition: reroute only when the posterior mass of the aisles along the route ahead is below a threshold in addition to the distance and hold rule; degraded or unknown state suspends evidence (generalising low confidence). Without an aisle distribution the rule is exactly today's.
- Map: extend the existing low-trust uncertainty ring. Precise dot only in `tracking`; in `degraded` a halo with the spread radius instead of the precise dot; `unknown` draws nothing; VoiceOver text for the halo. The tour panel shows the shelf description of the active stop prominently while degraded or unknown.
- Spread for the `trilateration` strategy is derived from the solver residual and geometry score (provisional mapping), so both strategies feed the same state machine. The residual supplies spread only. Trilateration has no posterior, so aisle-dependent behaviour is disabled.
- Replay metrics for the new behaviour (false reroutes, wrong-aisle detection delay, degraded seconds, quality toggles, aisle switches) and a threshold tuning script that reads replay output.
- All thresholds are named constants in `NavigationQualityConfig`, per strategy where scales differ, marked provisional, with a documented tuning rule.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `mobile-positioning-navigation`: modified `Off-route rerouting is rate-limited` and `Low confidence suspends rerouting` (both are defined by `stabilize-ios-navigation-pipeline`); added position quality state machine, estimate inputs for navigation, aisle switch hysteresis, aisle evidence for off-route, navigation quality parameters and tuning rule, replay metrics.
- `ios-store-map-experience`: modified `Untrusted positions are rendered as degraded` (defined by `fix-ios-contract-and-spec-drift`: fixed 3 m ring becomes spread-radius halo, precise dot only when tracking); added shelf-description fallback in degraded and unknown state.

## Impact

- Swift: `Nav/NavigationSessionCore.swift`, `Nav/StabilizedNavigationConfig.swift` (`NavigationQualityConfig`), new `Nav/PositionQuality.swift` and `Nav/AisleTracker.swift`, `Nav/NavigationReplay.swift` (metrics, quality input), `IndooroPositioning/SnapshotTickAdapter.swift` (carry spread and aisle distribution), `indooroApp/Utilities/NavigationSession.swift` (publish state), `indooroApp/Views/Main/{MapView,StoreMapPage,ShoppingFeatureViews}.swift` (banner and panel text), `indooroApp/Views/Components/UserLocationMarker.swift` (extend the existing ring), tests in `Packages/IndooroKit/Tests/IndooroNavigationTests`, `scripts/field/tune_quality_thresholds.py` with test.
- No backend, API or layout change. Aisle labels come from `spatial-store-model` (EP-02) as a lookup, no new stored data.
- Dependencies by id: `add-positioning-strategy-interface` (EP-05: `PositionEstimate` with spread, confidence, aisle id/probability, strategy id), `define-spatial-store-model` (EP-02: aisle labels per cell), `stabilize-ios-navigation-pipeline` (its delta defines the two modified navigation requirements; archive it first or move its field tasks), `fix-ios-contract-and-spec-drift` (defines the degraded-marker requirement that is modified here; merge and archive first), `fix-positioning-pipeline-defects` (EP-04: `PositionDisplay.unknown` and the hold time; soft). `add-grid-bayes-position-estimator` (EP-06) supplies the aisle posterior; this change also works with `trilateration` alone, so it does not wait for EP-06 to merge, but its value on real posteriors is only visible after EP-06.
- Out of scope: new estimator, route planning changes, arrival detection, aisle display names for customers, AR navigation, switching the default strategy, deciding the final threshold values.
- Shared files that can conflict: `NavigationSessionCore.swift`, `NavigationSession.swift`, `MapView.swift`, `StoreMapPage.swift` (also `stabilize-ios-navigation-pipeline`, `fix-ios-contract-and-spec-drift`, `modernize-ios-client-architecture`, EP-04, EP-05), `StabilizedNavigationConfig.swift` (EP-04, EP-06).
- Cloud class 3: core logic, replay and tuning script run on Linux after EP-01; SwiftUI rendering, accessibility and the device walk need macOS/Xcode and an iPhone.
