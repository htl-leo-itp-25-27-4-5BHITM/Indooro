## Why

The queue idea for EP-39 reads "recalculate the route when the shopper leaves it or an aisle is marked blocked;
hysteresis against flapping". Verified state of the code (branch base `eng/integration`, directory
`swift/indooro-EinkaeuferFinal`):

- **Leaving the route is already rerouted.** `NavigationSessionCore.evaluateOffRoute`
  (`Packages/IndooroKit/Sources/IndooroNavigation/NavigationSessionCore.swift`) records evidence while the projected
  position is farther than `RouteStabilityConfig.offRouteDistanceMeters` (4.0 m) from the active route and
  confidence is not low, and after `offRouteHoldSeconds` (2.5 s) rebuilds only the route to the active stop
  (`rerouteCount`). `NavigationReplay` already reports `rerouteCount`, `reroutesPerMinute` and `offRouteDetectionDelays`.
  Requirement „Off-route rerouting is rate-limited“ (`openspec/changes/stabilize-ios-navigation-pipeline/specs/mobile-positioning-navigation/spec.md`)
  specifies this. This change does NOT re-implement it. Aisle-aware gating of that rule is EP-07
  (`use-aisle-confidence-in-navigation`) and is not touched.
- **No blocked aisle exists anywhere.** `grep -ri blocked` over `Packages/IndooroKit/Sources` and `indooroApp` finds only
  the shelf-footprint cells inside `IndoorGraphBuilder.fromLayout` (permanent, built once per layout). `LayoutElement`
  (`IndooroModels/LayoutData.swift`) has no closed/blocked field, `IndoorGraph` is immutable after construction and
  `NavigationSessionCore` only rebuilds on `layoutChanged`. A route that runs through a cart jam, a wet floor or a
  pallet delivery therefore cannot be re-planned around it.
- **The existing rule has no flapping protection beyond the hold time.** The same threshold (4.0 m) starts and ends
  the evidence, and the stabilize change deliberately removed every cooldown („No other gate (cooldown, minimum
  movement, …) SHALL decide about rerouting“) until replay data justifies one. There is no replay metric that says
  whether reroutes alternate (a „flap“), so that decision has no data today. `docs/engineering/ARCHITECTURE-DECISIONS.md`
  AD-3 requires named, provisional thresholds with a tuning procedure instead of silent constants.

The honest gap is therefore: (1) a way to tell the session that an area is temporarily not walkable and to re-plan
around it, with hysteresis so a flickering flag does not make the route jump; (2) measurable, default-off flap
protection for the deviation rule plus a metric that shows whether it is needed.

## What Changes

- New pure input `NavigationBlockedRegion` (id, set of 1 m grid cells) and `NavigationSessionCore.blockedRegionsChanged(_:at:)`.
  The session keeps the permanent graph and a derived graph with the blocked cells removed
  (`IndoorGraph.removingCells(_:)`, deterministic). Where the regions come from (staff, shopper report, backend) is
  not decided here.
- Debounce with asymmetric hysteresis: a changed region set is applied only after it stayed unchanged for
  `blockedApplySeconds` (blocking) or `blockedClearSeconds` (clearing); a flag that toggles back before that time has no effect.
- Blocked reroute: when an applied blocked set intersects the remaining route, the route to the active stop is rebuilt
  once on the derived graph. Plan and active stop never change (existing invariant). Clearing a region never triggers a
  reroute (the current route is still valid); it only changes the graph used by the next build.
- Blocked target: when no route exists on the derived graph but one existed on the permanent graph, the session keeps
  the stop, publishes `routeBlockedStopID` and rebuilds automatically once the block clears. It never skips a stop.
- Flap protection for the deviation rule, default OFF so the stabilized behaviour and all baselines stay identical:
  `rerouteCooldownSeconds` (no new off-route evidence for this long after a reroute) and `offRouteExitMarginMeters`
  (evidence ends only below `offRouteDistance - margin`). Both are named provisional constants.
- Replay: new metrics `blockedReroutes`, `rerouteFlaps` (deviation reroute within `rerouteFlapWindowSeconds` of the
  previous reroute to the same stop), `blockedRouteSeconds`; a replay option `blockedSchedule` (time, regions) for
  tests. The recording format (`indooro-recording/2`, AD-5) is NOT changed.
- App glue: `NavigationSession` (`indooroApp/Utilities/NavigationSession.swift`) forwards regions and publishes
  `blockedRerouteCount` and `routeBlockedStopID`; two German status strings (UI tagged macOS/Xcode).

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `mobile-positioning-navigation`: modified `Off-route rerouting is rate-limited` (two optional re-arm gates, default
  off; the sentence „No other gate … SHALL decide“ gets the named exceptions); added requirements for blocked
  regions, debounce, blocked target, reroute parameters with defaults, and replay metrics.

## Impact

- Swift (lane `swift`): `Packages/IndooroKit/Sources/IndooroNavigation/NavigationSessionCore.swift`,
  `StabilizedNavigationConfig.swift` (new `BlockedRouteConfig`, two fields in `RouteStabilityConfig`),
  `NavigationReplay.swift` (metrics, `blockedSchedule`), new `NavigationBlockedRegion.swift` and
  `IndoorGraph+Blocking.swift`, `indooroApp/Utilities/NavigationSession.swift` (glue, published fields), tests in
  `Packages/IndooroKit/Tests/IndooroNavigationTests/` (new `IndoorGraphBlockingTests.swift`, `BlockedRouteTests.swift`,
  `RerouteHysteresisTests.swift`, replay test additions), `NavigationFixtures/BASELINE.md`.
- No backend, API, layout JSON, migration, recording format or contract change.
- Dependencies by id: `use-aisle-confidence-in-navigation` (EP-07; hard: it rewrites the same requirement and the same
  functions in `NavigationSessionCore`, this change builds on its text and its `tickUpdated` overload).
  Soft: `define-spatial-store-model` (EP-02, merged: its aisle segments are how a later caller turns „aisle 4 blocked“
  into cells), `fix-positioning-pipeline-defects` (EP-04). Archive order: `stabilize-ios-navigation-pipeline`, EP-07,
  then this change.
- Shared files that can conflict: `NavigationSessionCore.swift`, `StabilizedNavigationConfig.swift`,
  `NavigationReplay.swift`, `NavigationSession.swift` (EP-04, EP-05, EP-07, EP-31 to EP-36, EP-40).
- Cloud class 2: core, graph, replay and tests run on Linux after EP-01; the SwiftUI status strings, VoiceOver and a
  walk with a staged blocked aisle need macOS/Xcode and an iPhone.
- NOT in this change: where blocked regions come from (no admin screen, no API, no shopper button), mapping an
  aisle id to cells (caller, using EP-02 aisle labels), any change to the deviation thresholds' defaults (4.0 m,
  2.5 s), the aisle-evidence rule (EP-07), route order or tour planning (EP-38), turn instructions (EP-40), arrival
  detection, Android.
