## Why

`add-backend-property-tests` (EP-68, merged) specifies two scenarios that no test asserts. `docs/engineering/routine/SCENARIO-MATRIX.md` lists both as `fehlt` (lines 1391 and 1398):

- `Reachability analysis has property tests` / `Failure shrinks to a small layout`: a failing property reports a shrunk sample and the seed.
- `Property failures are reproducible and become example tests` / `Replay of a failed property`: with the seed `S` from a failed run, the same counterexample is generated again.

All backend properties pass, so nothing ever shows a failure report. The setup the scenarios rely on is real but untested: `backend/indooro_server/src/test/resources/junit-platform.properties` sets `jqwik.database = target/jqwik-database`, `jqwik.tries.default = 200` and `jqwik.reporting.onlyfailures = true`; `pom.xml` pins `net.jqwik:jqwik` 1.8.5 (test scope). If someone changes these (for example `jqwik.reporting.onlyfailures`, the database path, or a surefire filter), failures could lose their seed or their replay without any test noticing.

The scenarios are assertable. Verified 2026-12-07 in a scratch directory with the jars of `~/.m2` (jqwik 1.8.5, JUnit Platform launcher 1.10.0): a deliberately failing property run through `LauncherFactory` with `jqwik.database` pointing to a temp file prints `Shrunk Sample (9 steps)` with `arg0: [10]`, the original sample and `seed = 8203618056772760738` in the report, and a second launcher run on the same database logs `After Failure Handling: SAMPLE_FIRST, Previous Generation: <GenerationInfo(8203618056772760738, ...)>` and fails with the same sample and the same seed.

## What Changes

- A test-only fixture class with one deliberately failing property (not run by surefire, see design).
- One plain Jupiter test `JqwikFailureHandlingTest` that runs the fixture through the JUnit Platform launcher (jqwik engine, programmatic), with its own temporary database file, and asserts: shrunk counterexample, seed in the report, the same failure and seed on a second run, and the same original sample when replaying with `jqwik.failures.after.default=PREVIOUS_SEED`.
- The two `fehlt` rows in `SCENARIO-MATRIX.md` get this test as proof.
- Possibly one test-scope dependency line (`junit-platform-launcher`, version from the Quarkus BOM) if the launcher is not on the test classpath (task 0.2).

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `backend-property-testing` (introduced by `add-backend-property-tests`, not yet archived, so it has no `openspec/specs/backend-property-testing/` file yet): one ADDED requirement. The two existing scenarios keep their text.

## Impact

- Files: new `backend/indooro_server/src/test/java/at/htl/testsupport/harness/ShrinkingHarnessFixture.java`, new `backend/indooro_server/src/test/java/at/htl/testsupport/JqwikFailureHandlingTest.java`, `docs/engineering/routine/SCENARIO-MATRIX.md` (two rows), maybe `backend/indooro_server/pom.xml` (one test dependency; shared with EP-86, EP-92, EP-68, keep the edit to one added block).
- No production code, no API, no migration, no new library version (launcher is managed by the Quarkus 3.6.0 BOM, EPL-2.0, same family as the JUnit already used).
- Depends on: EP-68 merged (it is). Cloud class 1.
- Not in the change: any new property of product code, shrinking quality of the real generators (the real layouts are not made to fail), CI seed policy (EP-68 open question 2), the Swift side (EP-69).
