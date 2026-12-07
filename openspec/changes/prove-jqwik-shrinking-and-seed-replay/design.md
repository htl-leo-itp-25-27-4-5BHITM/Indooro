## Context

jqwik 1.8.5 runs as a JUnit Platform engine inside surefire. The EP-68 spec promises that a failed property shows a shrunk sample and a seed, and that the seed replays the failure. This is jqwik behaviour, but the promise depends on repository configuration (`junit-platform.properties`, surefire without include/exclude, jqwik dependency). A test that provokes a failure on purpose guards the configuration, not the library.

## Goals / Non-Goals

- Goals: assert shrinking, the seed in the report and the replay, without a red suite and without touching product code.
- Non-goals: test jqwik itself beyond what the repository relies on; make real properties fail; change the seed policy of CI.

## Decisions

1. **Fixture is a top-level class whose name does not end in `Test`** (`at.htl.testsupport.harness.ShrinkingHarnessFixture`). Surefire's default patterns (`**/Test*.java`, `**/*Test.java`, `**/*Tests.java`, `**/*TestCase.java`) do not select it, and `pom.xml` has no surefire include, so the normal run never executes its failing property. It is not a nested class (surefire excludes `$` classes but the jqwik engine would scan nested members of the outer class). Alternative: `@Disabled`/`@Tag` plus an exclude filter. Rejected: needs a surefire exclude, which `scripts/ci/test_scenario_gaps.py::PropertyClassesRunWithTheNormalTestGoal` forbids.
2. **Fixture property**: `@Property(tries = 200) void noElementAboveNine(@ForAll List<@IntRange(min = 0, max = 100) Integer> xs)` that throws `AssertionError("big " + x)` for any `x >= 10`. Its minimal counterexample is the one-element list `[10]` (verified: shrunk in 9 steps from `[83, 26, 63, 8, 23, 12, 20, 0]`). The test class is not named `*PropertyTest`, so the existing checker (every `*PropertyTest` class holds jqwik properties) is not affected.
3. **Programmatic run**: `LauncherFactory.create()` with `LauncherDiscoveryRequestBuilder.request().selectors(selectClass(ShrinkingHarnessFixture.class))` and configuration parameters `jqwik.database=<temp dir>/jqwik-database` (a JUnit `@TempDir`, never the real `target/jqwik-database`, and the test asserts that the temp database file exists after run 1), `jqwik.reporting.onlyfailures=true`. A `TestExecutionListener` collects `reportingEntryPublished` values and failed `TestExecutionResult` throwables. jqwik also prints the report to stdout; the test reads the published report entry, not stdout.
4. **Assertions, run 1**: the property fails; the report contains `Shrunk Sample`, `arg0: [10]`, `Original Sample` and a line `seed = <digits>` (the seed `S` is parsed with a regex); the original sample differs from `[10]` unless it was already minimal (assert only that the shrunk sample is `[10]`, so the test does not depend on the random original).
5. **Assertions, run 2** (same database, same fixture): jqwik default `SAMPLE_FIRST` retries the stored failing sample; assert it fails again with `arg0: [10]` and the same `seed = S`. This is the replay through `jqwik.database` named in the idea.
6. **Assertions, run 3** (same database, `jqwik.failures.after.default=PREVIOUS_SEED`): jqwik regenerates with seed `S`; assert the report shows `seed = S` and the identical `Original Sample` text as run 1. This is the "run again with seed S, the same counterexample is generated" scenario. Run 3 is the proof of the seed; run 2 is the proof of the database.
7. **Anti-flakiness**: nothing depends on a fixed seed; run 1 uses a random one. The three runs share one temp database and run sequentially in one test method (or in `@TestMethodOrder` ordered steps). If the `PREVIOUS_SEED` parameter name differs in the real engine, the test fails loudly at task 1.3; the name `jqwik.failures.after.default` appears in `JqwikProperties` of jqwik-engine 1.8.5.
8. **Launcher dependency**: verified 2026-12-07 with `./mvnw -B -o dependency:tree -Dscope=test` in `backend/indooro_server`: `org.junit.platform:junit-platform-launcher:jar:1.10.0:test` is on the test classpath (transitive through the Quarkus test artifacts, BOM-managed). No pom change. Risk: it is transitive; if a Quarkus upgrade drops it, the test fails to compile and the fix is one `<scope>test</scope>` dependency without version.
9. **Report format is library behaviour**: assertions use few stable fragments (`Shrunk Sample`, `arg0: [10]`, `seed = `, `Original Sample`). If a jqwik upgrade changes them, this test fails and shows the new format; that is its purpose.

## Error cases and risks

- A future surefire `includes` change could select the fixture and make the suite red. Mitigation: the existing checker already forbids includes/excludes; the fixture javadoc names the rule; task 2.2 runs `mvn -B test` and confirms the fixture is not in the surefire report.
- `target/jqwik-database` and a repo-root `.jqwik-database` must not be touched: the launcher parameter overrides `junit-platform.properties`, the temp file existing after run 1 proves it, and task 3.2 checks `git status`.
- The checker `scripts/ci/check_test_inventory.py` only lists files ending in `Test.java`/`IT.java`; the fixture (name ends in `Fixture`) is not a test file for it, `JqwikFailureHandlingTest` is covered by the existing `backend/indooro_server/src/test/java/` prefix.
- jqwik writes the report to stdout; the test run output gets one expected failure report. Accepted; the javadoc says it is expected.

## Migration

None. Remove by deleting the two classes (and the dependency line if added).

## Open questions for the team

1. Should the fixture instead run with a fixed seed so the shrunk path is also stable? Not chosen: the shrunk sample is the minimum for any seed.
2. If the team wants the seed also printed by surefire for real failures (not only in the report), that is a surefire setting and not part of this change.
