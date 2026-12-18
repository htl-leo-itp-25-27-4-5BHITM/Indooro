## ADDED Requirements

### Requirement: Editor previews the route between two points of the draft
The layout editor in store mode SHALL offer a read-only route preview, off by default, that draws the route between a chosen start and a chosen end on the open draft. The route SHALL be computed on the walkable grid of the spatial model (`spatial-store-model`) with the search rule of the mobile app: 4-neighbour moves of cost 1.0 per cell, a turn penalty of 1.5 for every change of direction, the heuristic of straight-line distance, and ties decided by total estimate, then cost so far, then node id, then direction. The preview SHALL show the route as a path through cell centres with the markers "A" (start) and "B" (end), its length in metres (number of steps) and its number of turns. The preview SHALL NOT change the layout document, the undo history or the dirty state, and SHALL NOT be shown in legacy (global) mode.

#### Scenario: Route around a shelf block
- **GIVEN** a draft with a shelf block between the entrance and a target shelf, and a free aisle around the block
- **WHEN** the operator enables the preview and chooses the entrance as start and the target shelf as end
- **THEN** the editor draws a path that avoids every blocked cell and shows its length and number of turns

#### Scenario: Preview does not touch the draft
- **GIVEN** an unmodified draft
- **WHEN** the operator enables the preview and picks start and end
- **THEN** the draft stays unmodified, undo is not available and saving is not offered as changed

#### Scenario: Same rule as the app on a tie
- **GIVEN** an open room where several shortest paths with the same turn count exist
- **WHEN** the route is computed twice on the same input, once with the elements in reverse order
- **THEN** both runs return the same path

### Requirement: Route endpoints are entrances, targets or clicked points
A start or end SHALL be one of: an entrance element (its entrance cell), a target element (its access cell as defined by the spatial model), or a point picked on the canvas (snapped to the nearest walkable cell centre, ties to the smaller node id, accepted only within 2.0 m). The operator SHALL be able to choose entrance and target endpoints from a list without a pointer. When the cell of an endpoint does not exist, the preview SHALL name the reason in German instead of drawing a route: the entrance is not on walkable ground, the element has no walkable access, or no walkable area is near the picked point. When an endpoint element is deleted from the draft, the endpoint SHALL be cleared and the panel SHALL say so. With several entrances the operator SHALL choose; with exactly one entrance it SHALL be the default start.

#### Scenario: Keyboard-only selection
- **GIVEN** the preview is enabled and the pointer is not used
- **WHEN** the operator chooses a start and an end from the lists in the panel
- **THEN** the route is computed and the result line is announced

#### Scenario: Picked point far from walkable cells
- **GIVEN** a draft with a large wall area
- **WHEN** the operator picks a point more than 2.0 m from any walkable cell centre
- **THEN** no route is drawn and the panel says that no walkable area is near

#### Scenario: Endpoint element deleted
- **GIVEN** the end is a shelf
- **WHEN** the operator deletes that shelf
- **THEN** the end is cleared, the route disappears and the panel says that the end element no longer exists

### Requirement: Missing routes are stated explicitly
When no walkable path exists between the two cells, the preview SHALL show "Kein Weg zwischen A und B" with a hint on blocked aisles and SHALL NOT draw any path. When start and end are in the same cell the preview SHALL state that and draw no path. When the analysis does not run (layout above the cell limit of the reachability analysis, worker failure) the preview SHALL say "Route nicht berechnet" or "Routenvorschau nicht verfügbar" and SHALL NOT claim that no route exists.

#### Scenario: Target walled in
- **GIVEN** a target shelf enclosed by walls and other shelves
- **WHEN** it is chosen as the end
- **THEN** the panel shows "Kein Weg zwischen A und B" and no path is drawn

#### Scenario: Layout above the limit
- **GIVEN** a layout whose grid exceeds the limit of the reachability analysis
- **WHEN** the preview is enabled
- **THEN** the panel shows "Route nicht berechnet" and does not show "Kein Weg"

### Requirement: Targets that cannot be reached from the start are listed
The preview SHALL list the target elements whose access cell is missing or lies in a different connected region than the start cell, with label and layout code, and SHALL mark them on the canvas with a dashed outline. The list SHALL be distinguishable without colour. The list SHALL be empty with the text "Alle Ziele erreichbar" when every target is reachable from the start. This list SHALL NOT change readiness findings.

#### Scenario: Region cut off by a wall
- **GIVEN** a wall that splits the floor and two target shelves behind it
- **WHEN** the start is the entrance on the other side
- **THEN** both shelves are listed as "nicht erreichbar" and outlined dashed

#### Scenario: Everything reachable
- **GIVEN** the demo layout with an open aisle system
- **WHEN** the start is its entrance
- **THEN** the panel shows "Alle Ziele erreichbar"

### Requirement: The preview follows the draft and is never stale
The shown route and list SHALL always belong to the current elements (including a drag in progress) and the current endpoints. While a new result is computed, the old path SHALL NOT be displayed as current; the panel SHALL show "wird berechnet". Large layouts SHALL be computed off the main thread with at most one request in flight, and replies for superseded inputs SHALL be dropped.

#### Scenario: Closing the aisle
- **GIVEN** a route through an aisle is shown
- **WHEN** the operator moves a shelf so that the aisle is closed
- **THEN** the old path disappears and either a new path or "Kein Weg zwischen A und B" is shown for the new geometry

#### Scenario: Fast drag
- **GIVEN** a large layout
- **WHEN** the operator drags an element and several inputs follow quickly
- **THEN** only the result for the last input is shown

### Requirement: The route rule is checked by a shared fixture
The repository SHALL contain `admin-ui/src/editor/fixtures/route-preview-vectors.json` with the schema name `indooro-route-preview-vectors/1`, at least eight hand-derived cases (open room straight and diagonal, detour, one-cell gap, enclosed target, same cell, start on a blocked cell, a tie), each with expected status, length, turns, cost, and a path only where the minimum-cost path is unique. The TypeScript module SHALL pass every case in `npm test`. A rule change SHALL change the fixture and the module together.

#### Scenario: Fixture runs in CI
- **GIVEN** the merged change
- **WHEN** `npm test` runs in `admin-ui`
- **THEN** every case of the fixture passes

#### Scenario: Wrong expectation fails
- **GIVEN** a changed turn penalty in the module
- **WHEN** `npm test` runs
- **THEN** at least one case fails and names its id
