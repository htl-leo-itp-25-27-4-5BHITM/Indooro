## 0. Preconditions

- [ ] 0.1 Confirm `add-backend-property-tests` (EP-68) is merged: `ls backend/indooro_server/src/test/java/at/htl/service/*PropertyTest.java` lists `LayoutDocumentValidatorPropertyTest` and `PdfImportServicePropertyTest`, and `backend/indooro_server/src/test/resources/junit-platform.properties` contains `jqwik.database`.
- [ ] 0.2 Check whether the launcher is on the test classpath: `cd backend/indooro_server && ./mvnw -B dependency:tree -Dincludes=org.junit.platform,net.jqwik`. If `junit-platform-launcher` is missing, task 1.1 adds it (test scope, no version, BOM-managed).
- [ ] 0.3 Record the starting state: `cd backend/indooro_server && ./mvnw -B test -Dtest='*PropertyTest'` passes. Note the result in the PR description.

## 1. Fixture and test

- [ ] 1.1 If 0.2 found no launcher: add to `backend/indooro_server/pom.xml` `org.junit.platform:junit-platform-launcher` with `<scope>test</scope>` (no version) next to the jqwik dependency. No other pom edit; surefire stays without include/exclude.
- [ ] 1.2 Add `backend/indooro_server/src/test/java/at/htl/testsupport/harness/ShrinkingHarnessFixture.java` (top-level, name does not end in `Test`, javadoc: "deliberately failing, run only by JqwikFailureHandlingTest"). One property as in design decision 2.
- [ ] 1.3 Add `backend/indooro_server/src/test/java/at/htl/testsupport/JqwikFailureHandlingTest.java` (plain Jupiter, `@TempDir`) with the three runs of design decisions 3 to 6 and one test that the fixture class name matches none of the default surefire patterns. Expected to fail before 1.2 compiles.
- [ ] 1.4 Run `cd backend/indooro_server && ./mvnw -B test -Dtest=JqwikFailureHandlingTest` five times; all pass (random seeds differ per run).

## 2. Matrix and no-regression

- [ ] 2.1 In `docs/engineering/routine/SCENARIO-MATRIX.md` replace the `**fehlt**` text of the rows `Failure shrinks to a small layout` and `Replay of a failed property` with `testsupport/JqwikFailureHandlingTest::<method>` (shrink and seed method, database replay and seed replay methods) and fix the counts of the EP-68 line (`fehlt` 2 to 0) and the total. Commit with `[skip ci]` only if it is the only file in that commit.
- [ ] 2.2 `cd backend/indooro_server && ./mvnw -B test`: green, `target/surefire-reports` has `JqwikFailureHandlingTest` and no report for `ShrinkingHarnessFixture`.
- [ ] 2.3 `python3 -m unittest scripts/ci/test_scenario_gaps.py` (from the repository root, as `scripts/ci` tests are run): green, in particular `PropertyClassesRunWithTheNormalTestGoal`.

## 3. Final verification

- [ ] 3.1 `npx -y @fission-ai/openspec@1.3.1 validate --all --strict` passes.
- [ ] 3.2 `git status` shows no `.jqwik-database` and no change below `target/`.
