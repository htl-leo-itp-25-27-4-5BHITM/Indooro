## MODIFIED Requirements

### Requirement: Off-route rerouting is rate-limited
The iOS navigation session SHALL record off-route evidence only WHILE the position quality state is tracking, the projected position is farther than `offRouteDistance` from the active route polyline, and the aisle evidence condition holds (see „Off-route evidence requires aisle evidence“), SHALL clear the evidence as soon as any of these conditions stops holding, and WHEN the evidence has lasted `offRouteHold` SHALL rebuild only the route to the active stop from the projected position and clear the evidence. Two optional re-arm gates MAY apply and are disabled by default: WHEN `rerouteCooldownSeconds` is greater than 0 the session SHALL NOT start new evidence until that time has passed since the last route rebuild caused by this rule, and WHEN `offRouteExitMarginMeters` is greater than 0 the distance condition SHALL end an evidence run only once the distance is at most `offRouteDistance` minus the margin. Apart from these two gates and the blocked-region rules, no other gate (minimum movement, alternative-edge gain, or route replacement relevance) SHALL decide about rerouting. Rerouting SHALL NOT change the planned stop order or the active stop. A route whose start and destination resolve to the same graph node SHALL be treated as no route. WHEN no position quality input is available, the position quality state SHALL be treated as tracking whenever the confidence is not low, and the aisle evidence condition SHALL hold.

#### Scenario: Short detour
- **GIVEN** the customer is more than 4.0 m from the route for 2.0 seconds
- **WHEN** they return within 4.0 m of the route
- **THEN** no reroute is performed

#### Scenario: Wrong aisle
- **GIVEN** a tour with active stop „Backwaren“ and the customer walks into a parallel aisle
- **WHEN** the projected position stays more than 4.0 m from the route for 2.5 seconds with normal confidence and no aisle information is available
- **THEN** exactly one new route to „Backwaren“ is built from the projected position and the stop order is unchanged

#### Scenario: Lateral noise inside the route's aisle
- **GIVEN** the aisle flag is enabled and the route runs through aisle 3, the aisle posterior gives aisle 3 a probability of 0.8, and the projected position is 4.5 m from the route polyline for 10 seconds in state tracking
- **WHEN** the session evaluates the evidence
- **THEN** no reroute happens

#### Scenario: Wrong aisle with a posterior
- **GIVEN** the aisle flag is enabled, current aisle is 3, the route runs through aisle 3 and from t = 0 s the posterior gives aisle 5 a probability of 0.9 and the projected position is 6 m from the route, ticks every 0.5 s, state tracking
- **WHEN** the session processes the ticks
- **THEN** the current aisle becomes 5 at t = 2.0 s and exactly one reroute happens at t = 4.5 s

#### Scenario: Defaults are identical to the stabilized rule
- **GIVEN** `rerouteCooldownSeconds` is 0.0 and `offRouteExitMarginMeters` is 0.0
- **WHEN** every committed replay scenario is replayed
- **THEN** all `ReplayMetrics` fields that existed before this change are equal to the recorded reference

#### Scenario: Cooldown suppresses a second reroute
- **GIVEN** `rerouteCooldownSeconds` is 8.0 and a reroute was built at t = 0 s
- **WHEN** the projected position is more than 4.0 m from the new route from t = 1.0 s to t = 6.0 s and stays so
- **THEN** no evidence starts before t = 8.0 s and the next reroute happens at t = 10.5 s, not before

#### Scenario: Exit margin keeps the evidence alive
- **GIVEN** `offRouteExitMarginMeters` is 1.0 and the customer was 4.5 m from the route for 2.0 seconds
- **WHEN** the distance falls to 3.5 m for 0.5 seconds and the evidence has now lasted 2.5 seconds
- **THEN** one reroute happens, because 3.5 m is above 3.0 m

## ADDED Requirements

### Requirement: Blocked regions are re-planned around
The iOS navigation session SHALL accept a set of blocked regions, each a set of 1 m grid cells with a unique id, SHALL route on a graph without the cells of the applied regions, and WHEN an applied blocked set contains a cell of the remaining route polyline SHALL rebuild the route to the active stop exactly once from the usual origin (trusted position, else fallback origin, else wait for the first trusted position). The rebuild SHALL NOT change the plan or the active stop, SHALL NOT depend on the position quality state, and SHALL increment `blockedRerouteCount` and NOT `rerouteCount`. A change of the layout SHALL discard all regions and pending changes. A session that never receives regions SHALL behave exactly as before.

#### Scenario: Aisle blocked on the route
- **GIVEN** a tour on a layout with two parallel aisles, the route to the active stop runs through aisle A, and the customer is trusted at the aisle entrance
- **WHEN** the cells of aisle A are reported blocked and stay so for 3.0 seconds
- **THEN** exactly one new route through aisle B is built, `blockedRerouteCount` is 1, `rerouteCount` is unchanged and the active stop is unchanged

#### Scenario: Blocked cells away from the route
- **GIVEN** the blocked cells lie in an aisle the remaining route does not touch
- **WHEN** the set is applied
- **THEN** no route is built and `routeBuildCount` is unchanged

#### Scenario: Low confidence does not delay a blocked reroute
- **GIVEN** the session is in low confidence and the route runs through a region that becomes blocked
- **WHEN** the blocked set is applied
- **THEN** the route is rebuilt from the fallback origin or waits for the first trusted position, and the low-confidence status message stays

#### Scenario: No regions given
- **GIVEN** a session that never receives `blockedRegionsChanged`
- **WHEN** the committed replay scenarios run
- **THEN** all metrics are equal to the reference and `blockedRerouteCount` is 0

#### Scenario: Layout change discards regions
- **GIVEN** an applied blocked region and a pending change
- **WHEN** `layoutChanged` is called
- **THEN** the applied and pending sets are empty and the new graph has no removed cells

### Requirement: Blocked changes are debounced with asymmetric hysteresis
The session SHALL apply a changed blocked set only after it stayed unchanged for `blockedApplySeconds` (3.0) WHEN it adds cells, or `blockedClearSeconds` (10.0) WHEN it only removes cells. A set that returns to the applied set before that time SHALL have no effect. Clearing a region SHALL NOT rebuild a route that is still valid; the cleared cells are used by the next route build.

#### Scenario: Flicker
- **GIVEN** the applied set is empty
- **WHEN** a region is reported blocked at t = 0 s and reported free at t = 2.0 s
- **THEN** it is never applied and `routeBuildCount` is unchanged

#### Scenario: Clear is slower than block
- **GIVEN** a region is applied
- **WHEN** it is reported free at t = 0 s
- **THEN** it is still applied at t = 9.9 s and no longer applied at t = 10.0 s

#### Scenario: Clearing keeps the current route
- **GIVEN** a route was rebuilt around a blocked region and the region is cleared and applied
- **WHEN** the customer keeps walking on that route
- **THEN** no route is built and a later deviation reroute may use the freed cells

### Requirement: A blocked target is reported and never skipped
WHEN no route to the active stop exists on the graph without the applied blocked cells but one exists on the permanent graph, the session SHALL keep the plan and the active stop, SHALL publish the stop id as `routeBlockedStopID`, SHALL show no route and SHALL rebuild the route automatically when a clearing change is applied. The session SHALL NOT skip or complete a stop on its own (`stopChangeWithoutEventCount` stays 0). The app SHALL show „Kein Weg zum Ziel - Gang gesperrt“ while `routeBlockedStopID` is set and „Gang gesperrt - Route neu berechnet“ for 5 seconds after a blocked reroute.

#### Scenario: Only access blocked
- **GIVEN** the only walkable access to the active stop is the blocked aisle
- **WHEN** the set is applied
- **THEN** `routeBlockedStopID` equals the active stop id, there is no active route, the active stop is unchanged and the plan is unchanged

#### Scenario: Block clears
- **GIVEN** `routeBlockedStopID` is set
- **WHEN** a clearing change is applied and the customer position is trusted
- **THEN** one route is built, `routeBlockedStopID` is nil and the active stop is unchanged

#### Scenario: No route even without the block
- **GIVEN** the stop is unreachable on the permanent graph
- **WHEN** a region is applied
- **THEN** `routeBlockedStopID` stays nil and the existing no-route behaviour applies

### Requirement: Reroute parameters have documented defaults
All thresholds of blocked-region handling and the optional re-arm gates SHALL be named constants in `BlockedRouteConfig` and `RouteStabilityConfig` inside `StabilizedNavigationConfig`, each marked `// provisional`. The defaults SHALL be: `blockedApplySeconds` 3.0, `blockedClearSeconds` 10.0, `rerouteCooldownSeconds` 0.0, `offRouteExitMarginMeters` 0.0, `rerouteFlapWindowSeconds` 20.0. A change of a default SHALL go through a delta of this requirement and a replay comparison recorded in `NavigationFixtures/BASELINE.md`. A re-arm gate SHALL be enabled by default only after replay of committed recordings shows `rerouteFlaps` greater than 0 for the current defaults and the gate removes them.

#### Scenario: Defaults are testable
- **GIVEN** `StabilizedNavigationConfig.default`
- **WHEN** the values are read
- **THEN** they equal the documented defaults

### Requirement: Replay reports blocked reroutes and flaps
The replay driver SHALL report, in addition to the existing metrics, `blockedReroutes` (route rebuilds caused by an applied blocked set), `rerouteFlaps` (deviation reroutes within `rerouteFlapWindowSeconds` after the previous route rebuild for the same stop) and `blockedRouteSeconds` (seconds with `routeBlockedStopID` set). The metrics SHALL be deterministic and part of metric equality. The replay driver SHALL accept an optional schedule of blocked regions for tests; the recording format SHALL NOT change.

#### Scenario: Flap counted
- **GIVEN** a replay where a deviation reroute happens at t = 30.0 s and another to the same stop at t = 41.0 s
- **WHEN** metrics are computed
- **THEN** `rerouteFlaps` is 1

#### Scenario: Recording without blocked data
- **GIVEN** any committed recording and no schedule
- **WHEN** it is replayed
- **THEN** `blockedReroutes` and `blockedRouteSeconds` are 0 and all previous metrics equal the reference
