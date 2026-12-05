## 0. Preconditions

- [ ] 0.1 Check that `use-aisle-confidence-in-navigation` (EP-07) is merged and archived. It rewrites requirement „Off-route rerouting is rate-limited“ and the `tickUpdated` signature in `NavigationSessionCore.swift`. If it is not merged, stop: the MODIFIED header of this change copies its text and `openspec validate --strict` of the archive step fails otherwise.
- [ ] 0.2 Re-read `NavigationSessionCore.swift`, `StabilizedNavigationConfig.swift`, `IndoorGraph.swift` (init, `nearestNode`, `shortestRoute`) and `NavigationReplay.swift` on the current branch; note changed names in the design. Confirm no other swift-lane change is in progress (lane `swift`).
- [ ] 0.3 Run `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test --filter IndooroNavigationTests` and record the green baseline. Run the replay tests and store all `ReplayMetrics` of the committed recordings as the reference for 5.5.

## 1. Graph without blocked cells

- [ ] 1.1 Test first: `Packages/IndooroKit/Tests/IndooroNavigationTests/IndoorGraphBlockingTests.swift` with an open 10 x 10 grid: removing cells drops exactly the nodes whose floor(x), floor(y) are in the set and their edges; removing the empty set returns an equal graph; two builds with the same set give identical routes (determinism, repeat 20 times); a wall of blocked cells makes `shortestRoute` return nil.
- [ ] 1.2 Add `NavigationBlockedCell` and `NavigationBlockedRegion` in new file `Packages/IndooroKit/Sources/IndooroNavigation/NavigationBlockedRegion.swift` (design D1).
- [ ] 1.3 Add `IndoorGraph.removingCells(_:)` in new file `Packages/IndooroKit/Sources/IndooroNavigation/IndoorGraph+Blocking.swift`: sort nodes and edges by id before `IndoorGraph.init` (design D2).
- [ ] 1.4 Run `swift test --filter IndoorGraphBlockingTests`; green.

## 2. Configuration

- [ ] 2.1 Test first: `RerouteHysteresisTests.testDefaultsAreDocumented` asserts the five defaults of the requirement „Reroute parameters have documented defaults“.
- [ ] 2.2 Add `BlockedRouteConfig` (`blockedApplySeconds`, `blockedClearSeconds`, `rerouteFlapWindowSeconds`) to `StabilizedNavigationConfig.swift` as `public var blocked` and the fields `rerouteCooldownSeconds`, `offRouteExitMarginMeters` to `RouteStabilityConfig`, each with a `// provisional` comment and the defaults 3.0, 10.0, 20.0, 0.0, 0.0.

## 3. Session core: blocked regions

- [ ] 3.1 Tests first in `BlockedRouteTests.swift` (open 40 x 30 graph plus a two-aisle fixture built with `IndoorGraphBuilder.fromLayout`, `Clock` helper as in `NavigationSessionTests.swift`): scenarios „Aisle blocked on the route“, „Blocked cells away from the route“, „Low confidence does not delay a blocked reroute“, „No regions given“, „Layout change discards regions“, „Flicker“, „Clear is slower than block“, „Clearing keeps the current route“, „Only access blocked“, „Block clears“, „No route even without the block“. Assert `rerouteCount`, `blockedRerouteCount`, `routeBuildCount`, `activeStopID`, `plan`, `routeBlockedStopID`, `stopChangeWithoutEventCount == 0`.
- [ ] 3.2 In `NavigationSessionCore.swift` add `baseGraph`, `appliedRegions`, `pendingRegions`, `pendingSince`, `blockedRerouteCount`, `routeBlockedStopID`, `blockedRegionIDs` and `blockedRegionsChanged(_:at:)`; apply pending sets at the start of `blockedRegionsChanged`, `tickUpdated`, `positionUpdated` (`confidenceUpdated` has no time argument) using the injected time (design D3).
- [ ] 3.3 Implement the blocked reroute (design D4: remaining-route cell test sampled every 0.5 m, `beginRoute()`, counters) and the blocked target (design D5). `layoutChanged` sets `baseGraph`, clears regions and pending state.
- [ ] 3.4 Run `swift test --filter BlockedRouteTests` and `--filter NavigationSessionTests`; all green.

## 4. Session core: flap gates for the deviation rule

- [ ] 4.1 Tests first in `RerouteHysteresisTests.swift`: „Cooldown suppresses a second reroute“, „Exit margin keeps the evidence alive“, and a test that with defaults 0.0 the existing tests `testShortDetourOfTwoSecondsCausesNoReroute` and `testWrongAisleForTwoAndAHalfSecondsCausesExactlyOneRerouteToSameStop` behave unchanged.
- [ ] 4.2 In `evaluateOffRoute` add `lastRerouteAt`, the cooldown gate and the exit margin (design D6). With both at 0.0 the code path must produce identical state to before.
- [ ] 4.3 Run `swift test --filter RerouteHysteresisTests`; green.

## 5. Replay metrics

- [ ] 5.1 Tests first in `NavigationReplayTests.swift`: „Flap counted“ (synthetic walk with two reroutes 11 s apart), „Recording without blocked data“, and a blocked-schedule replay with `blockedReroutes == 1` and `blockedRouteSeconds` equal to the scheduled time.
- [ ] 5.2 Add `blockedReroutes`, `rerouteFlaps`, `blockedRouteSeconds` to `ReplayMetrics` (include in `==`) and the optional internal `blockedSchedule` parameter to `NavigationReplay.run` (design D7). Do not touch `NavigationRecordLine` or `NavigationEventKind` (AD-5).
- [ ] 5.3 Update `ReplayToleranceTests.swift` only where it enumerates metric fields.
- [ ] 5.4 Replay all committed recordings and fixtures with default config; record `rerouteFlaps` per recording in `NavigationFixtures/BASELINE.md` under a new heading „Reroute flaps (EP-39)“ with date and revision. Label values `simulated` or `measured` as the recording origin says; no value is claimed as a team measurement.
- [ ] 5.5 Compare all pre-existing metrics with the reference of 0.3; they must be equal.

## 6. App glue

- [ ] 6.1 In `indooroApp/Utilities/NavigationSession.swift` add `func setBlockedRegions(_:)` forwarding to the core with the sample timestamp clock, published `blockedRerouteCount` and `routeBlockedStopID` in `publish()`; no producer is wired. (Lokal: macOS/Xcode)
- [ ] 6.2 Show „Kein Weg zum Ziel - Gang gesperrt“ and „Gang gesperrt - Route neu berechnet“ (5 s) in the existing status area of `indooroApp/Views/Main/StoreMapPage.swift`; VoiceOver announces both. (Lokal: macOS/Xcode)
- [ ] 6.3 `xcodebuild test` for `MCindooroAppTests` with a unit test of `setBlockedRegions` publishing. (Lokal: macOS/Xcode)
- [ ] 6.4 Walk in a store or the demo layout with one aisle reported blocked through a debug input: one reroute, no route flapping, notice visible. (Gerät: iPhone + Beacons)
- [ ] 6.5 Decide the open questions 1 to 5 of design.md and the flap gate defaults after reading 5.4. (Mensch: Team)

## 7. Final verification

- [ ] 7.1 `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test` all green on Linux.
- [ ] 7.2 `npx -y @fission-ai/openspec@1.3.1 validate add-reroute-on-deviation --strict` passes.
- [ ] 7.3 Check that no file outside the list in proposal.md „Impact“ changed (`git diff --stat`), and that `docs/engineering/backlog.yaml` status of EP-39 is updated in the PR that merges the implementation.
