## Why

The backend tests of the three input-facing, rule-heavy units are example based or use a hand-rolled seeded `java.util.Random` loop. Example tests cover the cases somebody thought of; they do not shrink a failure to a minimal input and do not explore the corners of the input space (unicode, huge or fractional numbers, odd JSON types, permutations).

Checked state (2026-12-05, branch `eng/plan-add-backend-property-tests` = `eng/integration`):

- No property-testing library is on the backend: `backend/indooro_server/pom.xml` lists only `quarkus-junit5`, `quarkus-junit5-mockito`, `quarkus-test-security`, `quarkus-jacoco` and `rest-assured` as test dependencies (`grep -n -i "jqwik\|quickcheck\|quicktheories" backend/indooro_server/pom.xml` is empty). Quarkus is 3.6.0, Java release 17, surefire 3.2.5.
- `LayoutDocumentValidator` (`at/htl/service/LayoutDocumentValidator.java`, 342 lines; `validate`, `validateMobileElementIds`, `validateAnchors`, `validatePublishedShelfRouting`) is guarded by `LayoutDocumentValidatorTest` and `LayoutServiceValidationTest` with hand-written documents only. It is called with untrusted JSON from the admin layout save, so "never fails with anything but HTTP 400" is a security-relevant property that no test states.
- `LayoutReachabilityAnalyzer` (`at/htl/admin/readiness/`, 538 lines) is the only server-side routing logic: it decides which cells are walkable from the entrance with the same grid rules as the app. EP-12 (`add-layout-reachability-validation`, merged) already has one seeded loop (`LayoutReachabilityAnalyzerTest.randomLayoutsAgreeWithNaiveFloodFillAndAreOrderIndependent`, 200 runs, `new Random(20261205L)`): no shrinking, only rectangles of two types, no malformed input.
- `PdfImportService.parseExtractedText` (package private; regexes `HEADER_ANYWHERE`, `ITEM_LINE`, `dedupByLayout`) turns PDF text into import items. `PdfImportServiceBoundsTest` tests size limits and one export/import round trip. The parser is fed by user uploads (`ImportResource`).
- `CLOUD-ROUTINE.md` section 5 lists "property tests" as a standing way to raise test depth, but no change defines how they are written on the backend.

## What Changes

- Add one test-scope dependency `net.jqwik:jqwik` 1.8.5 (see design decision 1 for reason, licence and the verification that is left to implementation) and `src/test/resources/junit-platform.properties` (tries, database file under `target/`; jqwik 1.6+ does not read `jqwik.properties`).
- Three new test classes, no product code:
  - `at/htl/service/LayoutDocumentValidatorPropertyTest`: totality (only `WebApplicationException` 400), accept valid-by-construction layouts without mutating them, reject single targeted mutations, element-order independence of accept/reject, beacon identity normalisation, anchor and shelf routing rules.
  - `at/htl/admin/readiness/LayoutReachabilityAnalyzerPropertyTest`: agreement with an independent flood fill on generated layouts (shrinks to a minimal layout), invariants of the result (ordering, severities with empty target set, codes), fenced shelf is unreachable, empty floor has no blocking finding, `forLayoutResponse` never throws.
  - `at/htl/service/PdfImportServicePropertyTest`: parse totality and time bound on arbitrary text, render/parse round trip, noise-line tolerance, idempotence under repetition, byte-level inputs end in a list, `IOException` or `PdfInputException` only.
- Move the oracle helpers of `LayoutReachabilityAnalyzerTest` (`Rect`, `naiveUnreachable`, `layout`) into a test-only `ReachabilityTestSupport` so both classes share them (pure move, existing test unchanged in behaviour).
- Short section in `backend/indooro_server/README.md`: how to run, how to replay a failed seed, rule for turning a found counterexample into a plain example test.
- Any defect a property finds is reported, fixed in its own commit with an example regression test, or listed under "Found, not fixed" in the PR. A property is never weakened to make it pass without a note.

## Capabilities

### New Capabilities

- `backend-property-testing`: which backend units carry property tests, the library and its configuration, reproducibility of failures.

### Modified Capabilities

- None. `store-layout-management`, `pdf-catalog-import` and `backend-test-coverage-reporting` are not edited; the new tests assert their existing behaviour.

## Impact

- Files: `backend/indooro_server/pom.xml` (one `<dependency>` and one version property; shared file, per-writer one-line edit), three new test classes, `ReachabilityTestSupport.java` and a small edit of `LayoutReachabilityAnalyzerTest.java`, `src/test/resources/junit-platform.properties`, `backend/indooro_server/README.md`. Possibly `.gitignore` for the jqwik database (decision 3).
- API, migrations, generated types, `application.properties`, `openapi.yaml`: none. No product code, so no lane conflict inside `src/main`.
- Dependencies by EP id: none required. Soft: EP-22 (`add-belegplan-pdf-catalog-import`) and EP-15 (`add-catalog-import-sessions`) add import parsers; they reuse the library and the conventions of this change if it merges first, otherwise they use example tests and add properties later. EP-38 (`optimize-shopping-route-order`) adds route-order logic; its properties belong to that change. EP-28 (`extend-ci-test-coverage`) owns CI wiring; this change only relies on the existing `mvn -B verify` step of `.github/workflows/ci.yaml`.
- Cloud class 1 (all verifiable on Linux with Maven).
- Lane `backend-platform` (existing, not redefined). The change touches only `src/test`, `pom.xml` and the README.
- NOT in the change: Swift property and fuzz tests (EP-69), performance benchmarks (EP-70, so no timing budget beyond the loose "does not hang" bound in the PDF text property), mutation testing, coverage thresholds, contract tests, property tests of the OpenSearch queries, of the admin-ui or of the JavaScript route code under `META-INF/resources`.
