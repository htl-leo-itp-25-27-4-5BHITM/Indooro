## ADDED Requirements

### Requirement: Aisle label lookup is total

`aisleLabelAt(model, x, y)` SHALL return an integer for every input. It SHALL return `0` when `x` or `y` is not a finite number (`NaN`, `Infinity`, `-Infinity`) and when the cell of the point lies outside the grid. Callers SHALL NOT need their own guard for non-finite coordinates.

#### Scenario: NaN coordinate is in no aisle

- **GIVEN** a derived aisle model of a layout with one aisle and a point inside that aisle
- **WHEN** `aisleLabelAt` is called with `x` NaN and a valid `y`, and again with a valid `x` and `y` NaN
- **THEN** both calls return `0` (not `undefined`) and `aisleAt` returns `null`

#### Scenario: Infinite coordinate is in no aisle

- **GIVEN** the same model
- **WHEN** `aisleLabelAt` is called with `Infinity` or `-Infinity` in either coordinate
- **THEN** each call returns `0`

#### Scenario: Finite input is unchanged

- **GIVEN** the same model and a point inside the aisle
- **WHEN** `aisleLabelAt` is called with its coordinates
- **THEN** it returns the same non-zero label as before the change
