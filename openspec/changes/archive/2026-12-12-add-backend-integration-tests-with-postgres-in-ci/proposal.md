## Why

Backend integration tests against a real PostgreSQL exist, pass, and are never run by CI. Evidence (verified in this worktree):

- Three classes match `*IT.java` under `backend/indooro_server/src/test/java`: `resource/admin/UnderlayPostgresIT`, `admin/service/RetentionAnonymisationPostgresIT` and `fullrun/StoreOnboardingFullRunIT`. `backend/indooro_server/pom.xml` has `maven-surefire-plugin` 3.2.5 (default includes `**/*Test.java`, `**/Test*.java`, `**/*Tests.java`, `**/*TestCase.java`) and no `maven-failsafe-plugin`, so `mvn -B verify` never executes them (audit `docs/engineering/audit/04-tests-ci-openspec.md` section 2 note, key findings 1 and 2; open question 2 of `openspec/changes/extend-ci-test-coverage/design.md`).
- The CI job `backend-test` in `.github/workflows/ci.yaml` already has a `postgres:16` service container (added with `CatalogImportSessionPostgresTest`, user `indooro`, database `indooro`, port 5432, password equal to `%test.quarkus.datasource.password`). The infrastructure for the ITs is therefore present; only the plugin is missing.
- Verified locally with a `postgres:16` container: `mvn -B test -Dtest='UnderlayPostgresIT,RetentionAnonymisationPostgresIT' -Dquarkus.flyway.migrate-at-start=true` runs 8 tests green (7 + 1). With a scratch copy of the pom that adds `maven-failsafe-plugin` 3.2.5 (includes `**/*IT.java`, excludes `**/StoreOnboardingFullRunIT.java`), `mvn -B verify -Dtest=NoSuchTestXyz -Dsurefire.failIfNoSpecifiedTests=false` runs the same 8 tests in the `integration-test` phase, writes `target/failsafe-reports/` and ends with `BUILD SUCCESS`.
- Other planned changes write more `*IT.java` classes and rely on running them by hand: `add-admin-audit-log` (`AuditLogGuardPostgresIT`, tasks 1.7 and 7.2, tagged `(Lokal: PostgreSQL)`), `add-store-staff-roles` (`StoreStaffRoleMigrationIT`, task 1.7). Without this change their PostgreSQL behaviour (triggers, migrations) stays unchecked in CI.
- `StoreOnboardingFullRunIT` is a different kind of test: it runs only with the system property `fullrun.payload`, needs a local OpenSearch on port 59200 and is started by `scripts/ops/full_run/run_full_local.sh`. It must stay manual.

## What Changes

- `backend/indooro_server/pom.xml`: add `maven-failsafe-plugin` (same version property as surefire, `3.2.5`, Apache-2.0, already a Maven core plugin family, no new account) with goals `integration-test` and `verify`, the same `argLine` (`@{jacocoArgLine}`) and `net.bytebuddy.experimental` property as surefire, `includes` `**/*IT.java`, `excludes` `**/StoreOnboardingFullRunIT.java`. `mvn test` does not run ITs; `mvn verify` does.
- New test support in `backend/indooro_server/src/test/java/at/htl/testsupport/`: JUnit 5 annotation `@RequiresPostgres` (an `ExecutionCondition`): PostgreSQL reachable (host `DB_HOST` default `localhost`, port `DB_PORT` default `5432`) means the class runs; unreachable means skipped locally with a German reason, and a failure when the environment variable `CI` is `true` (the rule `CatalogImportSessionPostgresTest` already uses). Shared `PostgresMigrateProfile` (`quarkus.flyway.migrate-at-start=true`) so that every IT works on a fresh database and all ITs share one Quarkus restart.
- `UnderlayPostgresIT` and `RetentionAnonymisationPostgresIT` get `@RequiresPostgres` and `@TestProfile(PostgresMigrateProfile.class)`; their Javadoc is updated (explicit manual run no longer the only way). No test body changes.
- New script `scripts/ci/check_failsafe_reports.py` (Python standard library) with unit tests: reads `target/failsafe-reports/TEST-*.xml` and the `*IT.java` files of the module and fails when an IT (except the named manual ones) has no report, has `tests="0"`, or has any skipped test.
- `.github/workflows/ci.yaml` job `backend-test`: one added step after `mvn -B verify` runs that script, plus the failsafe report directory added to an artifact upload. No existing step is edited or removed.
- Docs: one sentence in `docs/engineering/FACTS.md` (CI list). `docs/admin-rebuild/UNDERLAY_VERIFICATION.md` is not edited (dated verification record).

## Capabilities

### New Capabilities

- `backend-integration-testing`: which backend tests are integration tests, how they run (`mvn verify`), what they need, and how CI proves they actually ran and were not skipped.

### Modified Capabilities

- None. `backend-test-coverage-reporting` is unchanged (JaCoCo data of the failsafe run is appended to the same exec file; report content, not thresholds).

## Impact

- Files: `backend/indooro_server/pom.xml`; new `backend/indooro_server/src/test/java/at/htl/testsupport/RequiresPostgres.java`, `PostgresAvailabilityCondition.java`, `PostgresMigrateProfile.java` (plus a unit test of the condition logic with an injectable environment); edits of the two IT headers; new `scripts/ci/check_failsafe_reports.py` and `scripts/ci/test_check_failsafe_reports.py`; `.github/workflows/ci.yaml` (added steps); `.github/test-inventory.json` only if the checker of EP-28 needs no change (the `backend-java` prefix already covers `*IT.java`, and `scripts/ci/` is already a suite); `docs/engineering/FACTS.md`.
- API, database, Flyway, contract, admin-ui and its bundle: none. No production code is changed.
- Dependencies by EP id: none hard. Soft: EP-28 (merged: inventory, `extra-tests.yaml` runs `scripts/ci` tests), EP-92 (random test ports; independent), EP-48 and EP-49 (their ITs run in CI once this is merged; they are not edited here).
- Shared files that can conflict: `backend/indooro_server/pom.xml` (EP-68 adds a test dependency, EP-70 may add a plugin), `.github/workflows/ci.yaml` (lane `ci`: one writing session at a time).
- New dependencies: `maven-failsafe-plugin` 3.2.5 (Apache-2.0, Maven Central, same version as the surefire plugin already used). Free, no account, no secret (the CI database password is the existing documented test-only value).
- Cloud class: 1 (Docker with `postgres:16` runs on Linux; the first GitHub run is tagged `(Mensch: ...)`). Note: `ci.yaml` triggers only for pull requests to `main`, so the first CI proof comes with the release pull request or a manual run (open question 1).
- Not in the change: running `StoreOnboardingFullRunIT` in CI; new integration tests; changing the PostgreSQL version or the service container; running CI for PRs to `eng/integration` (open question of EP-28); converting `CatalogImportSessionPostgresTest` to the new support classes (it keeps its own guard); `@QuarkusIntegrationTest` or native image tests.
