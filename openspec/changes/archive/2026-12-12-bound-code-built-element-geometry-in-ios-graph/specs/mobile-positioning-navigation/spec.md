## ADDED Requirements

### Requirement: Graph building is total for any element geometry and grid size
Building the walkable graph and the shelf access cells (`IndoorGraphBuilder.fromLayout`, `IndoorGraphBuilder.footprintCells`, `ShelfAccessCells`, `LayoutGraphSnapshot`, `NavigationReplay.makeGraph`) SHALL NOT terminate the process for any `Double` or `Int` input. An element whose `x`, `y`, present `width` or present `height` is not finite or has an absolute value above 2000 (`LayoutElement.maxElementMagnitude`), or whose present `rotation` is not finite or whose radians (`rotation` times pi divided by 180) are not finite, SHALL be treated as an element without usable geometry: it SHALL block no cell, SHALL NOT be a shelf target and SHALL NOT be used as the entrance. A finite `rotation` whose radians are finite and any `accessAngle` SHALL be accepted. A grid size converted from `GridSize` or passed as `Int` SHALL be limited to 0 through 1000 per side (NaN gives 0), and a grid of size 0 SHALL give an empty graph. For every layout that satisfies the decode bounds the result SHALL be the same as before this requirement.

#### Scenario: Huge element number
- **GIVEN** an element geometry with `x` = 1e300 (or `-1e300`, `Double.greatestFiniteMagnitude`) given to the footprint computation
- **WHEN** the footprint cells are computed
- **THEN** the result is empty and the process does not terminate

#### Scenario: Huge size inside the grid
- **GIVEN** an element at (2, 2) with `width` 1e300 on a 20 x 20 grid
- **WHEN** the footprint cells are computed
- **THEN** the result is empty (the element has no usable geometry), and an element with `width` 2000 at (0, 0) blocks only cells inside the grid

#### Scenario: Non-finite rotation
- **GIVEN** a layout decoded with a lenient float strategy so that a shelf has `rotation` infinity
- **WHEN** the graph is built
- **THEN** the shelf blocks no cell and the process does not terminate

#### Scenario: Finite rotation that overflows in radians
- **GIVEN** a layout decoded with the default `JSONDecoder` in which a shelf has `rotation` 1.7e308
- **WHEN** the graph is built
- **THEN** the shelf blocks no cell and the process does not terminate

#### Scenario: Huge rotation stays valid
- **GIVEN** a shelf with `rotation` 1e300 and finite size
- **WHEN** the graph is built
- **THEN** the build completes and the blocked cells lie inside the grid

#### Scenario: Grid size from code
- **GIVEN** `GridSize(width: 1e300, height: .nan)`
- **WHEN** `columns` and `rows` are read, as the graph snapshot does for a layout
- **THEN** they are 1000 and 0, and the process does not terminate

#### Scenario: Integer grid out of range
- **GIVEN** `IndoorGraphBuilder.fromLayout(gridWidth: Int.max, gridHeight: -5, elements: [])`
- **WHEN** the graph is built
- **THEN** the graph has no nodes and the process does not terminate

#### Scenario: Valid layouts do not change
- **GIVEN** the golden cell counts and the spatial conformance vectors that passed before this change
- **WHEN** the test suite runs
- **THEN** they pass unchanged
