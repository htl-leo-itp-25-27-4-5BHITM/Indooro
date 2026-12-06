## 0. Preconditions

- [x] 0.1 Confirm nothing else provides this: `git grep -n -i "jqwik\|quickcheck\|quicktheories" -- backend` is empty, `ls openspec/changes | grep -i property` shows only this change, and `ls backend/indooro_server/src/test/java/at/htl/service | grep -i Property` is empty. If EP-22 or EP-15 already added a property library, use that one and drop task 1.1 (record it in the PR).
- [x] 0.2 Record the starting state: `cd backend/indooro_server && ./mvnw -B test` passes; note the test count in the PR description.
- [x] 0.3 Create branch `eng/add-backend-property-tests` from `eng/integration`. Touch only `backend/indooro_server/pom.xml` (two lines), `backend/indooro_server/src/test/**`, `backend/indooro_server/README.md` and, if needed, `.gitignore`. No file under `src/main`.

## 1. Dependency and smoke test

- [x] 1.1 Verify at implementation: `./mvnw -B -q dependency:get -Dartifact=net.jqwik:jqwik:1.8.5` resolves (Maven Central) and EPL-2.0 is the licence in its POM. Add `<jqwik.version>1.8.5</jqwik.version>` to `<properties>` and `net.jqwik:jqwik` with `<scope>test</scope>` to `backend/indooro_server/pom.xml`. If 1.8.5 does not resolve or conflicts, use the newest 1.8.x that works and note it; if none works stop and report (design decision 1 fallback).
- [x] 1.2 Check the platform line: `./mvnw -B dependency:tree -Dincludes=org.junit.platform,org.junit.jupiter,net.jqwik` shows one `junit-platform-engine` version and no duplicates; the build still passes `./mvnw -B test`.
- [x] 1.3 Add `backend/indooro_server/src/test/resources/junit-platform.properties` with `jqwik.database = target/jqwik-database`, `jqwik.tries.default = 200`, `jqwik.reporting.onlyfailures = true` (jqwik 1.6+ ignores `jqwik.properties`, so the file named here earlier is not used).
- [x] 1.4 Write a throwaway `SmokePropertyTest` in `at/htl/service/` with `@Property boolean reverseTwice(@ForAll List<Integer> l)`; run `./mvnw -B test -Dtest=SmokePropertyTest` and check that surefire reports one test run by the jqwik engine, then delete the class. Run `git status` in the repository root and add `.jqwik-database` to `.gitignore` only if the file appears outside `target/`.

## 2. Reachability support helper (move, no behaviour change)

- [ ] 2.1 Create `src/test/java/at/htl/admin/readiness/ReachabilityTestSupport.java` (package-private final class) containing `Rect`, `layout(List<Rect>, int, int)` and `naiveUnreachable(List<Rect>, int, int)` moved unchanged from `LayoutReachabilityAnalyzerTest`; make the old class call the helper.
- [ ] 2.2 Run `./mvnw -B test -Dtest=LayoutReachabilityAnalyzerTest` and `LayoutReachabilityVectorTest`: same pass count as in 0.2, seed `20261205L` untouched.

## 3. Layout validation properties (tests only)

- [x] 3.1 Create `src/test/java/at/htl/service/LayoutDocumentValidatorPropertyTest.java` with the generators `validLayout` and `anyJson` of design decision 4 (Jackson `ObjectNode`/`ArrayNode`, `JsonNodeFactory`; include `DoubleNode(Double.NaN)` and `LongNode(Long.MAX_VALUE)`).
- [x] 3.2 Properties 1 and 2 (totality, accept unchanged). Run `./mvnw -B test -Dtest=LayoutDocumentValidatorPropertyTest`.
- [x] 3.3 Property 3 (one mutation rejected): first check each mutation of decision 4 by hand on one fixed document in a scratch test; a mutation the validator accepts is a finding (see 6.2), not a reason to drop it silently.
- [x] 3.4 Properties 4, 5, 6 (order independence, beacon identity spellings, anchors and shelf routing).

## 4. Reachability properties (tests only)

- [ ] 4.1 Create `src/test/java/at/htl/admin/readiness/LayoutReachabilityAnalyzerPropertyTest.java` with the layout generator of decision 5 (use `ReachabilityTestSupport.Rect`); property 1 (oracle agreement).
- [ ] 4.2 Properties 2 and 3 (result invariants, determinism); read the constants in `LayoutReachabilityAnalyzer` (`CODE_ORDER`, code strings) and use the strings, not reflection.
- [ ] 4.3 Properties 4 and 5 (empty floor, fenced shelf): run each on one concrete example by hand first; if the analyzer disagrees with the assumption, check `SpatialModel.access` before deciding whether the property or the code is wrong (design Error cases).
- [ ] 4.4 Property 6 (`forLayoutResponse` totality with garbage input). Keep `tries` so that the class runs in well under 10 s.

## 5. Import parsing properties (tests only)

- [ ] 5.1 Create `src/test/java/at/htl/service/PdfImportServicePropertyTest.java` with the `items` generator and renderer of design decision 6; properties 2 (round trip) and 3 (noise).
- [ ] 5.2 Properties 1 (totality and 2 s bound with `Assertions.assertTimeout`) and 4 (idempotence).
- [ ] 5.3 Property 5 (random bytes, valid PDF with cut-off tail; build the PDF with `PdfExportService.generatePdf` as `PdfImportServiceBoundsTest` does; `tries = 100`) and property 6 (export round trip, restricted generator).
- [ ] 5.4 Sanity check that the properties can fail (not committed): in a scratch copy change `x > gridWidth` in `LayoutDocumentValidator` to `x > gridWidth + 1`, change `\\d{1,3}` of `ITEM_LINE` group 2 to `\\d{1,2}`, and drop `dedupByLayout`; confirm each is caught by the named property and revert with `git checkout -- backend/indooro_server/src/main`.

## 6. Findings and documentation

- [ ] 6.1 For every counterexample that revealed a defect: add a plain example test to `LayoutDocumentValidatorTest`, `LayoutReachabilityAnalyzerTest` or `PdfImportServiceBoundsTest`, quote the jqwik seed in the commit message, and fix it in its own commit when the fix is local to the unit; otherwise list it under "Found, not fixed" in the PR.
- [ ] 6.2 Add a section "Property tests" to `backend/indooro_server/README.md`: command `./mvnw -B test -Dtest='*PropertyTest'`, how to replay (`@Property(seed = "...")` or the seed printed in the output), where the database lives, the rule of 6.1.

## 7. Final verification

- [ ] 7.1 `cd backend/indooro_server && ./mvnw -B test -Dtest='*PropertyTest'` is green three times in a row (random seeds); note the run time (target: under 30 s together).
- [ ] 7.2 `cd backend/indooro_server && ./mvnw -B verify` is green with no OpenSearch started by hand beyond what CI provides; test count is the count of 0.2 plus the new properties.
- [ ] 7.3 `git diff --stat origin/eng/integration -- backend` lists only the files named in 0.3 and `git diff origin/eng/integration -- backend/indooro_server/src/main` is empty unless 6.1 fixed a defect (then exactly those commits).
- [ ] 7.4 `npx -y @fission-ai/openspec@1.3.1 validate add-backend-property-tests --strict` passes; update `docs/engineering/backlog.yaml` status in the PR.
