## ADDED Requirements

### Requirement: Elements without usable geometry block no cell
When the iOS app builds the walkable graph and the shelf access cells from a layout, an element whose `x` or `y` is not finite, or whose present `width` or `height` is not finite or not greater than 0, SHALL be ignored: it SHALL block no cell, it SHALL NOT be a shelf target of the access cells, and an `entrance` element of this kind SHALL NOT be used to find the entrance cell. An absent `width` or `height` SHALL count as 1. A positive size SHALL keep blocking at least one cell as before (`max(1, ceil(size))` cells for unrotated elements). The same rule SHALL apply to elements with and without `rotation`. The debug list of unreachable shelves SHALL NOT contain such an element. This requirement takes precedence over the blocking rule of "Walkable graph is derived from the layout grid" (every element except `beacon` and `entrance`) for these elements.

#### Scenario: Zero width and negative height are ignored
- **GIVEN** a 6 x 1 layout with shelves at (1,0) with `width` 0, at (3,0) without size and at (5,0) with `height` -1
- **WHEN** the graph is built
- **THEN** only cell 3 is blocked (`...#..`), the free cells form the components of size 3 (first cell [0,0]) and 2 (first cell [4,0]), and the shelves at x=1 and x=5 are not targets of the access cells

#### Scenario: Small positive size still blocks one cell
- **GIVEN** a wall at (2,0) with `width` 0.01 and `height` 3 on a 5 x 3 grid
- **WHEN** the graph is built
- **THEN** the cells (2,0), (2,1) and (2,2) are blocked

#### Scenario: Rotation does not change the rule
- **GIVEN** a shelf with `width` 0 and `rotation` 45, and the same shelf without `rotation`
- **WHEN** the graph is built for each
- **THEN** neither shelf blocks a cell

#### Scenario: Entrance of zero size
- **GIVEN** an `entrance` element with `width` 0 next to a free cell
- **WHEN** the access cells are derived
- **THEN** no entrance cell is found for it and no component becomes reachable through it

#### Scenario: Conformance vector
- **GIVEN** the vector `invalid-size-ignored-and-missing-size`
- **WHEN** the Swift conformance runners derive grid, blocked rows, components and targets
- **THEN** the case matches the expected values and is not listed as a known divergence
