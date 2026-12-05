## ADDED Requirements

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
The change SHALL NOT edit `simlab layoutgen`, `tools/sim-lab/benchmark/**`, `backend/**/default-layout.json`, any admin UI, backend, Swift or Lab file. The storegen module SHALL be importable without importing the benchmark package.

#### Scenario: Independent of the benchmark package
- **GIVEN** an environment where `indooro_sim.bench` is not importable
- **WHEN** `simlab storegen describe archetypes` runs
- **THEN** it exits 0
