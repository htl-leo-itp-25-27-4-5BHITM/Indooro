# spatial-store-model Specification

## Purpose
Defines the one shared rule set that turns a store layout JSON into a walkable grid, connected components, entrance cells, shelf access cells and aisle segments, and the conformance vectors that every implementation must pass. The reference is `spatial/reference/spatial_model.py` with the vectors in `spatial/vectors/`; adopters are `backend/indooro_server/src/main/java/at/htl/admin/readiness/SpatialModel.java`, `admin-ui/src/editor/reachability.ts`, `tools/beacon-lab/src/spatial/spatialModel.ts`, `tools/sim-lab/indooro_sim/spatial.py` and the Swift graph in `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation` (`IndoorGraph.swift`, `AccessCells.swift`, `SpatialAisles.swift`).
## Requirements
### Requirement: The spatial model is derived from the layout JSON and never stored
The walkable area, connected components, entrance cells, shelf access cells and aisle segments of a store SHALL be derived from the layout JSON (`gridSize`, `elements`, optional `boundary`) by the rules of this capability. The layout JSON SHALL remain the only stored source; no derived structure SHALL be persisted in the layout document, the database or an API response as a second source of truth. The derivation SHALL be a pure function of the layout and of the parameters `aisleReach` (default 3) and `entranceSnapMaxMeters` (default 2.0): the same input SHALL give the same output on every platform and independent of the order of `elements` (index-based references excepted).

#### Scenario: Element order does not matter
- **GIVEN** a layout with shelves and walls
- **WHEN** the model is derived once with `elements` in the stored order and once reversed
- **THEN** `blockedRows`, `components` and `aisles` are identical

#### Scenario: No stored graph
- **GIVEN** the layout JSON of an active store version
- **WHEN** it is saved, activated or served to mobile
- **THEN** it contains no field added by the model derivation

### Requirement: Coordinate frame, unit and grid
Layout units SHALL be metres (1 unit = 1 m). The origin SHALL be the top left corner, x SHALL grow to the right and y downwards. Rotations SHALL be in degrees, clockwise on screen, about the element's rectangle centre. The grid SHALL have `cols = floor(gridSize.width)` and `rows = floor(gridSize.height)` cells of 1 m; cell `(i, j)` SHALL cover `[i, i+1) x [j, j+1)` with centre `(i + 0.5, j + 0.5)` and graph node id `j * cols + i`. A grid with `cols < 1` or `rows < 1` SHALL have no cells, and its output SHALL report `cols` and `rows` as 0 and an empty `blockedRows`. The output SHALL state `cellSize` (1).

#### Scenario: Fractional grid size
- **GIVEN** `gridSize` 5.7 by 4.2
- **WHEN** the model is derived
- **THEN** `cols` is 5, `rows` is 4, `cellSize` is 1, cell (2, 1) has centre (2.5, 1.5) and node id 7

#### Scenario: Degenerate grid
- **GIVEN** `gridSize` 0.9 by 3
- **WHEN** the model is derived
- **THEN** the grid has no cells and `blockedRows` is empty

### Requirement: Blocking depends on the element type
Elements of type `beacon`, `entrance`, `anchor` and `poi` SHALL NOT block cells. Every other element, including types `shelf`, `counter`, `cooler`, `freezer`, `checkout`, `wall`, `cashier` and any unknown or empty type string, SHALL block the cells of its footprint. An element whose `x` or `y` is missing or not finite, or whose present `width` or `height` is not finite or not greater than 0, SHALL be ignored and block nothing. A missing `width` or `height` SHALL count as 1.

> **Status 2026-12-12 — NOT MET:** the iOS graph lets `poi` block cells (`IndoorGraphBuilder.footprintCells` exempts only `beacon`, `entrance` and anchors); the vector `blocking-types-6x3` is a registered divergence in `SpatialGridVectorTests`, `SpatialAccessVectorTests` and `SpatialAisleVectorTests`. Java and the admin editor follow the rule in `SpatialModel.java` and `reachability.ts`, but `StoreReadinessEvaluator.blockedCells` still uses an older rule. Tracked: none.

#### Scenario: Types on a 6 by 3 grid
- **GIVEN** a 6 x 3 layout with `shelf` at (0,0), `poi` at (1,0), `anchor` at (2,0), `beacon` at (3,0), `entrance` at (4,0), `checkout` at (5,0) (each 1 x 1) and an element of type `mystery` at (0,2) with size 1 x 1
- **WHEN** the model is derived
- **THEN** `blockedRows` is `["#....#", "......", "#....."]`

#### Scenario: Invalid size
- **GIVEN** a `shelf` with `width` 0 and a `shelf` with no `width`, both at distinct free cells
- **WHEN** the model is derived
- **THEN** the first blocks no cell and the second blocks exactly one cell in x

### Requirement: Footprint of an element
If `rotation` is absent or `fmod(rotation, 360) == 0`, an element SHALL cover the cells `floor(x) ..< floor(x) + max(1, ceil(width))` in x and `floor(y) ..< floor(y) + max(1, ceil(height))` in y, clipped to the grid. A `rotation` that is not a finite number SHALL count as absent. Otherwise a cell SHALL be covered when the original rectangle rotated about its centre overlaps the cell interior by more than `1e-6 m` on each separating axis. Project both shapes onto the two world axes and the two unit rectangle-edge directions. The intersection length of the projected intervals SHALL be strictly greater than the epsilon on all four axes. Edge or corner contact alone SHALL leave the cell unblocked.

#### Scenario: Unrotated fractional position
- **GIVEN** a `shelf` at x = 2.6, y = 0, width 1, height 1
- **WHEN** the model is derived
- **THEN** exactly cell (2, 0) is blocked

#### Scenario: Thin wall
- **GIVEN** a `wall` at x = 2.9, y = 0, width 0.2, height 3 on a 6 x 3 grid
- **WHEN** the model is derived
- **THEN** column 2 is blocked in all three rows

#### Scenario: Shelf rotated by 90 degrees
- **GIVEN** a `shelf` at x = 2, y = 1, width 2, height 1, rotation 90 on a 6 x 6 grid
- **WHEN** the model is derived
- **THEN** exactly columns 2 and 3 of rows 0 through 2 are blocked

#### Scenario: Shelf rotated 45 degrees about a grid corner
- **GIVEN** a `shelf` at x = 2.5, y = 2.5, width 1, height 1, rotation 45
- **WHEN** the model is derived
- **THEN** exactly the four cells (2,2), (3,2), (2,3) and (3,3) are blocked

#### Scenario: Thin rotated wall between two columns
- **GIVEN** a 2 x 2 grid with a wall at (0.9,0), size 0.2 x 2 and rotation 180
- **WHEN** the model is derived
- **THEN** both columns are blocked in both rows

#### Scenario: Diagonal obstacle
- **GIVEN** a 3 x 3 grid with a wall at (0.6,1.4), size 1.8 x 0.2 and rotation 45
- **WHEN** the model is derived
- **THEN** `blockedRows` is `["##.", "###", ".##"]`

#### Scenario: Exact edge contact
- **GIVEN** a 2 x 1 grid with a 1 x 1 shelf at (0,0) rotated 180 degrees
- **WHEN** the model is derived
- **THEN** cell (0,0) is blocked and cell (1,0) remains walkable

#### Scenario: Element outside the grid
- **GIVEN** a `shelf` at x = 10, y = 10, width 2, height 2 on a 6 x 6 grid
- **WHEN** the model is derived
- **THEN** no cell is blocked

### Requirement: Walkable cells and graph
Grid bounds define the default store outline. An optional layout `boundary` is a simple closed polygon, given as an ordered array of at least three finite `[x,y]` vertices with implicit closure, explicitly tracing the enclosed store region where walls enclose it. A cell SHALL be inside the outline if it is in the grid and its centre is inside or on the polygon when present. A `boundary` that is not an array of at least three `[x,y]` pairs of finite numbers SHALL be ignored as if absent. For a partial plan without an explicit boundary, the grid bounds SHALL apply and only the drawn obstacles SHALL block cells. A cell SHALL be walkable only inside the outline and when no element blocks it. The routing graph SHALL consist of the walkable cells as nodes (id `j * cols + i`) and of edges of length 1.0 between 4-neighbouring walkable cells; there SHALL be no diagonal edges. `blockedRows` SHALL list one string per row, `#` for any non-walkable cell and `.` for a walkable cell.

> **Status 2026-12-12 — PARTLY MET:** the iOS graph has no outline rule: a layout `boundary` is ignored by `IndoorGraphBuilder.fromLayout`, `ShelfAccessCells` and `SpatialAisles`, and the Swift runners skip the `boundary` cases. Tracked: none.

#### Scenario: Single shelf
- **GIVEN** a 4 x 3 layout with one `shelf` at (1,1) of size 2 x 1
- **WHEN** the model is derived
- **THEN** `blockedRows` is `["....", ".##.", "...."]` and cell (0,1) has edges to (0,0), (0,2) but not to (1,1)

#### Scenario: Cells outside the store boundary
- **GIVEN** a 5 x 3 grid with a declared wall-enclosed outline `[[1,0],[4,0],[4,3],[1,3]]` and no other blocking footprints
- **WHEN** the model is derived
- **THEN** `blockedRows` is `["#...#", "#...#", "#...#"]`, and the graph contains only columns 1 through 3 and no out-of-grid cells

#### Scenario: Partial plan with unfinished walls
- **GIVEN** a 3 x 2 grid with one 1 x 1 wall at (1,0) and no explicit boundary
- **WHEN** the model is derived
- **THEN** `blockedRows` is `[".#.", "..."]`

### Requirement: Connected components
Walkable cells SHALL be grouped into 4-connected components. Component ids SHALL be `k0, k1, ...` in the order of the first cell of each component in row-major order (smallest `y`, then smallest `x`). Each component SHALL be reported with `size` and `firstCell`.

#### Scenario: Wall splits the floor
- **GIVEN** a 5 x 3 layout with a `wall` at x = 2, y = 0, width 1, height 3
- **WHEN** the model is derived
- **THEN** there are two components: `k0` with size 6 and first cell [0,0], and `k1` with size 6 and first cell [3,0]

### Requirement: Entrance cells
For every element of type `entrance` (in array order) the model SHALL report the entrance cell: the walkable cell whose centre is nearest to the entrance centre `(x + width/2, y + height/2)`, ties broken by the smaller node id, provided that the distance does not exceed `entranceSnapMaxMeters`; otherwise the cell and its component SHALL be null. A layout MAY contain several entrances or none.

#### Scenario: Entrance on free floor
- **GIVEN** a 5 x 5 layout with an `entrance` at (2,4) of size 1 x 1 on free floor
- **WHEN** the model is derived
- **THEN** the entrance cell is [2,4] and its component is `k0`

#### Scenario: Entrance walled in
- **GIVEN** a 6 x 6 layout with a `shelf` at (0,0) of size 4 x 4 and an `entrance` at (1,1) of size 1 x 1
- **WHEN** the model is derived
- **THEN** the entrance cell and component are null

### Requirement: Target elements and shelf access cells
A target element SHALL be a blocking element of type `shelf`, or a blocking element other than `wall` whose `category` has a non-empty part before the first `/`. For each target element in array order the model SHALL report an access cell as follows. The ring is the set of walkable cells 4-adjacent to the element's footprint and not part of it. The element is reachable when the ring contains a cell of a component that contains an entrance cell. The pool is the ring cells in entrance components if there are any, else the whole ring; an empty pool gives a null access cell. If `accessAngle` is finite, the side is `floor((accessAngle mod 360) / 90 + 0.5) mod 4` (round half up) with 0 = top (-y), 1 = right (+x), 2 = bottom (+y), 3 = left (-x), and the preferred cells are the pool cells on that side of the footprint. Without `accessAngle`, or if no pool cell lies on that side, the preferred cells are the pool cells on the long sides of the footprint's bounding box (top and bottom if it is at least as wide as high, otherwise left and right, all four sides for a square); if there are none, the whole pool. The access cell SHALL be the preferred cell whose centre is nearest to the element centre, ties broken by the smaller node id. `candidateCount` SHALL be the number of preferred cells.

#### Scenario: Long side, tie by node id
- **GIVEN** a 5 x 5 layout without entrance with a `shelf` at (1,1) of size 3 x 1 and no `accessAngle`
- **WHEN** the model is derived
- **THEN** the access cell is [2,0] (cells (2,0) and (2,2) are equally near, node id 2 is smaller than 12), `candidateCount` is 6 and `reachable` is false

#### Scenario: Access angle selects the side
- **GIVEN** the same layout with `accessAngle` 180
- **WHEN** the model is derived
- **THEN** the access cell is [2,2]; with `accessAngle` 90 it is [4,1] with `candidateCount` 1

#### Scenario: Shelf behind a wall
- **GIVEN** a 5 x 3 layout with a `wall` at x = 2 (height 3), an `entrance` at (0,1) of size 1 x 1 and a `shelf` at (3,1) of size 1 x 1
- **WHEN** the model is derived
- **THEN** `reachable` is false, the access cell is [3,0] and its component is `k1`

#### Scenario: Reachable side preferred
- **GIVEN** a shelf whose left ring cells lie in the entrance component and whose right ring cells do not
- **WHEN** the model is derived
- **THEN** the access cell lies on the left and `reachable` is true

### Requirement: Aisle segments
The model SHALL segment the walkable cells into aisles. For a walkable cell let `l, r, u, d` be the distance `k` (1 to `aisleReach`) to the first cell on the ray to the left, right, up, down that lies outside the outline or is blocked by an element, or none. `lr` holds if `l` and `r` exist and at least one of the two cells is a blocked cell (not only the outline); `ud` holds likewise for `u` and `d`. The cell is vertical (`V`) if `lr and not ud`, horizontal (`H`) if `ud and not lr`, and if both hold `V` when `l + r <= u + d` else `H`; otherwise it belongs to no aisle. An aisle is a 4-connected set of cells of the same kind. The aisles SHALL be listed in row-major order of their first cells. Its id SHALL be the orientation letter plus the coordinates of its first cell in row-major order (`V<x>_<y>`, `H<x>_<y>`). Per cell width is `l + r - 1` for `V` and `u + d - 1` for `H`. For each aisle the model SHALL report `orientation` (`vertical` or `horizontal`), `cellCount`, `minWidth`, `maxWidth`, `componentId` and `runs` (`[y, x0, x1]` inclusive horizontal runs sorted by `y`, then `x0`). A function `aisle_at(x, y)` SHALL return the id of the aisle containing the cell of the point, or null.

#### Scenario: Two shelf blocks form one vertical aisle
- **GIVEN** a 6 x 5 layout with a `shelf` at (0,0) of size 2 x 5 and a `shelf` at (4,0) of size 2 x 5
- **WHEN** the model is derived
- **THEN** there is exactly one aisle `V2_0` with orientation `vertical`, `cellCount` 10, `minWidth` 2, `maxWidth` 2 and runs `[[0,2,3],[1,2,3],[2,2,3],[3,2,3],[4,2,3]]`, and `aisle_at(3.5, 4.5)` returns `V2_0`

#### Scenario: Open room has no aisle
- **GIVEN** a 6 x 5 layout without elements
- **WHEN** the model is derived
- **THEN** the list of aisles is empty and `aisle_at(3.0, 2.0)` returns null

#### Scenario: Id stays stable when another aisle is added
- **GIVEN** the layout above and a copy with a second shelf pair added in rows below
- **WHEN** both models are derived
- **THEN** the id of the first aisle is `V2_0` in both

### Requirement: Conformance vectors are the contract between implementations
The repository SHALL contain conformance vectors in `spatial/vectors/*.json` with the schema `indooro-spatial-vectors/1` (file fields `schema`, `description`, `params`, `cases`; case fields `id`, `description`, `provenance` (`hand-derived` or `reference-generated`), optional `source`, `layout`, `expected`), a JSON Schema `spatial/vectors/vectors.schema.json`, and at least 20 cases of which at least 15 are hand-derived, covering at least: every blocking type, unrotated fractional and thin elements, rotations of 90 and 45 degrees, a thin wall between cells, a diagonal obstacle, exact edge contact, outside-outline cells, partial plans and clipping at the grid edge, components and unreachable shelves, entrance snapping, `accessAngle` sides, access tie-breaks, aisle detection with widths, an open area, and the layouts `default-layout.json`, `store-layout-current.json` and `spar-markt-layout.json`. `expected` SHALL contain only integers, strings, booleans and null. An implementation of the spatial model in any language SHALL pass every case of every file; a rule change SHALL change vectors and implementations together.

#### Scenario: Reference runs all vectors
- **GIVEN** the repository at the merge commit
- **WHEN** `python3 -I spatial/reference/run_vectors.py --check` runs
- **THEN** it reports every case as passed and exits 0

#### Scenario: Malformed vector file
- **GIVEN** a vector file whose case has no `expected` or an unknown `provenance`
- **WHEN** the schema test runs
- **THEN** the test fails and names the file and the case

#### Scenario: Rule change without vector change
- **GIVEN** a change to the blocking rule in the reference
- **WHEN** `run_vectors.py --check` runs
- **THEN** at least one hand-derived case fails

### Requirement: Reference implementation and CI
A reference implementation in Python using only the standard library SHALL live in `spatial/reference/spatial_model.py` and expose `derive(layout, params)` and `aisle_at(model, x, y)`. The workflow `.github/workflows/spatial-model.yaml` SHALL run the unit tests and the vector check on pull requests to `main` or `eng/integration` and pushes to `main` that touch `spatial/**`, on `ubuntu-latest` with Python 3.12, and SHALL fail when a vector case fails. Generated cases SHALL be regenerated only by `python3 -I spatial/reference/export_cases.py` and SHALL NOT be edited by hand.

#### Scenario: Pull request touches a vector
- **GIVEN** a pull request that edits `spatial/vectors/aisles.json`
- **WHEN** CI runs
- **THEN** the spatial workflow runs and a wrong expectation fails the check

### Requirement: Divergences of existing implementations are recorded
`spatial/DIVERGENCES.md` SHALL list, for the iOS graph builder, the backend readiness evaluator, the editor coverage module, the customer web layout module, the Positioning Lab walkable module, the simulator layout module and the beacon planner, how each currently differs from this specification in blocking types, unrotated footprint, rotated footprint, grid size, entrance handling, access cells and aisles, and which follow-up change adopts the rule. `spatial/reference/compare_legacy.py` SHALL print, per layout JSON in the repository, the number of cells on which the reference and the Swift rule, and the reference and the Java rule (as mirrored by `scripts/beacon-planner/layout.py`), disagree.

> **Status 2026-12-12 — PARTLY MET:** `spatial/DIVERGENCES.md` is stale: it was written on 2026-12-05 and still says the backend and the editor block `anchor` and `poi` and that the Lab and the simulator have not adopted the rule, while `SpatialModel.java`, `admin-ui/src/editor/reachability.ts`, `tools/beacon-lab/src/spatial/spatialModel.ts` and `tools/sim-lab/indooro_sim/spatial.py` exist now; it also says an adoption change will stop `poi` from blocking in iOS, which has not happened. Tracked: none.

#### Scenario: Divergence scan
- **GIVEN** the merged change
- **WHEN** `python3 -I spatial/reference/compare_legacy.py` runs
- **THEN** it lists every layout file with `gridSize` and `elements` and the two difference counts, and exits 0

#### Scenario: Known defect documented
- **GIVEN** a layout with an `anchor` element
- **WHEN** the divergence scan runs
- **THEN** the Java rule differs from the reference on the anchor's cell and `DIVERGENCES.md` names the backend adoption change

