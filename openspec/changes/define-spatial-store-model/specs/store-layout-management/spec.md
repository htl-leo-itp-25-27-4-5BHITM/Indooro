## MODIFIED Requirements

### Requirement: Layout grid and scale are explicit
The system SHALL treat the store map as a grid/vector layout with real-world scale metadata sufficient for positioning and route calculation. The scale is the convention defined by `spatial-store-model`: one layout unit is one metre, the origin is the top left corner, x grows to the right and y grows downwards; the layout JSON SHALL NOT carry a separate scale field, and implementations SHALL NOT assume any other unit.

#### Scenario: Layout is loaded by mobile app
- **GIVEN** a layout JSON contains `gridSize` and positioned elements
- **WHEN** the mobile app loads the layout
- **THEN** it can derive map bounds and route graph coordinates from that layout

#### Scenario: Physical scale is needed
- **GIVEN** route distance, beacon accuracy, or AR alignment depends on map units
- **WHEN** a future change changes grid scale
- **THEN** it must document the relationship between map units and real metres

#### Scenario: Distance in metres from layout units
- **GIVEN** two points (2.5, 1.5) and (5.5, 5.5) of one layout
- **WHEN** a client reports their distance
- **THEN** it reports 5.0 m without applying a scale factor

### Requirement: Layout objects include routable access semantics
The layout model SHALL allow blocked physical objects such as shelves and walls to remain separate from walkable aisles and access points used for navigation. Walkable cells, aisles and the access cell of a target shelf SHALL be derived from the layout by the rules of `spatial-store-model`; they SHALL NOT be stored in the layout JSON.

#### Scenario: Product maps to shelf slot
- **GIVEN** a product layout code resolves to a shelf, segment, compartment, or slot
- **WHEN** the route target is calculated
- **THEN** the route target is placed at a nearby walkable access point rather than inside the blocked shelf geometry

#### Scenario: Shelf has access angle metadata
- **GIVEN** a layout element includes `accessAngle` or equivalent access metadata
- **WHEN** navigation target placement uses that element
- **THEN** the app can choose the aisle-facing approach side more accurately

#### Scenario: Access cell is derived, not stored
- **GIVEN** a layout JSON with shelves and no stored graph or access data
- **WHEN** any client derives the access cell of a shelf with the `spatial-store-model` rules
- **THEN** all clients obtain the same cell as the conformance vectors state
