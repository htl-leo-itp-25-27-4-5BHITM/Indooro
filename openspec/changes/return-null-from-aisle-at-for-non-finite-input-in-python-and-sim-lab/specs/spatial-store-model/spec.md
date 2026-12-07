## ADDED Requirements

### Requirement: aisle_at is total for non-finite input
The function `aisle_at(x, y)` of the requirement "Aisle segments" SHALL return null when `x` or `y` is NaN, positive infinity or negative infinity, in every implementation of the spatial model (reference, simulator port, TypeScript lab). It SHALL NOT raise an error for any numeric input. For finite input the result SHALL be unchanged. Because JSON cannot hold NaN or infinity, this rule SHALL be proved by a unit test in each implementation and not by a conformance vector.

#### Scenario: NaN coordinate
- **GIVEN** a model with the aisle `V2_0` (two shelf blocks, as in the aisle vector `aisles`)
- **WHEN** `aisle_at(model, NaN, 4.5)` or `aisle_at(model, 3.5, NaN)` is called
- **THEN** the result is null and no error is raised

#### Scenario: Infinite coordinate
- **GIVEN** the same model
- **WHEN** `aisle_at(model, Infinity, 4.5)` or `aisle_at(model, 3.5, -Infinity)` is called
- **THEN** the result is null and no error is raised

#### Scenario: Finite input is unchanged
- **GIVEN** the same model
- **WHEN** `aisle_at(model, 3.5, 4.5)` is called
- **THEN** the result is `V2_0`
