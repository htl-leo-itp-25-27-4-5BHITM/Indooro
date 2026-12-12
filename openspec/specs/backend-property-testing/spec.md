# backend-property-testing Specification

## Purpose
Defines the jqwik property tests of the backend for layout validation, reachability analysis, PDF import parsing and the proof that failures are reported with a seed and replay. Implemented in `backend/indooro_server/src/test/java` (`*PropertyTest` classes).
## Requirements
### Requirement: Backend property tests use one pinned library
The backend SHALL use the property-testing library `net.jqwik:jqwik` at a pinned version, declared once as a Maven property in `backend/indooro_server/pom.xml` with scope `test`, and SHALL NOT include it in the runnable application. Property tests SHALL be plain unit tests without application start, database or OpenSearch. The properties of `ShoppingRouteOrderPlannerPropertyTest` are not described by any requirement below.

#### Scenario: Library is test scoped and pinned
- **GIVEN** `backend/indooro_server/pom.xml`
- **WHEN** the dependency `net.jqwik:jqwik` is inspected
- **THEN** its `<scope>` is `test` and its version is a fixed value from a property, not a range or `LATEST`

#### Scenario: Property classes run with the normal test goal
- **GIVEN** the four property test classes exist (`LayoutDocumentValidatorPropertyTest`, `LayoutReachabilityAnalyzerPropertyTest`, `PdfImportServicePropertyTest`, `ShoppingRouteOrderPlannerPropertyTest`)
- **WHEN** `./mvnw -B test -Dtest='*PropertyTest'` runs in `backend/indooro_server`
- **THEN** surefire discovers and runs the jqwik properties and the build passes without a running OpenSearch or PostgreSQL

### Requirement: Layout validation has property tests
`LayoutDocumentValidator` SHALL be covered by properties stating that, for arbitrary JSON input, each public validation method returns or throws only `WebApplicationException` with HTTP status 400; that generated valid layouts are accepted and not modified; that each single targeted mutation of a valid layout (field outside the grid, duplicate element id, non-positive size, text above 200 characters, invalid `meter`, duplicate `beaconId`) is rejected; and that the order of `elements` does not change whether a document is accepted.

#### Scenario: Arbitrary JSON never causes an unexpected exception
- **GIVEN** a generated JSON tree of any shape, including numbers that are not finite and `null` where an object is expected
- **WHEN** `validate`, `validateMobileElementIds`, `validateAnchors` and `validatePublishedShelfRouting` are called
- **THEN** each call returns normally or throws `WebApplicationException` with status 400 and no other throwable escapes

#### Scenario: Valid layout is accepted unchanged
- **GIVEN** a generated layout whose elements lie inside `gridSize` and carry unique ids
- **WHEN** `validate` is called
- **THEN** no exception is thrown and `document.toString()` equals its value before the call

#### Scenario: Single mutation is rejected
- **GIVEN** a generated valid layout in which one element gets `x` greater than `gridSize.width`
- **WHEN** `validate` is called
- **THEN** it throws `WebApplicationException` with status 400

#### Scenario: Element order does not change the outcome
- **GIVEN** a generated layout and the same layout with `elements` in another order
- **WHEN** both are validated
- **THEN** both are accepted or both are rejected with status 400

### Requirement: Reachability analysis has property tests
`LayoutReachabilityAnalyzer` SHALL be covered by properties stating that its `SHELF_UNREACHABLE` findings equal an independent flood fill on generated layouts, that its result is deterministic and ordered by the documented code order, that without target shelves no `WALKABLE_DISCONNECTED` finding is `BLOCKING`, that a floor with only an entrance has no `BLOCKING` finding, and that `forLayoutResponse` never throws.

#### Scenario: Findings agree with an independent flood fill
- **GIVEN** a generated layout with an entrance, walls and shelves on a grid up to 60 x 60
- **WHEN** `analyze(layout, Set.of())` runs
- **THEN** the element ids of `SHELF_UNREACHABLE` findings equal the ids reported by the independent flood fill of the test support

#### Scenario: Failure shrinks to a small layout
- **GIVEN** a property of this requirement that fails for a generated layout
- **WHEN** jqwik reports the failure
- **THEN** the report contains a shrunk layout and the seed needed to replay it

#### Scenario: Empty floor has no blocking finding
- **GIVEN** a layout with a grid, one entrance and no other element
- **WHEN** `analyze(layout, Set.of())` runs
- **THEN** no finding has severity `BLOCKING`

#### Scenario: Analysis failure is contained
- **GIVEN** a generated document with negative coordinates, huge numbers, an unknown `type` or a missing grid
- **WHEN** `forLayoutResponse` is called
- **THEN** it returns a result; if `computed` is `false` the result contains exactly one `REACHABILITY_NOT_COMPUTED` finding of severity `WARNING`

### Requirement: Import parsing has property tests
`PdfImportService` SHALL be covered by properties stating that `parseExtractedText` returns for arbitrary text a list without two items of the same `layoutCode` within a bounded time; that text rendered from generated items parses back to the same items; that lines without a digit do not change the result; that repeating the text does not change the result; and that `importFromPdf` on arbitrary bytes returns a list or throws only `IOException` or `PdfInputException`.

#### Scenario: Arbitrary text is parsed in bounded time
- **GIVEN** a generated string of up to 20,000 characters made from digits, `B`, `P`, `-`, `/`, `:`, spaces, newlines and the words `BELEGPLAN`, `KATEGORIE`, `METER`
- **WHEN** `parseExtractedText` is called
- **THEN** it returns within 2 seconds and no two returned items share a `layoutCode`

#### Scenario: Rendered items round trip
- **GIVEN** generated items with unique layout codes rendered as `BELEGPLAN: KATEGORIE c - METER m` followed by one line `B{level}-P{position} {id} {name} {layoutCode}` per item
- **WHEN** the text is parsed
- **THEN** the result equals the generated items in order, with `category` and `meter` taken from the header

#### Scenario: Noise lines are ignored
- **GIVEN** a rendered text and the same text with lines of lowercase letters inserted at random positions
- **WHEN** both are parsed
- **THEN** the results are equal

#### Scenario: Random bytes end in a known outcome
- **GIVEN** a random byte array of up to 4 KiB
- **WHEN** `importFromPdf` is called
- **THEN** it returns a list or throws `IOException` or `PdfInputException`, and no other runtime exception escapes

### Requirement: Property failures are reproducible and become example tests
The property test configuration SHALL keep the jqwik database under `target/`, SHALL print the seed of a failed property in the test output, and a counterexample that revealed a defect SHALL be added as a plain example test to the existing example class of that unit in the same change that fixes the defect.

#### Scenario: Replay of a failed property
- **GIVEN** a failed property run whose output shows seed `S`
- **WHEN** the property is run again with that seed
- **THEN** the same counterexample is generated

#### Scenario: Database file stays out of the repository
- **GIVEN** the property tests ran locally
- **WHEN** `git status` is checked in the repository root
- **THEN** no `.jqwik-database` file is listed as untracked

### Requirement: Failure reporting and replay of property tests are proven by a deliberate failure
The backend test sources SHALL contain a test that runs a deliberately failing jqwik property through the JUnit Platform launcher with a temporary jqwik database, outside the normal surefire selection, and SHALL assert the shrunk counterexample, the seed in the report and the replay of the same failure from the same database and from the reported seed. The failing property SHALL NOT be selected by the normal test goal.

#### Scenario: Deliberately failing property reports a shrunk sample and a seed
- **GIVEN** a test-only fixture property that fails for every list containing an element of 10 or more
- **WHEN** the test runs the fixture through the launcher with a temporary `jqwik.database`
- **THEN** the report contains the shrunk sample `[10]` and a `seed = <number>` line

#### Scenario: Same database replays the same failure
- **GIVEN** the temporary database of a failed first run with seed `S`
- **WHEN** the fixture is run again on that database
- **THEN** it fails again with the sample `[10]` and the seed `S`

#### Scenario: Reported seed regenerates the same original sample
- **GIVEN** the temporary database of a failed first run with seed `S` and its original sample
- **WHEN** the fixture is run again with `jqwik.failures.after.default=PREVIOUS_SEED`
- **THEN** the report shows seed `S` and the same original sample as the first run

#### Scenario: Normal test goal does not run the fixture
- **GIVEN** the default surefire configuration of `backend/indooro_server`
- **WHEN** `mvn -B test` runs
- **THEN** no surefire report exists for the fixture class and the build does not fail because of it

