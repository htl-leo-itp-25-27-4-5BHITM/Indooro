## ADDED Requirements

### Requirement: Planner changes run the simulation-lab checks that consume the planner
The workflow `.github/workflows/sim-lab.yaml` SHALL list the beacon planner folder (`scripts/beacon-planner/**`) and the default coverage rule (`backend/indooro_server/src/main/resources/readiness/coverage-rule.json`) in the `paths:` of both its `push` and its `pull_request` trigger, so that a change to the planner or its rule runs `pytest tools/sim-lab/tests`, including the corpus check that regenerates the committed store-family plans. A test SHALL derive the planner path (`PLANNER_REL` of `indooro_sim.bench.families`) and the rule path (`DEFAULT_RULE` of `indooro_sim.optimize.candidates`) from the code and fail if a path list does not cover them.

#### Scenario: Planner module edit starts the lab run
- **GIVEN** the `paths:` lists of `sim-lab.yaml`
- **WHEN** the test checks `scripts/beacon-planner/selection.py` (an import of `plan.py`) against both lists
- **THEN** it is covered by the entry `scripts/beacon-planner/**` in `push` and in `pull_request`

#### Scenario: Rule file edit starts the lab run
- **GIVEN** the `paths:` lists of `sim-lab.yaml`
- **WHEN** the test checks `DEFAULT_RULE` of `indooro_sim.optimize.candidates`
- **THEN** the same relative path is an entry in both lists

#### Scenario: Filter removed
- **GIVEN** a copy of `sim-lab.yaml` without the `scripts/beacon-planner/**` line in `pull_request.paths`
- **WHEN** the coverage function of the test runs on that text
- **THEN** it reports the uncovered path and the event name
