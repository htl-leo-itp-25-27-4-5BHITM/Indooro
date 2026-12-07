## Context

Backend: Quarkus 3.6.0 (BOM manages JUnit Jupiter 5.10.x), Java 17, `mvn -B verify` in CI (`.github/workflows/ci.yaml`, job step "Test with Maven"). Existing tests of the three targets are plain JUnit 5 classes (no `@QuarkusTest`), so they run in milliseconds and a property engine can sit beside them.

Units under test and their entry points (all verified in the source):

| Unit | Entry point | Visibility |
|---|---|---|
| Layout validation | `new LayoutDocumentValidator()`: `validate(JsonNode)`, `validateMobileElementIds`, `validateAnchors`, `validatePublishedShelfRouting`; failures are `WebApplicationException` with status 400 (`badRequest`) | public |
| Routing / reachability | `LayoutReachabilityAnalyzer.analyze(JsonNode, Set<String>)` returning `Result(computed, aisleWidthComputed, findings, summary)`, and `forLayoutResponse(JsonNode)` | `analyze` package private (test class must live in `at.htl.admin.readiness`) |
| Import parsing | `new PdfImportService().parseExtractedText(String)`, `importFromPdf(byte[])` | `parseExtractedText` package private (test class in `at.htl.service`) |

"Routing" on the server means reachability: no other server code computes paths (`at/htl/service/route/` does not exist; the shopper route order is a new change, EP-38; the JavaScript `route.js` is outside this change).

## Goals / Non-Goals

Goals: state the invariants of the three units as executable properties; get shrunk counterexamples; keep run time of the new classes under about 30 s in CI; make failures reproducible from the log.

Non-goals: change product behaviour; reach a coverage number; test OpenSearch, PDFBox internals or Quarkus wiring; replace the existing example tests (they stay as documentation of concrete cases).

## Decisions

### 1. Library: jqwik 1.8.5, test scope

- Reason: shrinking, built-in generators (`Arbitraries`), reproducible seeds, runs as a JUnit Platform engine next to Jupiter, so no Quarkus or surefire plugin change is needed beyond the dependency. The existing hand-rolled loops show the need but lose shrinking.
- Licence: Eclipse Public License 2.0 (test scope only, not shipped in the Quarkus runner; team to confirm EPL-2.0 is acceptable, see open question 1).
- Coordinates: `net.jqwik:jqwik:1.8.5` (the aggregate artifact brings `jqwik-api`, `jqwik-engine`, `jqwik-time`, `jqwik-web`). Version 1.8.5 declares JUnit Platform 1.10.2; the Quarkus 3.6.0 BOM pins Jupiter 5.10.0 and `junit-platform-*` 1.10.0, so Maven resolves 1.10.0 (same minor line). 1.9.x targets a newer platform.
- Checked during plan review (2026-12-05, with network access): `jqwik-1.8.5.pom` on Maven Central names the licence "Eclipse Public License - v 2.0"; a scratch project outside the repository (`quarkus-bom` 3.6.0 import, `quarkus-junit5`, surefire 3.2.5, `net.jqwik:jqwik:1.8.5` test scope, Java 17) resolved `junit-platform-engine`/`commons`/`launcher` 1.10.0 and ran two `@Property` methods (1000 tries each, seed printed) plus one Jupiter test with `mvn test`. Not yet checked inside `backend/indooro_server` itself (JaCoCo argLine, its profiles); that stays task 1.1/1.2. Note the jqwik default is 1000 tries; `junit-platform.properties` lowers it to 200.
- Verification left to implementation (task 1.1, 1.2): repeat the resolution and a one-property smoke test inside `backend/indooro_server` (`./mvnw -B dependency:tree -Dincludes=org.junit.platform,net.jqwik`). If 1.8.5 does not resolve or the engine does not start there, use the newest 1.8.x that does and record it; if no version works, stop and report (fallback: seeded loops as in EP-12, no new dependency).
- Alternatives: seeded `java.util.Random` loops (no shrinking, already used, kept as fallback); `junit-quickcheck` and `QuickTheories` (little maintenance, JUnit 4 style); `vavr-test` (small, no integration). Not chosen.
- Version is a property `<jqwik.version>1.8.5</jqwik.version>` next to the other plugin and library versions in `pom.xml`.

### 2. Scope of the classes: plain unit properties, no `@QuarkusTest`

All properties construct the classes directly. No application start, no database, no OpenSearch. This keeps them fast, deterministic and independent of `STORE_ISOLATION_OPENSEARCH_PORT`.

### 3. Configuration and reproducibility

`src/test/resources/junit-platform.properties` (jqwik 1.6 and later ignore `jqwik.properties`; verified in the 1.8.5 engine, which logs "a jqwik.properties file is no longer supported"): `jqwik.database = target/jqwik-database` (default would write `.jqwik-database` into `backend/indooro_server`), `jqwik.tries.default = 200`, `jqwik.reporting.onlyfailures = true`. Heavy properties override with `@Property(tries = N)`. A failure prints the seed in the surefire output; the task list requires that the PR description or commit message of a fix quotes it. Every counterexample that was a real defect becomes an example test in the existing example class (a property alone is not the regression test, because random runs may not hit it again).

CI uses the default random seed on purpose: a fixed seed would explore the same 200 inputs forever. A failed CI run is a real finding. If flakiness comes from generator mistakes it is fixed in the generator, not by raising `maxDiscardRatio` or lowering tries.

### 4. Layout validation properties (`LayoutDocumentValidatorPropertyTest`)

Generators:
- `validLayout`: `gridSize` integer width and height in 1..60, 0..40 elements with unique integer `id` (positive, safe), `type` in {shelf, wall, entrance, checkout, anchor, poi}, `x`, `y`, `width`, `height` doubles such that `x+width <= gridWidth` and `y+height <= gridHeight`, `width,height > 0`, optional `label`/`category` text up to 200 characters, optional `meter` as int >= 0. Optional beacons (no `width`/`height`) with unique `beaconId` and unique normalised identity.
- `anyJson`: arbitrary JSON tree (objects, arrays, strings incl. unicode, integers incl. `Long` extremes, doubles incl. NaN and infinity via `DoubleNode`, null, booleans) of depth <= 4, plus "mostly valid layout with one random field replaced by any JSON value".

Properties:
1. Totality: for `anyJson` and for the mostly-valid generator, each of the four public methods either returns or throws `WebApplicationException` with `getResponse().getStatus() == 400`; any other `Throwable` fails.
2. Accept: `validLayout` passes `validate` and leaves `document.toString()` unchanged.
3. Reject by mutation: from `validLayout` apply exactly one of: element `x` set to `gridWidth + 1`; `x+width` beyond the grid; duplicate `id`; `width <= 0`; `label` longer than 200; `meter` negative or fractional; a non-numeric `x`; duplicate `beaconId` on two beacons. Each must throw 400. (Mutations that the code does not reject today are a finding, see Risks.)
4. Order independence: shuffling `elements` of a `validLayout` or of a mutated layout never flips accept to reject or the reverse (messages may differ, only the outcome class is compared).
5. Beacon identity: a beacon whose `uuid` is a random 128-bit value written with random dashes and letter case, plus `major`/`minor` in 0..65535 and `identityKey` built by `BeaconIdentityUtil.toIdentityKey` is accepted; two beacons with the same identity written in different spellings are rejected; `identityKey` with a different major than `major` is rejected.
6. Anchors and shelf routing: anchor ids matching `[A-Z0-9-]{1,12}` and unique are accepted by `validateAnchors`, a duplicate or an id outside the pattern is rejected; a shelf with `category` `a/b` (`[1-9]\d{0,3}/[1-9]\d{0,2}`), `meter` equal to `b` and `layoutCode` `a/b/c/d` is accepted by `validatePublishedShelfRouting`, a `layoutCode` with another prefix or a `meter` unequal to `b` is rejected, a second shelf with the same category is rejected.

### 5. Reachability properties (`LayoutReachabilityAnalyzerPropertyTest`)

Generator: grid 10..60 x 10..60 integers, an entrance of 2 x 1 at the bottom row (as in EP-12), 0..120 rectangles of type `wall` or `shelf` (shelf gets a `category` such as `1/1` so `ShelfMatching.categoryBase` accepts it) with integer coordinates inside the grid, unique string ids. jqwik shrinks a failure to few rectangles.

Properties:
1. Oracle agreement: `SHELF_UNREACHABLE` element ids equal the independent flood fill of `ReachabilityTestSupport.naiveUnreachable` (the same oracle as EP-12, moved to a shared helper). Same semantics as the EP-12 loop but with shrinking and more shapes.
2. Result invariants for any generated layout: findings are sorted by the code order of `CODE_ORDER` (compare the index of each code in the documented list), every `code` is one of the seven constants, `analyze(layout, Set.of())` never has a `BLOCKING` finding with code `WALKABLE_DISCONNECTED` (javadoc of `forLayoutResponse`: without a product list this is always WARNING), `computed == true` for grids that satisfy `cols*rows <= rule.maxCells()`.
3. Determinism: two calls on the same document give the same finding keys (code, severity, element id, location).
4. Empty floor: entrance only, no other element: no `BLOCKING` finding.
5. Fence: a shelf (not touching the grid border) surrounded by a closed ring of `wall` rectangles one cell away from the shelf yields `SHELF_UNREACHABLE` for that shelf. (Candidate; verified by running it, see Risks.)
6. Totality: `forLayoutResponse` on `anyJson` documents and on generated layouts with injected garbage (negative or fractional coordinates, huge numbers, unknown `type`, missing `id`) never throws, returns a non-null result, and `computed == false` implies exactly one `REACHABILITY_NOT_COMPUTED` WARNING.

The grid is kept small (<= 60 x 60, tries 100) so the class stays below a few seconds; the performance budget test of EP-12 (`largeGridFinishesWithinBudgetAndOversizedGridReturnsImmediately`) stays where it is.

### 6. Import parsing properties (`PdfImportServicePropertyTest`)

Generator `items`: 0..30 items with level 1..999, position 1..999, id 1..999999999, name 1..60 characters from letters (incl. ä ö ü ß), digits and single spaces, not equal (case-insensitive) to the garbage names of `isGarbageName`, not starting with `ERSTELLT:`, unique `layoutCode` of the form `c/m/l/p` (`\d{1,9}/\d{1,3}/\d{1,3}/\d{1,3}`), rendered as `B{level}-P{position} {id} {name} {layoutCode}` under a header `BELEGPLAN: KATEGORIE {c} - METER {m}` where `c` and `m` equal the first two code parts.

Properties:
1. Totality and time: for arbitrary strings (including `null`, empty, 20,000 characters built from the alphabet `B P - / : 0-9`, spaces, newlines, and the words `BELEGPLAN KATEGORIE METER`) `parseExtractedText` returns a list and finishes in `assertTimeout(2 s)`; the output never contains two items with the same `layoutCode`.
2. Round trip: parsing the rendered text returns the same items in the same order with `category`/`meter` from the header, `level`/`position` from the position token.
3. Noise tolerance: inserting lines of lowercase letters and spaces (they contain no digit, so they can neither be a header nor an item line) between any lines does not change the result.
4. Idempotence: parsing `text + "\n" + text` equals parsing `text` (dedup by layout code).
5. Bytes: for random `byte[]` up to 4 KiB and for valid PDFs with a random tail cut off, `importFromPdf` returns a list or throws `IOException` or `PdfInputException`; `RuntimeException` of any other type fails the property (`ImportResource` maps exactly these two; tries 100 because PDFBox is slower).
6. Export round trip: a list of `Product` with names from the item generator written by `PdfExportService.generatePdf` and read back by `importFromPdf` returns the same `layoutCode` set. (Generator limited to what the export can render: no characters outside the standard PDF font.)

### 7. Shared helper

`ReachabilityTestSupport` (package `at.htl.admin.readiness`, test sources) holds `Rect`, `layout(List<Rect>, int, int)` and `naiveUnreachable(...)` copied byte for byte from `LayoutReachabilityAnalyzerTest`; the old class then calls the helper. The task checks that the 200-run loop still passes with identical seed and results (no behavioural edit).

## Data shapes

No production data shapes change. Test-side: `Rect(String id, String type, int x, int y, int w, int h)`; layout JSON as read by `SpatialModel.derive` (`gridSize{width,height}`, `elements[]` with `id`, `type`, `x`, `y`, `width`, `height`, `category`, `accessAngle`).

## Error cases

- Library does not resolve or the engine is not discovered by surefire: stop at task 1.1 and report; no partial change.
- A property fails: first decide whether the property or the code is wrong. Code wrong: example regression test, fix in a separate commit, or "Found, not fixed" in the PR if the fix lies outside this change (for example in a file of another lane). Property wrong: correct it and name the reason in the commit message.
- Run time above 30 s for the three classes together: lower `tries` of the slowest property, never remove the property.

## Risks / Trade-offs

- A property may expose a real defect in the validator or the analyzer (for example `identityKey` handling with unusual parts, or `NumberFormatException` paths). That is the purpose; the scope rule above keeps fixes small. Mutations listed in decision 4 point 3 and the fence property in decision 5 point 5 are written from reading the code, not yet from running it; the implementer checks each by hand on one example before generalising.
- jqwik engine plus the Quarkus JUnit extension: jqwik classes are not `@QuarkusTest`, so Quarkus does not wrap them. If surefire reports the jqwik tests under a different count in the existing JaCoCo setup (`@{jacocoArgLine}`, `exclClassLoaders *QuarkusClassLoader`), coverage of those classes may move slightly; no threshold exists (`backend-test-coverage-reporting` is report-only).
- Random CI seeds can make a rare failure appear on an unrelated PR. Accepted; the seed in the log makes it reproducible and the finding is real.
- The test-scope dependency pulls more transitive jars into `mvn verify` (about 4 small jars); not shipped in the application.

## Migration

None. Remove by deleting the three classes, the helper, the jqwik lines of `junit-platform.properties` and the dependency.

## Test Strategy

The change is itself tests. Verification: `cd backend/indooro_server && ./mvnw -B test -Dtest='*PropertyTest'` runs only the new classes and reports at least the property count of the tasks; `./mvnw -B verify` stays green; a deliberately broken copy (for example change `x > gridWidth` to `x > gridWidth + 1` in a scratch checkout) is caught by property 3 of decision 4 (task 5.3, not committed).

## Open Questions for the team

1. Is EPL-2.0 (jqwik) acceptable as a test-scope dependency of the backend, or does the team prefer seeded loops without a new dependency?
2. Should CI use a fixed seed for the property tests (stable, but explores fewer inputs over time) or the random default of this change?
3. May a property failure found by this change on an unrelated file (for example `StoreLayoutAdminService`) be fixed in this change, or must it go to the owner lane as a separate item?
