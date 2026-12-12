# synthetic-store-generation Specification

## Purpose
Research tooling in `tools/sim-lab/indooro_sim/storegen` (`simlab storegen`): generates labelled synthetic store layouts from archetype files, with structural fingerprints and families, and pins its copy of the backend layout rules to `LayoutDocumentValidator` with shared parity cases (`tools/sim-lab/storegen/parity`). Generated stores are structurally plausible only and were not measured from any real store.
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

### Requirement: Archetype files are validated, versioned data
The generator SHALL read store archetypes from JSON files with schema `indooro-storegen-archetype/1` (JSON Schema in `tools/sim-lab/storegen/schema/`). A file SHALL declare `id`, `pattern` (`parallel`, `grid` or `islands`), `orientation`, ranges for store size, aisle width, cross aisle count and width, block depth and length, front and back zone depth, entrance and checkouts, and an `origin` (`assumption` or `demo-layout`). All geometry SHALL be integer metres, aisle widths SHALL be 2 or 3 m, unknown keys SHALL be errors, and every range SHALL have `lo <= hi`. The repository SHALL contain the archetypes `convenience`, `discounter`, `supermarket`, `large-store` and `island-market`.

#### Scenario: Valid archetype passes
- **GIVEN** `tools/sim-lab/storegen/archetypes/supermarket.json`
- **WHEN** `simlab storegen describe archetypes` runs
- **THEN** it lists the five archetype ids with their `origin` and the process exits 0

#### Scenario: Unknown key is rejected
- **GIVEN** an archetype file with an extra key `shelfColor`
- **WHEN** `simlab storegen generate --archetype FILE --seed 1 --out DIR` runs
- **THEN** the process exits 2, names the key, and writes no file

#### Scenario: Aisle width outside the spatial model reach is rejected
- **GIVEN** an archetype file with `aisleWidthM` `[4, 4]`
- **WHEN** it is validated
- **THEN** validation fails with a message that aisle widths must be 2 or 3 m

### Requirement: Generation is deterministic
For the same archetype file, seed and package version the generator SHALL produce byte-identical layout and manifest files. It SHALL draw randomness only from named streams of the simulation lab (`indooro_sim.rng`) keyed by the archetype id, SHALL NOT read the wall clock, global random state, environment or network, and SHALL write no absolute path. A different seed or a different archetype id SHALL give a different layout.

#### Scenario: Same input gives identical bytes
- **GIVEN** archetype `supermarket` and seed 7
- **WHEN** `simlab storegen generate` runs twice into two directories
- **THEN** both pairs of files have equal SHA-256

#### Scenario: Seed changes the store
- **GIVEN** archetype `supermarket`
- **WHEN** seeds 7 and 8 are generated
- **THEN** the layout hashes differ

#### Scenario: Committed fixtures are current
- **GIVEN** the fixtures `tools/sim-lab/storegen/fixtures/<archetype>-seed1.*`
- **WHEN** the test suite regenerates each with seed 1
- **THEN** the regenerated files equal the committed files byte by byte

### Requirement: Generated layouts use only the existing layout format
A generated layout SHALL be a JSON document with `shopName`, `gridSize {width, height}`, `exportDate` and `elements[]` whose element types are only `shelf`, `checkout` and `entrance`. All coordinates and sizes SHALL be integers, every element SHALL lie inside the grid, no two blocking elements SHALL overlap, element ids SHALL be unique positive integers not above 9007199254740991, every shelf SHALL have a unique `category` of the form `<dept>/<section>` accepted by `LayoutDocumentValidator` with `meter` equal to the section, and the document SHALL NOT contain `layoutCode`, `productPositions`, `boundary`, beacons or anchors. The document SHALL be at most 1 MiB with at most 5000 elements.

#### Scenario: Backend rules hold
- **GIVEN** 200 seeds of each archetype
- **WHEN** the Python re-check of the backend document rules runs on every layout
- **THEN** no finding is reported

#### Scenario: Duplicate category is detected
- **GIVEN** a layout in which two shelves share the category `501/1`
- **WHEN** `simlab storegen check FILE` runs
- **THEN** it exits 3 and reports `E_BACKEND_RULE` naming both element ids

#### Scenario: Overlap is detected
- **GIVEN** a layout with two overlapping shelves
- **WHEN** it is checked
- **THEN** it exits 3 and reports `E_OVERLAP`

### Requirement: Every generated store is valid under the spatial model
A generated store SHALL satisfy, when derived with `indooro_sim.spatial.derive`: exactly one connected component, which contains the entrance cells and every walkable cell; every shelf reachable with a non-null access cell; and for every intended aisle a derived aisle of the intended orientation whose `minWidth` and `maxWidth` include the intended width, probed in the middle of a block segment. A candidate that violates a rule SHALL be redrawn from the same seeded stream at most 50 times in total, and if no valid candidate is found the generator SHALL fail with the findings of the last attempt and SHALL NOT modify a candidate to make it pass.

#### Scenario: Reachability of all shelves
- **GIVEN** a generated `grid` store
- **WHEN** the spatial model is derived
- **THEN** every entry of `targets` is reachable and the walkable cells form one component

#### Scenario: Intended aisle width recovered
- **GIVEN** an archetype with `aisleWidthM` `[3, 3]`
- **WHEN** a store is generated
- **THEN** the derived aisle at the probe cell of each intended vertical aisle has `minWidth` and `maxWidth` equal to 3

#### Scenario: Exhausted redraws fail loudly
- **GIVEN** an archetype whose size range cannot hold its minimum block structure
- **WHEN** `simlab storegen generate` runs
- **THEN** the process exits 3 with `E_STOREGEN_NO_FIT` and no layout file is written

### Requirement: Generated stores are labelled synthetic
Every generated layout SHALL carry a `shopName` that starts with `SYNTHETISCH` and ends with `(keine Messung)`, and every generated layout SHALL be accompanied by a manifest with schema `indooro-storegen-manifest/1`, `origin: "synthetic"`, the archetype id and SHA-256, the seed, the generator version, every drawn parameter, the layout SHA-256, the structural fingerprint and the validation findings. Outputs SHALL NOT contain a real shop name, chain name, address or store id. The command line SHALL print the label on every `generate` and `family` run, and `simlab storegen describe limits` SHALL state that the stores are plausible in structure only and were not measured from any real store.

#### Scenario: Labels present
- **GIVEN** a generated store
- **WHEN** its layout and manifest are read
- **THEN** `shopName` starts with `SYNTHETISCH`, the manifest `origin` is `synthetic` and the manifest holds the archetype hash and the layout hash

#### Scenario: No real names
- **GIVEN** all generated fixtures
- **WHEN** a test scans them for the demo shop name `SparSupermarkt_Posttrasse` and for the deny list in `tests/storegen/deny_list.txt`
- **THEN** no match is found

### Requirement: Structural fingerprint and family selection
The generator SHALL compute a structural fingerprint from the derived spatial model only, with the features `walkableCells`, `shelfCount`, `verticalAisles`, `horizontalAisles`, `aisleWidthMean`, `aisleWidthMax`, `aisleLengthMean`, `aisleLengthMax`, `deadEndAisles`, `meanEntranceToShelfSteps`, `maxEntranceToShelfSteps`, `checkoutCount` and `aspectRatio`, and a distance in [0, 1] that is zero for equal fingerprints, symmetric and capped per feature. `simlab storegen family` SHALL accept seeds in ascending order from a base seed (for several archetypes, all archetypes in the order given for each seed) and keep a store only when its distance to every kept store is at least `--min-distance`, SHALL write a family manifest `indooro-storegen-family/1` listing kept seeds, skipped seeds with reason, archetype hashes and the pairwise distance matrix, SHALL be deterministic, and SHALL exit 4 with `E_FAMILY_EXHAUSTED` when `--count` stores are not found within `--max-tries`.

#### Scenario: Distance properties
- **GIVEN** two fingerprints A and B
- **WHEN** the distance is computed
- **THEN** `d(A, A)` is 0, `d(A, B)` equals `d(B, A)`, and the value is between 0 and 1

#### Scenario: Family honours the threshold
- **GIVEN** `--archetype supermarket --count 6 --base-seed 100 --min-distance 0.12`
- **WHEN** the command runs
- **THEN** every pair of kept stores in the family manifest has a distance of at least 0.12, and a second run gives identical files

#### Scenario: Exhaustion
- **GIVEN** `--min-distance 1.0` and `--count 3`
- **WHEN** the command runs
- **THEN** it exits 4 and reports `E_FAMILY_EXHAUSTED`

#### Scenario: Fingerprint works on any layout
- **GIVEN** the demo layout `backend/indooro_server/src/main/resources/default-layout.json`
- **WHEN** `simlab storegen check --no-archetype FILE` runs
- **THEN** a fingerprint is printed and the process exits 0 if the layout is reachable

### Requirement: The command line has defined exit codes and no side effects outside the output directory
`simlab storegen generate|family|check|describe` SHALL exit 0 on success, 2 on invalid input, 3 on generation or validation failure, and 4 when a family cannot be completed. The command SHALL write only inside `--out`, SHALL NOT use the network, and SHALL NOT modify layouts, corpus files, baselines or product code.

#### Scenario: Output confined to --out
- **GIVEN** a clean working tree
- **WHEN** `simlab storegen generate --archetype supermarket --seed 1 --out DIR` runs
- **THEN** only `DIR/supermarket-seed1.layout.json` and `DIR/supermarket-seed1.storegen.json` are created

#### Scenario: Missing archetype
- **GIVEN** `--archetype unknown`
- **WHEN** the command runs
- **THEN** it exits 2 and lists the known archetype ids

### Requirement: The generator does not change the benchmark generator or product layouts
The generator SHALL stay independent of the benchmark generator and of product layouts: `simlab storegen` SHALL NOT call `simlab layoutgen` and SHALL NOT modify `backend/**/default-layout.json`, any admin UI, backend, Swift or Lab file. The storegen module SHALL be importable without importing the benchmark package. The benchmark corpus consumes committed generated families under `benchmark-store-families`; the generator itself does not write into `tools/sim-lab/benchmark/`.

#### Scenario: Independent of the benchmark package
- **GIVEN** an environment where `indooro_sim.bench` is not importable
- **WHEN** `simlab storegen describe archetypes` runs
- **THEN** it exits 0

