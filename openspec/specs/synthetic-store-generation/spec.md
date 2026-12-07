# synthetic-store-generation Specification

## Purpose
TBD - created by archiving change add-generator-validator-parity-check. Update Purpose after archive.
## Requirements
### Requirement: The generator's copy of the backend document rules is pinned by shared parity cases
The repository SHALL contain one shared fixture file `tools/sim-lab/storegen/parity/layout-document-parity.json` (schema `indooro-layout-parity/1`) whose cases are run by both the backend `LayoutDocumentValidator` (publish sequence `validate`, `validateMobileElementIds`, `validatePublishedShelfRouting`, `validateAnchors`) and the generator's `validate_backend_rules`. For every case the actual verdict (`accept` or `reject`) of each side SHALL equal the verdict stored in the file. A mismatch SHALL fail the test run of that side and the failure message SHALL name the case id, the rule id, both verdicts and the two ways to resolve it. The runners SHALL NOT provide a skip or expected-failure mechanism.

#### Scenario: Copy and backend agree on every case
- **GIVEN** the committed parity file and unchanged rules
- **WHEN** `pytest tools/sim-lab/tests/storegen/test_layout_parity.py` and `mvn -B test -Dtest=LayoutDocumentParityTest` run
- **THEN** both pass and each prints `layout parity: N cases, M divergent` with the same N

#### Scenario: Backend rule tightened
- **GIVEN** the backend tightens a rule so that a case with `expect.java` `accept` is now rejected
- **WHEN** `LayoutDocumentParityTest` runs
- **THEN** it fails naming the case id until `expect.java` is edited to `reject` in the fixture; and then the Python test fails for that case (`expect.python` `reject`, copy gave `accept`) until `validate.py` follows the backend

#### Scenario: Falling case count
- **GIVEN** `minCases` is 60 in the fixture file
- **WHEN** a case is deleted so that fewer than 60 remain
- **THEN** both runners fail with the counts, and lowering `minCases` is a visible diff of the same file

#### Scenario: Cases agree in count
- **GIVEN** the committed file
- **WHEN** both runners print the summary
- **THEN** the number of cases is the same (the 5 generator fixtures are reported separately by the Java runner)

#### Scenario: Non-object layout does not crash the copy
- **GIVEN** the layout `[1]`
- **WHEN** `validate_backend_rules` runs
- **THEN** it returns an `E_BACKEND_RULE` finding and raises no exception, as the backend rejects it with 400

#### Scenario: Text length counts UTF-16 units
- **GIVEN** a `label` of 101 emoji (202 UTF-16 units) and one of 100 emoji (200 units)
- **WHEN** both validators run
- **THEN** both reject the first and accept the second

#### Scenario: Numeric layout code is rejected without a category
- **GIVEN** a shelf with empty `category` and `layoutCode` `5`
- **WHEN** both validators run
- **THEN** both reject it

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
The parity file SHALL contain the list `javaMessages` of the exact final string literals of the rejection messages of `LayoutDocumentValidator` (each with an id) and a register of intentional divergences (id, affected messages, both verdicts, reason, generator impact, how it closes). The set of literals extracted from `LayoutDocumentValidator.java` SHALL equal the set of listed literals (exact equality, no substring matching); a `throw` that is not a single-line `badRequest(<literal>)` call SHALL fail the extraction with its line number. A case whose two expected verdicts differ SHALL cite a divergence; a divergence SHALL be cited by at least one case; a case citing a divergence whose verdicts now agree SHALL fail as stale.

#### Scenario: New backend rejection is not in the inventory
- **GIVEN** a `throw badRequest("...neue Regel...")` added to `LayoutDocumentValidator.java`
- **WHEN** the Python parity test runs
- **THEN** it fails with `new Java rejection not in parity inventory` naming the literal and the line

#### Scenario: Reworded message with overlapping tail
- **GIVEN** the literal ` ist erforderlich.` is reworded, or a literal that merely contains it is added
- **WHEN** the Python parity test runs
- **THEN** it fails (set equality, not containment)

#### Scenario: Unparsable rejection site
- **GIVEN** a `throw badRequest(` call split over two lines in `LayoutDocumentValidator.java`
- **WHEN** the Python parity test runs
- **THEN** it fails with `cannot parse rejection at line <n>` and no `IndexError`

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
The CI path filters SHALL start the Python parity test when `LayoutDocumentValidator.java` or the Java parity test changes, and SHALL start the backend job when the parity fixture or the committed generator layouts change. A pytest SHALL assert these entries so the filters cannot be removed silently.

#### Scenario: Validator-only change runs the Python side
- **GIVEN** `tools/sim-lab/tests/storegen/test_parity_ci_paths.py`
- **WHEN** it parses `.github/workflows/sim-lab.yaml`
- **THEN** it finds `backend/indooro_server/src/main/java/at/htl/service/LayoutDocumentValidator.java` and the Java parity test under both `push.paths` and `pull_request.paths`

#### Scenario: Fixture-only change runs the Java side
- **GIVEN** the same test
- **WHEN** it parses `.github/workflows/ci.yaml`
- **THEN** `filters.backend` lists `tools/sim-lab/storegen/parity/**` and `tools/sim-lab/storegen/fixtures/**` and does not list `tools/sim-lab/**`

