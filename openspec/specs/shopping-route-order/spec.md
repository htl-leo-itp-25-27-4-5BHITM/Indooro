# shopping-route-order Specification

## Purpose
Defines the stateless backend endpoint that orders shopping stops as a deterministic tour on the walkable graph of a store layout (nearest neighbour plus 2-opt, optional checkout end), its counted work limits, rate limit and shared test vectors. Backend: `backend/indooro_server/src/main/java/at/htl/resource/mobile/MobileRouteResource.java` and the routing code behind it; rule file `backend/indooro_server/src/main/resources/routing/route-order-rule.json`; vectors `spatial/vectors/route-order.json`.
## Requirements
### Requirement: The backend orders shopping stops as a tour on the walkable graph
The backend SHALL provide `POST /api/mobile/stores/{storeId}/route-order` that orders the stops of a shopping list as a tour on the walkable graph of the spatial model (capability `spatial-store-model`) of the current layout of the store (active layout, else the bundled default layout, as `GET /api/mobile/stores/{storeId}/layout/current`). A request SHALL contain between 1 and 60 stops, each with an `id` of 1 to 64 characters, unique within the request, and a `layoutCode` of 1 to 64 characters, and MAY contain `start` (finite `x` and `y` in metres of the layout frame), `mode` (`OPTIMIZED`, the default, or `LIST_ORDER`), `includeCheckout` (default true) and `checkoutElementId`. A stop SHALL be resolved to the first element of type `shelf`, in element order, for which `ShelfMatching.matches(category, meter, layoutCode)` holds, and visited at the access cell of that shelf. Stops that resolve to the same access cell SHALL form one visit whose `stopIds` keep the request order. Distances SHALL be the length of the shortest 4-neighbour path over walkable cells with unit edge length. The endpoint SHALL be stateless: it SHALL NOT persist or log the stops, the layout codes or the start point, and SHALL NOT require or read a customer identity.

> **Status 2026-12-12 — NOT WIRED:** the endpoint is implemented and tested, but no client calls it. The iOS app orders tours on the device with `TourPlanner` (nearest neighbour plus 2-opt) in IndooroKit, and no Swift code references `route-order`. The endpoint also does not check the store `released` flag. Tracked: none.

#### Scenario: Products are ordered along the walkable graph
- **GIVEN** an open 10 x 4 layout with an entrance cell at (0,3) and three 1 x 1 shelves at (8,1), (2,1) and (5,1) whose access cells are the cells above them, (8,0), (2,0) and (5,0), requested in this order as stops `a`, `b`, `c`
- **WHEN** the client calls the endpoint with `mode` `OPTIMIZED` and `includeCheckout` false
- **THEN** the order is `b`, `c`, `a`, the legs are 5, 3 and 3 metres and `totalMeters` is 11

#### Scenario: Two items on the same shelf are one visit
- **GIVEN** stops `a` and `d` whose layout codes match the same shelf
- **WHEN** the client calls the endpoint
- **THEN** `order` contains one entry with `stopIds` `["a","d"]` and the shelf's `elementId`, and the entry has one `legMeters` value

#### Scenario: Unknown store
- **GIVEN** a store id that does not exist
- **WHEN** the client calls the endpoint
- **THEN** the response status is 404 with the message "Filiale nicht gefunden." in the shared error envelope

#### Scenario: Invalid request is rejected without echoing its content
- **GIVEN** a request with 61 stops, or an empty stop list, or two stops with the same `id`
- **WHEN** the client calls the endpoint
- **THEN** the response status is 400 and the body does not contain any submitted layout code

#### Scenario: Nothing is stored
- **GIVEN** a successful request with a start point
- **WHEN** the response has been sent
- **THEN** no entity, table or log entry contains the start point or the layout codes of the request

### Requirement: The tour is built deterministically by nearest neighbour and 2-opt
In mode `OPTIMIZED` the order SHALL be computed in this sequence. The seed of a visit SHALL be the smallest request index of its stops. Starting from the start cell, the next visit SHALL be the not yet visited visit with the smallest distance from the current cell, where a candidate replaces the current best only if its distance is smaller by more than 1e-4 m, so that equal distances keep the lower seed. Then the order SHALL be improved by 2-opt on the open path with fixed start and, when a checkout end is used, fixed end: for i ascending and j ascending the segment i..j SHALL be reversed immediately whenever the removed edges minus the added edges exceed the minimum gain of 0.01 m, for at most 50 passes, stopping earlier after a pass without a move. The result SHALL depend only on the layout, the request and the rule values, never on the clock, the machine load or a random source. Repeating a request SHALL return a byte-identical JSON body.

#### Scenario: 2-opt shortens a nearest-neighbour tour
- **GIVEN** a layout and stops for which nearest neighbour yields the crossing order `a`, `c`, `b`, `d` of length 20 m and the order `a`, `b`, `c`, `d` has length 16 m
- **WHEN** the client calls the endpoint
- **THEN** the order is `a`, `b`, `c`, `d` and `totalMeters` is 16

#### Scenario: Equal distances keep list order
- **GIVEN** two stops `q` (request index 0) and `p` (request index 1) on shelves whose access cells are equally far from the start cell
- **WHEN** the client calls the endpoint with the stops in the order `q`, `p`
- **THEN** `q` is visited first because it has the lower request index

#### Scenario: Repeated request gives the same body
- **GIVEN** any valid request for a store with an unchanged layout
- **WHEN** it is sent twice
- **THEN** both response bodies are byte-identical

### Requirement: The tour starts at the given point or the entrance and may end at a checkout
The start cell SHALL be the walkable cell that contains `start`. If `start` is absent, or its cell is blocked or outside the store outline, the first entrance cell of the layout in element order that is not null SHALL be used and, if `start` was given, the response SHALL contain the warning `START_IGNORED`. When neither is available the endpoint SHALL answer with the list order and `fallbackReason` `NO_START`. When `includeCheckout` is true and the layout contains elements of type `checkout`, the tour SHALL end at a checkout: for each candidate (at most 8, in element order, or only the element named by `checkoutElementId` when it is a connected checkout) the tour SHALL be built and improved with that end fixed, the candidate cell being the walkable cell 4-adjacent to the checkout footprint in the start's component whose centre is nearest to the checkout centre (ties by smaller node id), and the candidate with the smallest total length from start over all stops to the checkout SHALL be chosen, ties by the lower element index. An unknown, unconnected or non-checkout `checkoutElementId` SHALL give the warning `CHECKOUT_IGNORED` and the automatic choice. Without checkout elements or with `includeCheckout` false the path SHALL be open (end free) and `checkout` SHALL be null. The checkout leg SHALL count in `totalMeters`.

#### Scenario: Tour ends at the nearest sensible checkout
- **GIVEN** a layout with two checkouts, one near the last stop of the best open tour and one far away
- **WHEN** the client calls the endpoint with `includeCheckout` true
- **THEN** `checkout.elementId` is the near checkout and `totalMeters` includes its leg

#### Scenario: The end influences the order
- **GIVEN** a layout in which the shortest open tour ends far from the only checkout and a slightly longer order ends next to it
- **WHEN** the client calls the endpoint with `includeCheckout` true
- **THEN** the order with the smaller total length including the checkout leg is returned

#### Scenario: Start inside a shelf
- **GIVEN** a `start` that lies inside a shelf footprint and a layout with an entrance
- **WHEN** the client calls the endpoint
- **THEN** the start cell is the entrance cell, `start.fromEntrance` is true and `warnings` contains `START_IGNORED`

#### Scenario: No start and no entrance
- **GIVEN** a layout without an entrance and a request without `start`
- **WHEN** the client calls the endpoint
- **THEN** `mode` is `LIST_ORDER`, `fallbackReason` is `NO_START` and the stops that resolve to a shelf with an access cell are listed in request order (reachability needs a start cell and is not evaluated)

#### Scenario: Unknown checkout id
- **GIVEN** `checkoutElementId` that names no checkout element
- **WHEN** the client calls the endpoint
- **THEN** the response contains the warning `CHECKOUT_IGNORED` and the automatically chosen checkout

#### Scenario: Layout without checkout
- **GIVEN** a layout without any `checkout` element and `includeCheckout` true
- **WHEN** the client calls the endpoint
- **THEN** `checkout` is null and the tour is an open path

### Requirement: Stops that cannot be visited are reported, never dropped
A stop whose layout code matches no shelf SHALL be reported in `unreachable` with reason `NO_SHELF`; a matching shelf without an access cell SHALL give `NO_ACCESS_CELL`; an access cell not connected to the start cell by walkable cells SHALL give `NOT_CONNECTED`. These stops SHALL NOT be part of `order`, SHALL be reported in request order, and SHALL NOT change the order or the length of the remaining tour. Every request stop id SHALL appear exactly once, either in a `stopIds` list of `order` or in `unreachable`. The endpoint SHALL NOT draw or invent a path or an order position for such stops.

#### Scenario: Shelf behind a wall
- **GIVEN** a layout in which shelf `s9` lies in a walkable component without the start cell, and a stop that resolves to `s9`
- **WHEN** the client calls the endpoint
- **THEN** the stop is in `unreachable` with reason `NOT_CONNECTED` and the other stops are ordered as if it had not been requested

#### Scenario: Unknown layout code
- **GIVEN** a stop with layout code `999/9/9/9` that no shelf matches
- **WHEN** the client calls the endpoint
- **THEN** the stop is in `unreachable` with reason `NO_SHELF` and the response status is 200

#### Scenario: Every stop is accounted for
- **GIVEN** a request with 8 stops of which 2 are not routable
- **WHEN** the client calls the endpoint
- **THEN** the ids of `order` and `unreachable` together are exactly the 8 request ids, each once

### Requirement: Work is bounded by counted limits and the result says when a limit applied
The endpoint SHALL bound its work by a work budget and not by wall-clock time: at most 200 000 evaluated 2-opt candidate pairs per request across all passes and checkout candidates, at most 60 stops, at most 8 checkout candidates, and a routing grid of at most 250 000 cells. When the pair budget is exhausted the best order found so far SHALL be returned with `budgetExhausted` true. When the grid has more than 250 000 cells the endpoint SHALL answer with the list order, `mode` `LIST_ORDER` and `fallbackReason` `GRID_TOO_LARGE`, and SHALL NOT answer with an error. Mode `LIST_ORDER` requested by the client SHALL return the reachable stops in request order with `fallbackReason` `REQUESTED`, and SHALL still report the checkout leg when a checkout end applies. The limits SHALL be defined in one rule file (`routing/route-order-rule.json`) that the vectors repeat.

#### Scenario: Budget exhausted
- **GIVEN** a request whose 2-opt would need more evaluations than the budget
- **WHEN** the client calls the endpoint with a lowered budget in the test rule
- **THEN** `budgetExhausted` is true, the order is a permutation of all routable stops and its length is not longer than the nearest-neighbour length

#### Scenario: Grid too large
- **GIVEN** a layout with a grid of 600 x 500 cells
- **WHEN** the client calls the endpoint
- **THEN** the response status is 200, `mode` is `LIST_ORDER`, `fallbackReason` is `GRID_TOO_LARGE` and the stops are in request order

#### Scenario: List order requested
- **GIVEN** a valid request with `mode` `LIST_ORDER`
- **WHEN** the client calls the endpoint
- **THEN** `order` lists the reachable visits by smallest request index, `fallbackReason` is `REQUESTED` and no 2-opt was applied

#### Scenario: Realistic list stays fast
- **GIVEN** 60 stops on the bundled default layout (40 x 60 grid, 6 checkouts)
- **WHEN** the planner runs in the performance test
- **THEN** it finishes within the recorded budget of 2 seconds on the CI machine and the result is deterministic

### Requirement: The route-order request is rate limited
The backend SHALL limit `POST /api/mobile/stores/{storeId}/route-order` per client with the mechanism of `MobileRateLimitFilter`, by default to 60 requests per 600 seconds per client key, configurable by `indooro.ratelimit.route-order.max-requests` and `indooro.ratelimit.route-order.window-seconds`. A request over the limit SHALL receive status 429 with a `Retry-After` header and the shared error envelope.

#### Scenario: Limit reached
- **GIVEN** a client that already sent the maximum number of route-order requests in the window
- **WHEN** it sends another one
- **THEN** the response status is 429 with a `Retry-After` header and no route is computed

#### Scenario: Other mobile routes are unaffected
- **GIVEN** the route-order limit of a client is exhausted
- **WHEN** the same client reads the current layout of a store
- **THEN** the layout is returned normally

### Requirement: Route-order behaviour is verified by shared vectors
The file `spatial/vectors/route-order.json` SHALL contain the rule values and at least 12 cases (layout, request, expected order, legs, total length, checkout, unreachable stops, warnings, `budgetExhausted`), each hand-derivable, covering at least: the crossing example, tie-break by request order, two stops on one shelf, unreachable pocket, no entrance with and without start, start inside a shelf, two checkouts, end-aware order, list-order mode, unknown layout code, grid too large and budget exhausted. The Java tests SHALL execute every case against the planner and SHALL fail when the rule block of the file differs from `routing/route-order-rule.json`.

#### Scenario: All vector cases pass
- **GIVEN** the vector file
- **WHEN** the Java vector test runs
- **THEN** every case matches its expected values and the rule blocks are equal

#### Scenario: Rule drift is caught
- **GIVEN** a changed `maxPasses` in the rule resource but not in the vector file
- **WHEN** the vector test runs
- **THEN** the test fails with the name of the differing key

