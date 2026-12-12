# ci-test-gates Specification

## Purpose
Defines the CI rules that every automated test suite is run by a workflow or exempt with a reason (`.github/test-inventory.json`, `scripts/ci/check_test_inventory.py`), that script and legacy admin suites run in CI, and that coverage reports are produced without gating. Implemented in `.github/workflows` and `scripts/ci`.
## Requirements
### Requirement: Every automated test suite is run by CI or exempt with a reason
The repository SHALL contain a machine-readable test inventory `.github/test-inventory.json` that assigns every committed automated test file (Python `test_*.py`, JavaScript and TypeScript `*.test.*` and `*.spec.*`, Java `*Test.java` and `*IT.java` under `src/test/java`, Swift `*Tests.swift`) to a suite with a workflow file and a command, or to an exempt entry with a written reason of at least 20 characters. A checker `scripts/ci/check_test_inventory.py` SHALL fail with exit code 1 and name the cause when a test file has no suite or exempt entry, when a suite command does not occur literally in its workflow file, when a prefix matches no test file, or when an exempt entry has no valid reason. The checker SHALL run in CI on every pull request that touches test files, the inventory or workflows.

#### Scenario: New test file without a suite
- **GIVEN** a committed file `scripts/newtool/test_newtool.py` and no inventory prefix that covers it
- **WHEN** `python3 -I scripts/ci/check_test_inventory.py` runs
- **THEN** it exits with 1 and prints the path `scripts/newtool/test_newtool.py` and the message that no suite or exempt entry covers it

#### Scenario: Command missing from the workflow
- **GIVEN** a suite whose command text is not contained in its workflow file
- **WHEN** the checker runs
- **THEN** it exits with 1 and names the suite id, the workflow file and the command

#### Scenario: Stale entry
- **GIVEN** a suite prefix that matches no committed test file
- **WHEN** the checker runs
- **THEN** it exits with 1 and names the prefix

#### Scenario: Exempt entry needs a reason
- **GIVEN** an exempt entry with an empty or shorter than 20 characters reason
- **WHEN** the checker runs
- **THEN** it exits with 1 and names the prefix

#### Scenario: Repository is consistent
- **WHEN** the checker runs on the committed repository state
- **THEN** it exits with 0

### Requirement: Script and legacy admin suites run in CI
CI SHALL run, on pull requests to `main` and `eng/integration` that change the watched paths, the Python suites in `scripts/beacon-planner`, `scripts/pilot-eval` and `scripts/pilot-data`, and the legacy admin Node suite `backend/indooro_server/src/test/js/*.test.mjs` after the root dependency install and the existing `admin:build` check. A failing test SHALL fail the job. No step of these jobs SHALL use `continue-on-error` or a command suffix that ignores the exit code.

#### Scenario: Planner test fails
- **GIVEN** a change that breaks a case in `scripts/pilot-eval/test_metrics.py`
- **WHEN** the `python-scripts` job runs the pilot-eval entry
- **THEN** the job is red and the coverage report step still runs and uploads its artifact

#### Scenario: Beacon-planner test fails
- **GIVEN** a change that breaks a case in `scripts/beacon-planner/test_planner.py`
- **WHEN** the `python-scripts` job runs the beacon-planner entry
- **THEN** the job is red; no coverage step runs for this entry because the local module `coverage.py` shadows the PyPI package

#### Scenario: Beacon-planner suite is green on the committed layout
- **WHEN** `python3 -I -m unittest discover -s scripts/beacon-planner -p 'test_*.py'` runs on a clean checkout
- **THEN** all cases pass and none is skipped because of a missing layout file

#### Scenario: Missing layout fixture is reported once
- **GIVEN** the demo layout file is moved without updating the test
- **WHEN** the suite is imported
- **THEN** the test module fails at import with a message naming the missing path, instead of failing ten cases with tracebacks

#### Scenario: Legacy admin tests run with their dependencies
- **WHEN** the `legacy-admin-node` job runs
- **THEN** the root `npm ci` has completed before the tests, so `admin-smoke-contract.test.mjs` finds `ajv`

### Requirement: Coverage reports are produced and never gate
CI SHALL produce coverage reports for the backend (JaCoCo HTML and XML from `mvn -B verify`), for the `node --test` suites of `admin-ui` and the legacy admin tests, for the vitest suites of `pilot-showcase` and `tools/beacon-lab`, and for the Python suites `scripts/pilot-eval` and `scripts/pilot-data`, and SHALL upload them as workflow artifacts. Coverage SHALL NOT be enforced: no threshold, no minimum, no step that fails on a percentage. Existing test steps SHALL remain unchanged in command and failure behaviour; coverage runs are additional steps. Reports SHALL be described as line or branch coverage of the named component only, and a report for one component SHALL NOT be presented as coverage of another.

#### Scenario: Backend report is uploaded
- **WHEN** `backend-test` in `ci.yaml` finishes, whether tests passed or failed
- **THEN** an artifact `backend-jacoco` holds `target/site/jacoco` (or a warning is logged when the directory does not exist)

#### Scenario: Low coverage does not fail the build
- **GIVEN** all tests pass and a component reports low coverage
- **WHEN** the coverage step finishes
- **THEN** the step and the job are green

#### Scenario: Existing gate unchanged
- **WHEN** the diff of `.github/workflows/ci.yaml` and `.github/workflows/beacon-lab.yaml` is reviewed
- **THEN** it contains only added steps and no removed or modified existing `run:` command, `if:` condition or `needs:` entry

### Requirement: Coverage tooling is pinned, free and development-only
Coverage tools SHALL be pinned to exact versions: `@vitest/coverage-v8` equal to the resolved `vitest` version of the project, and `coverage` for Python installed only inside CI jobs. No coverage tool SHALL require an account, a token or a paid service, and none SHALL be added to the backend runtime or the shipped web bundles.

#### Scenario: Vitest coverage package matches vitest
- **WHEN** `npm ls vitest @vitest/coverage-v8` runs in `pilot-showcase` and in `tools/beacon-lab`
- **THEN** both packages show the same version in each project

#### Scenario: Bundle unchanged
- **WHEN** `npm run build` and `npm run check:bundle` run in `pilot-showcase` after the change
- **THEN** both succeed and the bundle budget is unchanged

