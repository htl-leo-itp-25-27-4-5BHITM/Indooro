## Context

`NavigationSessionCore` is a pure value type (events in, state out, time injected). It owns `graph: IndoorGraph?`
(set by `init` and `layoutChanged`), builds routes with `makeRoute(from:)` (`graph.shortestRoute`, turn penalty
`routeConfig.turnPenaltyMeters`) and rebuilds on deviation in `evaluateOffRoute`. `IndoorGraph` is an immutable
class: nodes are 1 m cells (`id = y * gridWidth + x`, map point = cell centre), edges join 4-neighbours.
`IndoorGraphBuilder.fromLayout` removes cells covered by shelves (`blockedCells`). A* tie-breaks on f, g, node id and
direction, so equal input gives equal routes. The replay driver (`NavigationReplay.run`) feeds recordings through
the same core and computes `ReplayMetrics`.

Existing decisions that bind this change: AD-3 (thresholds named, provisional, tuned from data, behaviour behind a
flag until calibrated), AD-5 (the recording format is the hub of three parsers and changes only through its own
change), the stabilize change (no silent cooldowns), EP-07 (rewrites the off-route requirement and `tickUpdated`).

## Goals / Non-Goals

Goals: re-plan around temporarily blocked cells; no route jumps from a flickering flag; measurable flap
protection for the deviation rule; all new behaviour unchanged by default for existing callers.

Non-Goals: the producer of blocked information; aisle ids (EP-02 lookup is the caller's job); changing 4.0 m / 2.5 s;
aisle evidence (EP-07); stop reordering; recording format changes.

## Decisions

### D1 Blocked regions are cell sets handed to the core

```swift
public struct NavigationBlockedCell: Hashable, Sendable { public let x: Int; public let y: Int }
public struct NavigationBlockedRegion: Equatable, Sendable {
    public let id: String                      // e.g. "aisle-4", caller-defined, unique per call
    public let cells: Set<NavigationBlockedCell>
}
// NavigationSessionCore
public mutating func blockedRegionsChanged(_ regions: [NavigationBlockedRegion], at now: TimeInterval)
public private(set) var blockedRegionIDs: Set<String>        // applied set
public private(set) var routeBlockedStopID: String?          // see D5
public private(set) var blockedRerouteCount = 0
```

Alternatives: (a) aisle ids resolved inside the core: needs the spatial model in Swift, which EP-04/EP-06 own, and
`trilateration` has no aisle label (EP-07); rejected. (b) edge ids: edge ids are not stable across layout revisions;
rejected. Cells are what the graph is made of and what EP-02 vectors produce, so any later producer can fill them.
`GridPoint` is internal, hence the public `NavigationBlockedCell`.

### D2 Derived graph

`IndoorGraph.removingCells(_ cells: Set<NavigationBlockedCell>) -> IndoorGraph` (new file `IndoorGraph+Blocking.swift`):
drops every node whose `Int(floor(mapPoint.x)), Int(floor(mapPoint.y))` is in the set and every edge touching a
dropped node; sorts nodes and edges by id before `IndoorGraph.init` (the adjacency order is otherwise taken from
dictionary order). The core keeps `baseGraph` (permanent) and uses `graph` = derived graph for `makeRoute` and
`walkable`. `layoutChanged` replaces `baseGraph`, clears regions and pending state. Cost: about 1 500 nodes, one
copy per applied change, not per tick.

Known limit, accepted and documented: `nearestNode` for the stop point may jump to a cell on the other side of a
shelf when the cells next to it are blocked. Routing already treats a shelf as reachable from any side; EP-04 and
the EP-02 access cells tighten this later, not this change.

### D3 Debounce with asymmetric hysteresis

State: `appliedRegions`, `pendingRegions`, `pendingSince`. `blockedRegionsChanged(r, now)`: if `r` equals the applied
set, clear pending; else if `r` differs from pending, `pending = r`, `pendingSince = now`. The pending set is applied
on the first event (`blockedRegionsChanged`, `tickUpdated`, `positionUpdated`; `confidenceUpdated` has no time argument) at time
`t >= pendingSince + hold`, where `hold = blockedApplySeconds` if the pending set adds cells not in the applied set
(blocking, protective) and `blockedClearSeconds` if it only removes cells. Reason for asymmetry: a wrongly shown
route through a blocked aisle costs the customer more than a detour that lasts a few seconds longer.
Time is injected; the core never reads a clock.

### D4 Blocked reroute

On apply: rebuild `graph`. If the removed-graph differs and any point of `remainingRoutePolyline` lies in an
applied blocked cell (point sampled at segment ends and every 0.5 m; cell = floor of the coordinates), call the existing
`beginRoute()` (it handles trusted position, fallback origin and „wait for first trusted tick“), increment
`routeBuildCount` (existing) and `blockedRerouteCount`, not `rerouteCount` (keeps the deviation metrics comparable).
The blocked reroute does not depend on position quality or low confidence (map state, not position evidence) but
starts from the same origin rules as every other build. Clearing never reroutes: `routeBuildCount` unchanged.

### D5 Blocked target

`makeRoute` returns nil on the derived graph while it returned a route on `baseGraph` for the same start: set
`routeBlockedStopID = activeStopID`, `activeRoute = nil`, `needsRoute = true`, keep plan and active stop (invariant
`stopChangeWithoutEventCount == 0`). On every apply of a clearing change the session retries `beginRoute()` and clears
`routeBlockedStopID` on success. Skipping the stop stays the shopper's action (`stopSkipped`). If the route is also
nil on `baseGraph`, the existing „no route“ behaviour applies and `routeBlockedStopID` stays nil.

### D6 Flap protection for the deviation rule, default off

Two optional gates in `RouteStabilityConfig`: `rerouteCooldownSeconds` (default 0.0): `evaluateOffRoute` does not start
evidence until `now - lastRerouteAt >= cooldown`; `offRouteExitMarginMeters` (default 0.0): once evidence started it
clears only when `distance <= offRouteDistanceMeters - margin`. With the defaults the code path is
bit-identical to today (tested against recorded metrics). Alternatives: a minimum-movement gate and an
alternative-edge-gain gate (the old Java-style rule in `openspec/specs/mobile-positioning-navigation`) were removed on
purpose by the stabilize change; not revived without data. Turning the gates on needs the metric `rerouteFlaps` from
D7 and a spec delta.

### D7 Replay metrics

`ReplayMetrics` gains `blockedReroutes`, `rerouteFlaps` and `blockedRouteSeconds` (all deterministic, part of `==`).
`rerouteFlaps` counts a deviation reroute that happens within `rerouteFlapWindowSeconds` (20.0, provisional) after the
previous route rebuild for the same stop. `NavigationReplay.run` takes an optional `blockedSchedule: [(t: TimeInterval,
regions: [NavigationBlockedRegion])]` (internal API, tests only). Real recordings carry no blocked data, so for them
the new fields are 0 and the existing fields are unchanged.

### D8 Parameters (`BlockedRouteConfig` and `RouteStabilityConfig`, all `// provisional`)

| Constant | Default | Reason |
| --- | --- | --- |
| `blockedApplySeconds` | 3.0 | about 8 ticks of 0.35 s; absorbs a button double tap |
| `blockedClearSeconds` | 10.0 | longer than apply to avoid back and forth |
| `rerouteCooldownSeconds` | 0.0 (off) | candidate for tuning: 8.0 |
| `offRouteExitMarginMeters` | 0.0 (off) | candidate for tuning: 1.0 |
| `rerouteFlapWindowSeconds` | 20.0 | metric only |

Tuning rule: enable a gate only when replay of committed recordings shows `rerouteFlaps > 0` for the current
defaults and the gate removes them without raising the median of `offRouteDetectionDelays` by more than 1 s
(provisional). Team decides, see open questions.

## Error cases

- Blocked set contains cells outside the grid: ignored. Region ids duplicated in one call: the union of cells.
- Empty remaining route (arrived): no reroute, set still applied to the graph.
- No active stop or `mode == .idle`: set applied, no route work.
- `layoutChanged` while pending: pending and applied sets dropped (new store, old cells meaningless).
- Position inside a blocked cell: `nearestNode` picks the closest remaining node; no special case.

## Risks / Trade-offs

- A blocked flag that is wrong (no producer exists yet) sends customers around a free aisle: the debounce and the
  separate clear time limit flicker, not correctness. The producer change must define who may set it.
- Removing nodes can split the graph; handled as D5. Large blocked sets are not checked for plausibility.
- Four more changes edit the same session core (see proposal); the new code sits in separate files where possible.

## Migration

None. Without `blockedRegionsChanged` calls and with the default config the behaviour and all replay metrics are
identical. Order: after EP-07 is merged and archived.

## Open questions for the team

1. Source of blocked regions: staff action in the admin UI, a shopper report in the app, a backend flag, or beacons/
   sensors? (decides the API change that follows; not decided here)
2. Who may clear a block and should it expire on its own after a time?
3. Enable `rerouteCooldownSeconds` / `offRouteExitMarginMeters` after replay shows flaps, and with which values?
4. Should the customer see a notice („Gang gesperrt - Route neu berechnet“) or only the new route?
5. When the target itself is blocked: offer „Stopp überspringen“ automatically or only show the notice?
