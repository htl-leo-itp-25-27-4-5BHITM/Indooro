## ADDED Requirements

### Requirement: Results CSV labels the aisle figure

The results CSV (`resultsToCsv`, also the headless CLI `--format csv`) SHALL contain a column `aisle_label` directly after the aisle figure columns whenever at least one result has an aisle figure. For a result with an aisle figure the cell SHALL contain the origin label of the run and the words "Lab-Näherung". For a result without one the cell SHALL be empty. When no result has an aisle figure, the header and the rows SHALL be identical to the format without aisle columns.

#### Scenario: Simulated run is labelled in the CSV

- **GIVEN** a result with origin `simulated` and an aisle figure
- **WHEN** the results CSV is produced, with or without `runs`
- **THEN** the header ends with `aisle_label` and the row cell for it is `SIMULIERT · Lab-Näherung`
- **AND** the number of cells in the row equals the number of header columns

#### Scenario: Mixed list leaves the label empty without a figure

- **GIVEN** one result with an aisle figure and one without
- **WHEN** the results CSV is produced
- **THEN** the row without the figure has an empty `aisle_label` cell and the same cell count as the header

#### Scenario: Header without aisle is unchanged

- **GIVEN** results none of which has an aisle figure
- **WHEN** the results CSV is produced
- **THEN** the header contains no column starting with `aisle` and ends with `config_hash` (or `origin_label` when `runs` is given)

#### Scenario: Unknown origin is quoted

- **GIVEN** a result with origin `unknown` and an aisle figure
- **WHEN** the results CSV is produced
- **THEN** the `aisle_label` cell is a quoted CSV cell that contains "Lab-Näherung" and parses back to one cell
