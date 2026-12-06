## Context

Verified in this branch:

- Tour planning exists only on the client. iOS `TourPlanner.order(stops:start:graph:mode:config:)` builds a `DistanceMatrix` (Dijkstra from the start and from every stop over `IndoorGraph`, edge cost = Euclidean length of the edge, 1.0 on the 4-neighbour grid), orders by nearest neighbour (`remaining` kept in list order, a candidate wins only if it is shorter by more than 1e-4 m) and improves with `twoOpt` on the open path (start fixed, end free; `PlanningConfig`: `twoOptMaxPasses` 50, `twoOptMinimumGainMeters` 0.01, both marked provisional). Unreachable stops are appended in list order. List order = `orderSeed`, then case-insensitive title, then id.
- `pilot-showcase/src/domain/routing/tour.ts` ports this and adds an optional fixed end node (checkout). It is the only code that already ends a tour at a checkout.
- Customer web `orderStops` (`customer/route.js`) is nearest neighbour only, A* per pair, unit cost, input order as tie-break (first minimum wins), unreachable stops returned separately.
- The backend resolves product layout codes to shelves in `at.htl.admin.readiness.ShelfMatching.matches(category, explicitMeter, layoutCode)`, mirroring Swift `LayoutElement.matchesProductLayoutCode`. `MobileStoreService.getCurrentLayoutWithEtag(storeId)` returns the active layout JSON (or the bundled default, `fallback: true`) and throws 404 for an unknown or inactive store.
- EP-02 (`define-spatial-store-model`) defines the walkable graph (nodes = walkable 1 m cells, 4-neighbour edges of length 1.0), entrance cells (nearest walkable cell, `entranceSnapMaxMeters`, may be null) and, for target elements, the access cell (`accessAngle` side, tie by node id) and `reachable`. EP-12 delivers the Java and TypeScript derivation (`SpatialModel derive(layout, cellSizeM)` in its design decision 1; the real class name is checked in task 0.3).
- Layout types: the editor palette contains `checkout` (the bundled `default-layout.json` has 6 of them, 1 entrance). A `checkout` blocks (EP-02) and is not a "target element" in the sense of EP-02 (no category), so it has no access cell; EP-12 uses `anyAccessCells` (ring cells) for `CHECKOUT_NOT_CONNECTED`.
- The server never receives customer positions today (FACTS.md: "the server stores no customer position"). The new endpoint receives an optional start point per request and keeps nothing.

## Goals / Non-Goals

Goals:

- One backend definition of "visit order of a list" that is deterministic, bounded and testable on Linux, using the one spatial model.
- Entrance, then products, then checkout, as an option, not a surprise: the checkout is part of the tour length and of the optimisation (a last product near a far checkout is not preferred over a slightly longer way ending near the checkout).
- Honest degradation: unknown shelf, unreachable shelf, no start, huge grid: the answer says what happened; it never returns an invented order and never fails with 5xx for data reasons.

Non-goals: see the NOT list in proposal.md (no iOS change, no path geometry, no storage, no analytics, no customer web change).

## Decisions

### 1. Planner is a pure class on top of the EP-12 derivation

`ShoppingRouteOrderPlanner.plan(SpatialModel model, PlanInput input, RouteOrderRule rule)` is a pure, static-style class with no CDI and no I/O; `ShoppingRouteOrderService` does resolution (layout code to shelf, entrance, checkout cells) and calls it. Alternatives: (a) re-derive the walkable grid inside this change: rejected, it would be a fifth implementation of the blocking rule (AD-4); (b) call the iOS-style graph builder: Swift only. Consequence: the change cannot start before EP-12's Java derivation is merged (task 0.1). If EP-12 names differ, task 0.3 adapts this change only.

Needed from the model: grid size (`width`, `height`), `blocked[]`, per target element `accessCell` (nullable) and `reachable`, entrance cells (nullable) in element order, and ring cells (`anyAccessCells`) for `checkout` elements.

Reconciled with the merged EP-12 code (task 0.3): the derivation is `at.htl.admin.readiness.SpatialModel` (`derive(JsonNode layout)`, fields `cols`, `rows`, `walkable`, `componentOf`, `entranceCells`; `access(element, preferredComponents)` with `accessCell` and `ring`). The class and its members are package-private, and EP-12 stays untouched, so this change adds the small public read-only view `at.htl.admin.readiness.WalkableGrid` in that package (new file, no rule of its own). It exposes the grid, the shelf and checkout elements, the access cell of a shelf (preferring the start's component) and the checkout end cell (ring cell in the start's component nearest to the checkout centre, ties by smaller cell id, which is the only rule added). The planner itself takes only arrays (`cols`, `rows`, `walkable`, `startCell`, stop cells, end cells) and does not know the layout.

### 2. Nodes and distance matrix

Nodes: index 0 = start cell, 1..n = distinct stop cells (stops whose shelves have the same access cell share one node; their ids are listed together in the answer), n+1..n+k = candidate end cells when the checkout is used. Distances: one breadth-first search per node over the walkable cells (unit edge length), giving integer metre distances, `INF` where not connected. This is the same distance as the iOS matrix on the 4-neighbour grid without turn penalty. Cost: (1 + n + k) BFS runs of O(cells). With at most 60 stops, at most 8 checkout candidates and a grid of at most `maxRoutingCells` (250 000, 500 m x 500 m; the real store grids are 40 x 60 = 2 400 cells) that is at most 70 x 250 000 = 17.5 million cell visits worst case. Above `maxRoutingCells` the planner returns the list order with `fallbackReason = GRID_TOO_LARGE`, same pattern as `COVERAGE_NOT_COMPUTED` / `REACHABILITY_NOT_COMPUTED`.

Alternative: A* per pair as the web does (n^2 calls): rejected, BFS per node is cheaper for dense matrices and has no heuristic tie ambiguity. Alternative: Dijkstra with turn penalty as the app's `shortestRoute`: the matrix of the iOS planner does not use it either; the turn penalty belongs to path drawing (EP-24 preview), not to ordering.

### 3. Start

Request `start {x, y}` in metres (layout frame, EP-02) is optional. The start cell is the walkable cell containing the point; if that cell is blocked or outside the outline the point is ignored and the response carries the warning `START_IGNORED`, and the first entrance cell in element order that is not null is used. No start and no usable entrance: `LIST_ORDER` with `fallbackReason = NO_START`; the stops that resolve to a shelf with an access cell are listed in request order, reachability needs a start cell and is not evaluated, so `NOT_CONNECTED` is not reported and `totalMeters`, `legMeters` and `checkout` are null (spec scenario "No start and no entrance", which is normative). A start whose component contains none of the stops makes those stops unreachable (they are listed as such), consistent with iOS.

### 4. Ordering algorithm (normative in the spec)

1. List order = request order (index). A node's seed is the smallest index of its stops.
2. Split stops: `unresolved` (no matching shelf, reason `NO_SHELF`), `unreachable` (shelf without access cell: `NO_ACCESS_CELL`; access cell not connected to the start: `NOT_CONNECTED`). Both are removed from the tour and reported in request order. They are never silently dropped.
3. Nearest neighbour from the start over the remaining nodes: smallest distance wins; a candidate must be shorter by more than 1e-4 to replace the current best, so equal distances keep the lower seed (list order). Same rule as `TourPlanner.nearestNeighbor`.
4. 2-opt on the open path with fixed start and, when a checkout is used, a fixed end: reverse segment i..j while the gain is greater than `minGain` (0.01 m); first improving move is applied immediately (the iOS order of loops: i ascending, j ascending), at most `maxPasses` (50) passes.
5. Checkout choice: if the layout has `checkout` elements and `includeCheckout` is true (default) the planner evaluates every candidate end (at most `maxCheckoutCandidates` = 8, in element order; candidate cell = the ring cell of the checkout, in the start's component, nearest to the checkout centre, tie by smaller node id) with steps 3-4 and keeps the shortest total length (start to stops to end); ties keep the lower element index. The request may name one checkout by `checkoutElementId`; an unknown or unreachable id gives the warning `CHECKOUT_IGNORED` and the automatic choice. No checkout in the layout or `includeCheckout=false`: open path, end free (as iOS).
6. `LIST_ORDER` mode skips steps 3-5 and returns the resolvable reachable stops in request order (the checkout is still reported with its leg from the last stop when requested, so clients can show it).

Alternative: exact solution (dynamic programming over subsets) for n <= 12: more code and a second behaviour; the iOS heuristic is what shoppers get today, so equal results matter more than optimality. Recorded as open question 3.

### 5. Deterministic "time limit"

A wall-clock limit makes the result depend on machine load, which breaks determinism and the vectors. The limit is a work budget: `maxMoveEvaluations` (default 200 000) counts evaluated (i, j) pairs across all passes and all checkout candidates; when it is exhausted the planner stops improving and returns the best order so far with `budgetExhausted = true`. The request size limit (60 stops) and `maxRoutingCells` bound the BFS part. Worst case for 60 stops: one pass evaluates 1 770 pairs; 50 passes x 8 candidates x 1 770 = 708 000 > 200 000, so the budget can really bind and is tested. A recorded performance test (60 stops on the 40 x 60 default layout, 8 checkouts) asserts completion inside a generous bound (2 s, like the Swift `TourPlanningPerformanceTests` budgets, a recorded budget, not a production number). A Quarkus-level request timeout is not added (open question 4).

### 6. API

`POST /api/mobile/stores/{storeId}/route-order`, public like the other mobile routes (`@PermitAll`), JSON.

Request (`RouteOrderRequest`):

```
{ "stops": [ { "id": "item-1", "layoutCode": "520/2/3/1" } ],   // 1..60, id 1..64 chars, unique; layoutCode 1..64 chars
  "start": { "x": 12.5, "y": 58.0 },                             // optional, finite numbers
  "mode": "OPTIMIZED",                                           // optional: OPTIMIZED (default) | LIST_ORDER
  "includeCheckout": true,                                       // optional, default true
  "checkoutElementId": "c3" }                                    // optional, element id of a checkout
```

Response 200 (`RouteOrderResponse`):

```
{ "storeId": "...", "layoutId": "..." | null, "source": "ACTIVE" | "DEFAULT",
  "mode": "OPTIMIZED" | "LIST_ORDER", "fallbackReason": null | "REQUESTED" | "NO_START" | "GRID_TOO_LARGE",
  "start": { "cell": [x, y], "fromEntrance": true },
  "order": [ { "stopIds": ["item-1","item-4"], "elementId": "s12", "cell": [x, y], "legMeters": 14 } ],
  "checkout": null | { "elementId": "c3", "cell": [x, y], "legMeters": 9 },
  "totalMeters": 87,
  "unreachable": [ { "id": "item-7", "reason": "NO_SHELF" | "NO_ACCESS_CELL" | "NOT_CONNECTED" } ],
  "warnings": [ "START_IGNORED", "CHECKOUT_IGNORED" ],
  "budgetExhausted": false }
```

Errors: 400 for bean validation (empty list, more than 60 stops, blank or duplicate ids, non-finite start) in the shared `ApiErrorResponse` envelope with a German message; 404 "Filiale nicht gefunden." / "Filiale ist nicht aktiv." from `MobileStoreService`; 429 from the rate limiter. No other error: data problems are reported in the body. A mode of `LIST_ORDER` sets `fallbackReason` to `REQUESTED`.

`legMeters` are whole metres (unit cells, integer). `totalMeters` is the sum of legs including the checkout leg. A stop with the same cell as the previous node has leg 0.

Alternative: path geometry in the response: rejected here (payload size, second consumer need); the client already draws its own route with its own rule (AD-3, EP-24 for the editor).

### 7. Privacy and logging

The body (layout codes, start point) is not persisted and not logged: no entity, no `ErrorLogService` content from the body. `ApiErrorResponse` carries method and path only. Test asserts that the 400 body of an invalid request does not echo submitted values. No cookie, no identity. A start point is a position of a person at one moment: the spec forbids storing it (FACTS: server stores no customer position).

### 8. Rate limit

New group `route-order` in `MobileRateLimitFilter.routeGroup` for the exact path pattern `/api/mobile/stores/{uuid}/route-order` (the existing code matches exact strings; this change adds a regex for the UUID segment). Default `indooro.ratelimit.route-order.max-requests` 60 per 600 s per client, configurable like the others. Alternative: no limit: rejected, the computation costs up to tens of millions of cell visits.

### 9. Conformance vectors

`spatial/vectors/route-order.json`: `{ "rule": { maxStops, maxCheckoutCandidates, maxPasses, minGainMeters, nearestTieEpsilon, maxMoveEvaluations, maxRoutingCells }, "cases": [ { "id", "layout", "request", "expected": { mode, order: [[ids]], legs, totalMeters, checkoutElementId, unreachable, warnings, budgetExhausted } } ] }`. Cases are hand-derived on small grids so the expected numbers can be checked by hand: open room with the crossing example (nearest neighbour is longer than 2-opt), tie-break by list order, two stops on one shelf, unreachable pocket, no entrance with and without start, start in a shelf, checkout choice between two checkouts, end-aware choice (last product far from the cheap checkout), list-order mode, unknown layout code, grid above `maxRoutingCells` (generated, rule value lowered in the test), budget exhausted (rule value lowered). Java runs them; the file states the rule values so other planners can compare. The Swift planner differs in two documented ways (list-order tie-break by title; open end) so a Swift runner is a later, optional task, not part of this change.

## Data shapes

Java records in `RouteOrderDtos`: `RouteOrderRequest(List<StopRequest> stops, Point start, String mode, Boolean includeCheckout, String checkoutElementId)`, `StopRequest(String id, String layoutCode)`, `Point(double x, double y)`, response records as in decision 6. Rule values are loaded from `routing/route-order-rule.json` by a small loader in the pattern of `CoverageRule` (fail fast on a missing key), so the vectors and the code share one source.

## Error cases

- Layout without any walkable cell or grid missing: all stops `NOT_CONNECTED`, order empty, `fallbackReason` null (nothing to optimise).
- Layout JSON that the spatial derivation cannot process: the request is answered with HTTP 500 by the existing error mapper (a bug, not a data case); a test runs every layout of the repository through the service so this does not happen for real layouts.
- Duplicate layout codes in different stops: allowed (different items, same shelf), merged into one node.
- Two checkouts at equal total length: lower element index.

## Risks / Trade-offs

- The server answer can differ from what the iOS app plans locally (list-order tie-break by title, open end, shelf centre instead of access cell until EP-04). Mitigation: the proposal does not make the app depend on it; differences are documented here.
- Cost of BFS per node on large grids: bounded by `maxRoutingCells` and 60 stops; measured by the performance test, not claimed for production.
- 2-opt on an open path with a fixed end is a heuristic; for a pathological metric it can be longer than optimal. Acceptable (same as the app); open question 3.
- A public unauthenticated POST with CPU cost: rate limit (decision 8) and limits on list size.
- Dependency on EP-12 (in progress): if its interface changes the adaptation is confined to the planner's input mapping.

## Migration

None. Additive endpoint, no data, no Flyway migration, no feature flag needed (nothing calls it until a client adopts it).

## Open questions for the team

1. Does the iOS app (and later the web finder) adopt this endpoint, or does the server answer only serve clients without a local planner? The change delivers the endpoint and the vectors; adoption is a separate decision (and a Swift change in the `swift` lane).
2. Is "ends at a checkout" the wanted default for the app, or should the shopper choose (`includeCheckout`)? Stores with self-checkout or several checkouts may want a different default; the layout has no "open/closed" state for a checkout.
3. Is the heuristic enough, or should lists of up to 12 stops be solved exactly? Proposal: keep the heuristic until a measurement shows a difference that matters.
4. Budget numbers (60 stops, 200 000 evaluations, 250 000 cells, rate limit 60 per 10 minutes) are provisional and set without production data; confirm or change.
5. May `start` be sent at all from a privacy point of view (a position leaves the phone)? The alternative is entrance-only planning on the server and local replanning on the phone. Legal wording is a team task (see EP-47).
