# ops-script-tests Specification

## Purpose
Defines that the tests of the operations scripts load under both unittest discovery forms and that compose files carry no obsolete `version` key. Implemented in `scripts/ops/tests`.
## Requirements
### Requirement: Ops script tests load under both discovery forms
Every test module in `scripts/ops/tests/` SHALL be loadable by `python3 -I -m unittest discover scripts/ops` and by `python3 -I -m unittest discover -s scripts/ops/tests -p 'test_*.py'`, run from the repository root, and both forms SHALL run the same set of tests with zero import errors. CI SHALL run both forms.

#### Scenario: Tests directory form
- **GIVEN** a checkout of the repository
- **WHEN** `python3 -I -m unittest discover -s scripts/ops/tests -p 'test_*.py'` runs from the repository root
- **THEN** it prints `Ran 203 tests` (or the current total) and `OK`, and no `ModuleNotFoundError` appears

#### Scenario: Both forms agree
- **GIVEN** a checkout of the repository
- **WHEN** both discovery forms run from the repository root
- **THEN** the reported test counts are equal

#### Scenario: New test module with a bare import
- **GIVEN** a new `scripts/ops/tests/test_new.py` that imports a script without adding `scripts/ops` to `sys.path`
- **WHEN** CI runs the tests directory form
- **THEN** the step fails with a `ModuleNotFoundError` naming the module

### Requirement: Compose files carry no obsolete version key
Compose files in the repository root and in `scripts/ops/` SHALL NOT contain a top-level `version` key, and a unit test in `scripts/ops/tests/test_safety.py` SHALL fail when one is present.

#### Scenario: Obsolete key present
- **GIVEN** a compose file whose first line is `version: "3.9"`
- **WHEN** the safety tests run
- **THEN** the compose test fails and names the file

#### Scenario: No warning
- **GIVEN** `docker-compose.yml` without a `version` key and Docker Compose v2 or later installed
- **WHEN** `docker compose -f docker-compose.yml config --no-interpolate -q` runs
- **THEN** its output does not contain the text `is obsolete`

