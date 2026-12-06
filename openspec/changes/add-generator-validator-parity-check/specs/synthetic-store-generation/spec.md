## ADDED Requirements

### Requirement: The generator's copy of the backend document rules is pinned by shared parity cases
The repository SHALL contain one shared fixture file `tools/sim-lab/storegen/parity/layout-document-parity.json` (schema `indooro-layout-parity/1`) whose cases are run by both the backend `LayoutDocumentValidator` (publish sequence `validate`, `validateMobileElementIds`, `validatePublishedShelfRouting`, `validateAnchors`) and the generator's `validate_backend_rules`. For every case the actual verdict (`accept` or `reject`) of each side SHALL equal the verdict stored in the file. A mismatch SHALL fail the test run of that side and the failure message SHALL name the case id, the rule id, both verdicts and the two ways to resolve it. The runners SHALL NOT provide a skip or expected-failure mechanism.

#### Scenario: Copy and backend agree on every case
- **GIVEN** the committed parity file and unchanged rules
- **WHEN** `pytest tools/sim-lab/tests/storegen/test_layout_parity.py` and `mvn -B test -Dtest=LayoutDocumentParityTest` run
- **THEN** both pass and each prints `layout parity: N cases, M divergent` with the same N

#### Scenario: Backend rule tightened without the copy
- **GIVEN** a case that the backend rejects and the fixture says the copy rejects
- **WHEN** the copy accepts it (the copy is weakened or the rule is removed from `validate.py`)
- **THEN** the Python test fails with `parity mismatch: case <id> (rule <rule>)` naming expected `reject` and actual `accept`

#### Scenario: Copy accepts what the backend rejects
- **GIVEN** the case `category-nbsp-prefix` (shelf category `" 1/2"`)
- **WHEN** the Python copy strips Unicode whitespace
- **THEN** the Python test fails for that case; with `trim` semantics (only characters up to U+0020 removed) it passes, and the Java test passes unchanged

#### Scenario: Unicode digits are not accepted in a shelf section
- **GIVEN** the case `category-unicode-digit` (category `"1/2٣"`)
- **WHEN** both validators run
- **THEN** both reject it

#### Scenario: Product targets without a category are rejected
- **GIVEN** a shelf with empty `category` and `layoutCode` `"1/2/3/4"`
- **WHEN** both validators run
- **THEN** both reject it

#### Scenario: Committed generator layouts are publishable
- **GIVEN** the five files `tools/sim-lab/storegen/fixtures/*.layout.json`
- **WHEN** `LayoutDocumentParityTest` runs the publish sequence on each
- **THEN** every layout is accepted

### Requirement: Every rejection rule of the backend validator is listed, and every difference is registered
The parity file SHALL contain an inventory of the rejection rules of `LayoutDocumentValidator` (a message fragment per rule) and a register of intentional divergences (id, affected rules, both verdicts, reason, generator impact, how it closes). Every `throw badRequest(...)` site of `LayoutDocumentValidator.java` SHALL map to an inventory rule; the inventory SHALL contain the number of such sites. A case whose two expected verdicts differ SHALL cite a divergence; a divergence SHALL be cited by at least one case; a case citing a divergence whose verdicts now agree SHALL fail as stale.

#### Scenario: New backend rejection is not in the inventory
- **GIVEN** a `throw badRequest("...neue Regel...")` added to `LayoutDocumentValidator.java`
- **WHEN** the Python parity test runs
- **THEN** it fails with `new Java rejection not in parity inventory` naming the literal and the line

#### Scenario: Divergence without a register entry
- **GIVEN** a case with `expect.java` `reject` and `expect.python` `accept` and no `divergence`
- **WHEN** either runner loads the file
- **THEN** it fails naming the case id

#### Scenario: Stale divergence
- **GIVEN** the beacon rules are later mirrored in `validate.py` and divergence D-01 remains cited
- **WHEN** the Python parity test runs
- **THEN** it fails with `stale divergence D-01`

#### Scenario: Intentional divergences are visible
- **GIVEN** the committed file
- **WHEN** `pytest tools/sim-lab/tests/storegen/test_layout_parity.py` runs
- **THEN** `tools/sim-lab/docs/STOREGEN.md` lists the same divergence ids as the file (checked by a test) with reason and closing step

### Requirement: Parity checks run when either side changes
The CI path filters SHALL start the Python parity test when `LayoutDocumentValidator.java` or the parity fixture or runner changes, and SHALL start the backend job when anything under `tools/sim-lab/storegen/` changes.

#### Scenario: Validator-only change runs the Python side
- **GIVEN** a pull request that changes only `backend/indooro_server/src/main/java/at/htl/service/LayoutDocumentValidator.java`
- **WHEN** the workflows are evaluated
- **THEN** `.github/workflows/sim-lab.yaml` is triggered (path listed under `pull_request.paths`)

#### Scenario: Fixture-only change runs the Java side
- **GIVEN** a pull request that changes only `tools/sim-lab/storegen/parity/layout-document-parity.json`
- **WHEN** the `changes` job of `ci.yaml` filters
- **THEN** `backend` is `true` and `backend-test` runs on non-draft pull requests
