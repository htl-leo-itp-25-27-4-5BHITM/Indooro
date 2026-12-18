## ADDED Requirements

### Requirement: Non-finite figures are never computed

`scripts/field/positioning_verdict.py` SHALL treat a figure (`epochsWithTruth`, `median`, `p90`, `outageRate`, `jumpRate`) of the baseline or candidate strategy that is `NaN`, `Infinity`, `-Infinity` or an integer too large for a floating-point number like a missing figure. A run with such a figure, or with a non-finite difference, SHALL be rejected with the reason "nicht berechenbar" and SHALL NOT count toward the verdict. When no run is accepted the verdict SHALL be `EXPLORATIV`. The verdict `GLEICHWERTIG` SHALL NOT result from a figure that was not computed.

#### Scenario: NaN candidate figures

- **GIVEN** three measured evaluation runs with 200 epochs, a finite baseline, and `median` and `p90` NaN for the candidate
- **WHEN** `positioning_verdict.evaluate` runs
- **THEN** all three runs are rejected with a reason containing "nicht berechenbar", no run is accepted and the verdict is `EXPLORATIV`

#### Scenario: Infinite figure in either strategy

- **GIVEN** a run whose candidate `p90` is `Infinity`, and another whose baseline `median` is `-Infinity`
- **WHEN** `qualify` runs for each
- **THEN** each returns no run and a reason containing "nicht berechenbar"

#### Scenario: Non-finite epoch count

- **GIVEN** a run whose `epochsWithTruth` is NaN
- **WHEN** `qualify` runs
- **THEN** the run is rejected and does not count

#### Scenario: Integer beyond the float range

- **GIVEN** a run whose candidate `median` is the JSON integer `1` followed by 400 zeros
- **WHEN** `qualify` runs
- **THEN** it returns no run and a reason containing "nicht berechenbar" and raises no exception

#### Scenario: Legacy schema is covered

- **GIVEN** three measured `indooro-position-comparison/1` runs whose `engine` figures are NaN
- **WHEN** `positioning_verdict.evaluate` runs
- **THEN** no run is accepted and the verdict is `EXPLORATIV`

#### Scenario: Finite input is unchanged

- **GIVEN** three runs with identical finite figures
- **WHEN** `positioning_verdict.evaluate` runs
- **THEN** the verdict is `GLEICHWERTIG` as before
