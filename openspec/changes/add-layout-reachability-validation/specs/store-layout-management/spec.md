## ADDED Requirements

### Requirement: Readiness reports shelves that cannot be reached from the entrance
The readiness evaluator SHALL derive the walkable components of the active layout with the rule of the capability `spatial-store-model` on a 1 m cell grid, SHALL label them by breadth-first search over 4-connected walkable cells in row-major scan order (ids `C1`, `C2`, …), and SHALL define the reference set as the components that contain a walkable cell inside an entrance footprint expanded by one cell (the largest component, lowest id on ties, when the layout has no entrance). For every shelf (element that is neither `beacon` nor `entrance` and has a category base) whose walkable cells adjacent to its footprint contain no cell of the reference set, or that has none, the report SHALL contain one finding `SHELF_UNREACHABLE` with severity BLOCKING, `elementId` and `layoutCode` of the shelf and a `location`. The result SHALL NOT depend on element order in the layout document.

#### Scenario: Shelf enclosed by other shelves
- **GIVEN** a 12 × 12 m layout with one entrance at the bottom edge and a shelf `110/1` whose four sides are covered by other shelves or walls
- **WHEN** the readiness report is evaluated
- **THEN** it contains a BLOCKING finding `SHELF_UNREACHABLE` for the shelf `110/1` and the status is RED

#### Scenario: Wall splits the store
- **GIVEN** a full-height wall at x = 10 with the entrance on the left side and shelves on both sides
- **WHEN** the readiness report is evaluated
- **THEN** every shelf on the right side has a BLOCKING `SHELF_UNREACHABLE` finding and no shelf on the left side has one

#### Scenario: Order independence
- **GIVEN** the same layout with its `elements` array reversed
- **WHEN** the readiness report is evaluated
- **THEN** the set of findings (code, severity, elementId, location) is identical

### Requirement: Readiness reports isolated walkable regions
The report SHALL contain one finding `WALKABLE_DISCONNECTED` per walkable component that is not in the reference set and has at least `minIsolatedRegionCells` cells (provisional value 9, resource `readiness/reachability-rule.json`). Its severity SHALL be BLOCKING when the component contains the access cell of at least one target shelf (a shelf matched by at least one own product), otherwise WARNING. Its `location` SHALL give the component centroid, bounds and component id. Components with fewer cells SHALL NOT be reported.

#### Scenario: Region with a target shelf
- **GIVEN** an isolated 4 × 4 m region that contains the access cell of a shelf that a product points to
- **WHEN** the report is evaluated
- **THEN** `WALKABLE_DISCONNECTED` is BLOCKING and names the region centroid and bounds

#### Scenario: Empty region outside the building
- **GIVEN** a wall ring around the store and a 20 × 3 m walkable strip of grid margin outside the ring that holds no shelf
- **WHEN** the report is evaluated
- **THEN** it contains a WARNING `WALKABLE_DISCONNECTED` for the strip and no BLOCKING finding because of it

#### Scenario: Three-cell pocket
- **GIVEN** a walkable pocket of 3 cells enclosed by walls and holding no shelf access cell
- **WHEN** the report is evaluated
- **THEN** no `WALKABLE_DISCONNECTED` finding exists for it

### Requirement: Readiness reports a disconnected entrance and unreachable checkouts
The report SHALL contain a BLOCKING finding `ENTRANCE_NOT_CONNECTED` with the entrance as `elementId`, evaluated per entrance, when the entrance footprint expanded by one cell has no walkable cell, or when the components of that expanded footprint contain no walkable cell adjacent to any shelf although another component does. A `checkout` element whose adjacent walkable cells contain no cell of the reference set SHALL produce a WARNING `CHECKOUT_NOT_CONNECTED`. A layout without an entrance SHALL NOT produce `ENTRANCE_NOT_CONNECTED` (the existing `ENTRANCE_COUNT` finding applies).

#### Scenario: Entrance opens into a shelf
- **GIVEN** an entrance whose every neighbouring cell is covered by a shelf
- **WHEN** the report is evaluated
- **THEN** `ENTRANCE_NOT_CONNECTED` is BLOCKING for that entrance

#### Scenario: Checkout behind a counter
- **GIVEN** a checkout element whose adjacent cells are all blocked
- **WHEN** the report is evaluated
- **THEN** `CHECKOUT_NOT_CONNECTED` is WARNING and the checkout id is the `elementId`

### Requirement: Readiness warns about corridors narrower than the minimum aisle width
The evaluator SHALL rasterise blocking elements on a 0.25 m sub-raster with the blocking rule of `spatial-store-model`, SHALL compute for every free sub-cell the contiguous free run lengths in its row and column (grid border counts as blocked), and SHALL treat a sub-cell as narrow when the shorter run is below `minAisleWidthM` (provisional 1.0 m) and the longer run is at least 2.0 m. Narrow sub-cells SHALL be grouped by 4-connectivity; each group of at least 16 sub-cells of which at least one member has a 1 m parent cell, or a 4-neighbour of it, in the reference set SHALL produce one WARNING `AISLE_TOO_NARROW` with centroid, bounds and the ids (at most 10, ascending) of the touching blocking elements. The check SHALL be skipped, with `reachability.aisleWidthComputed=false`, when the grid has more than 250 000 m².

#### Scenario: Gap of 0.6 m between two shelf rows
- **GIVEN** two parallel shelf blocks 6 m long with a 0.6 m gap that is part of the walkable region
- **WHEN** the report is evaluated
- **THEN** it contains one WARNING `AISLE_TOO_NARROW` whose bounds cover the gap

#### Scenario: Normal 2 m aisle
- **GIVEN** the 2 m aisles of `default-layout.json`
- **WHEN** the report is evaluated
- **THEN** no `AISLE_TOO_NARROW` finding exists

### Requirement: Readiness warns when the designated access side of a shelf is blocked
When a shelf has walkable adjacent cells in the reference set and carries an `accessAngle`, and the walkable cells on the side named by `accessAngle` (0 top, 1 right, 2 bottom, 3 left after rounding to the nearest 90 degrees, as in `spatial-store-model`) contain no cell of the reference set (the side is blocked, lies on the grid edge or only touches an isolated region), the report SHALL contain a WARNING `SHELF_ACCESS_BLOCKED` for the shelf. The access cell of `spatial-store-model` falls back to another side in that case and is therefore never missing, so the finding is decided from the designated side, not from the access cell. A shelf with no walkable adjacent cell in the reference set SHALL get only `SHELF_UNREACHABLE`. A shelf without `accessAngle` SHALL NOT get this finding.

#### Scenario: accessAngle points into a wall
- **GIVEN** a shelf with `accessAngle` toward a wall and a free aisle on the opposite side
- **WHEN** the report is evaluated
- **THEN** it contains WARNING `SHELF_ACCESS_BLOCKED` and no `SHELF_UNREACHABLE` for that shelf

### Requirement: Reachability findings carry element ids and coordinates
Every reachability finding SHALL carry the optional field `location` with `x`, `y` (metres, 1 unit = 1 m, origin top-left, y down, rounded to 0.1), `bounds` (`minX`, `minY`, `maxX`, `maxY`), `elementIds` and `componentId` (null when not a region). The report SHALL carry `reachability` with `computed`, `aisleWidthComputed`, `cellSizeMeters`, `componentCount`, `referenceComponentIds` and `isolatedRegions`. Existing finding fields, the 20 existing codes and their severities SHALL NOT change; clients that ignore `location` and `reachability` SHALL keep working.

#### Scenario: Location of a shelf finding
- **GIVEN** an unreachable shelf at x 10, y 8 with width 5 and height 1
- **WHEN** the report is evaluated
- **THEN** the finding has `location.x` 12.5, `location.y` 8.5, bounds 10/8/15/9 and `elementIds` containing the shelf id

#### Scenario: Old client
- **WHEN** a client that only reads `severity`, `code` and `message` calls the readiness endpoint
- **THEN** it still receives them unchanged for every finding

### Requirement: Reachability analysis is bounded and states when it did not run
The analysis SHALL visit each cell a constant number of times (time and memory linear in the cell count) and SHALL run only for grids of 1 to 1 000 000 cells. For a missing grid, a grid smaller than 1 m in one edge or more than 1 000 000 cells the report SHALL set `reachability.computed=false`, SHALL contain a WARNING `REACHABILITY_NOT_COMPUTED` and SHALL NOT contain any other reachability finding. A report with `computed=false` SHALL NOT be presented as "no reachability problems".

#### Scenario: Oversized grid
- **GIVEN** an active layout with a 1001 × 1000 grid
- **WHEN** the report is evaluated
- **THEN** `reachability.computed` is false and `REACHABILITY_NOT_COMPUTED` is present

#### Scenario: Time bound
- **GIVEN** a generated 1000 × 1000 layout with 5000 elements
- **WHEN** the analysis runs in the unit test
- **THEN** it completes within the budget recorded in the test (provisional 2 s on the CI runner)

### Requirement: Save and activation responses carry reachability findings without blocking
`POST /api/stores/{storeId}/layout/versions` and `POST /api/stores/{storeId}/layout/versions/{layoutId}/activate` SHALL return the reachability findings of the saved or activated version in the optional response field `reachability` (`computed`, `findings`). Findings SHALL be computed without a product list, so `WALKABLE_DISCONNECTED` has severity WARNING there. Reachability findings SHALL NOT cause save or activation to fail; existing validation errors keep their behaviour.

#### Scenario: Activation with an unreachable shelf
- **GIVEN** a valid layout in which one shelf is enclosed
- **WHEN** an admin activates it
- **THEN** the response is 200 with `status` ACTIVE and `reachability.findings` contains `SHELF_UNREACHABLE`

#### Scenario: Draft save
- **WHEN** a draft with an isolated region is saved with `activate=false`
- **THEN** the response carries the same findings and the draft is stored

### Requirement: Reachability rule is checked by shared conformance vectors
The file `spatial/vectors/reachability.json` SHALL contain the rule values and cases (layout, target shelf ids, expected findings) and SHALL be executed by a Java test and a TypeScript test; both SHALL fail when a finding code, severity, element id or rounded location differs. The values in `readiness/reachability-rule.json` SHALL equal the `rule` block of the vector file.

#### Scenario: Divergence between implementations
- **GIVEN** a case in which an exact rotated rectangle leaves a 1 m gap that its bounding box would close
- **WHEN** the Java and TypeScript tests run
- **THEN** both report no `SHELF_UNREACHABLE` for the shelf behind the gap

### Requirement: Editor shows reachability as an overlay
The layout editor SHALL compute the same findings client-side from the current draft (debounced, in a worker, with the same limits) and SHALL show unreachable shelves, isolated regions and narrow corridors as an overlay that can be switched off, plus a panel that lists the findings with element, coordinates and severity. Findings SHALL be distinguishable without colour (label and pattern). When the analysis does not run because of the limits the panel SHALL say "Erreichbarkeit nicht berechnet". Selecting a finding SHALL select and centre its element or region.

#### Scenario: Closing an aisle
- **GIVEN** the editor shows the demo layout
- **WHEN** the user drags a shelf so that it closes an aisle and encloses another shelf
- **THEN** the panel lists `SHELF_UNREACHABLE` for the enclosed shelf within 1 s and the overlay marks it

#### Scenario: Link from the readiness page
- **GIVEN** a readiness finding with an element id
- **WHEN** the user follows "Im Editor öffnen"
- **THEN** the editor opens with that element selected (`elementId` URL parameter)

### Requirement: Readiness page shows reachability findings
The admin readiness page SHALL list the new codes with German texts, group them under a heading "Erreichbarkeit", show `location` as "x ≈ 12,5 m, y ≈ 8,5 m", and SHALL show "Erreichbarkeit nicht berechnet" instead of "keine Probleme" when `reachability.computed` is false.

#### Scenario: Unreachable shelf on the page
- **GIVEN** a report with `SHELF_UNREACHABLE` for shelf `520/1`
- **WHEN** the page renders
- **THEN** the group "Erreichbarkeit" lists the shelf with its coordinates and a link to the editor
