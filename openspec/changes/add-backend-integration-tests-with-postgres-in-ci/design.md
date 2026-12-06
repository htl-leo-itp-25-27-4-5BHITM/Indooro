## Context

Verified state:

- `backend/indooro_server/pom.xml`: surefire 3.2.5 with `argLine @{jacocoArgLine}` and `net.bytebuddy.experimental=true`; jacoco-maven-plugin 0.8.15 `prepare-agent` writes the property `jacocoArgLine`; `quarkus-jacoco` is a test dependency; `%test.quarkus.jacoco.data-file=target/jacoco-quarkus.exec` in `application.properties`. No failsafe.
- `application.properties`: `%test.quarkus.flyway.migrate-at-start=false`, `%test.quarkus.datasource.password=test-only-not-a-secret`, default JDBC URL `jdbc:postgresql://${DB_HOST:localhost}:${DB_PORT:5432}/${DB_NAME:indooro}`, user `${DB_USERNAME:indooro}`. The CI service container matches these defaults.
- `CatalogImportSessionPostgresTest` (surefire, runs in CI) enables Flyway with a `QuarkusTestProfile`, skips locally when PostgreSQL is unreachable and fails when `CI=true`. It cleans only its own rows.
- `UnderlayPostgresIT` and `RetentionAnonymisationPostgresIT` use the injected `DataSource`, clean their own rows in `@AfterEach`, and need a migrated schema (they assume Flyway ran: the Javadoc says "run explicitly against an isolated PostgreSQL database with Flyway enabled").
- `StoreOnboardingFullRunIT` needs `-Dfullrun.payload`, an OpenSearch on port 59200 and `FULLRUN_DB_PASSWORD`; started by `scripts/ops/full_run/run_full_local.sh` with `-Dtest=StoreOnboardingFullRunIT`.
- Local evidence (this planning session): with a `postgres:16` container on a free port and `DB_PORT` set, the two ITs pass (8 tests) via surefire `-Dtest`, and via a failsafe plugin added to a scratch copy of the pom (`mvn -B verify -Dtest=NoSuchTestXyz -Dsurefire.failIfNoSpecifiedTests=false`): failsafe ran in phase `integration-test`, wrote `TEST-*.xml` and `failsafe-summary.xml` (completed 8, errors 0, failures 0, skipped 0), BUILD SUCCESS. The Quarkus `build` goal in `package` did not interfere.

## Goals / Non-Goals

Goals: every `*IT.java` that needs only PostgreSQL runs in `mvn -B verify` on CI and is proven to have run; local `mvn verify` without a database stays usable; `mvn test` stays fast and database free for the ITs; the manual full-run IT stays manual.

Non-Goals: new integration tests, test containers, a second database version, running ITs for PRs to `eng/integration`, changing the surefire configuration, coverage thresholds.

## Decisions

### 1. Failsafe, not renaming and not a surefire include

Add `maven-failsafe-plugin` for `**/*IT.java`. Alternatives: (a) rename the ITs to `*PostgresTest` so surefire runs them: loses the naming convention that other changes already use (`AuditLogGuardPostgresIT`, `StoreStaffRoleMigrationIT`) and puts slow database tests into `mvn test`; (b) add `**/*IT.java` to the surefire includes: same drawback, and `-Dtest=` runs would mix. Failsafe is the standard split: `mvn test` unit and surefire-integration tests, `mvn verify` additionally ITs. The CI command `mvn -B verify` (inventory entry `backend-java`) does not change.

Configuration copies surefire's `argLine` and system property so the failsafe JVM gets the JaCoCo agent (the exec file uses `append=true` in the Maven plugin configuration; the Quarkus extension writes `jacoco-quarkus.exec`; the failsafe run adds its data to the same report) and the same ByteBuddy flag. `includes` is `**/*IT.java`; `excludes` is `**/StoreOnboardingFullRunIT.java`. Failsafe's `verify` goal is bound so that a failing IT fails the build after `post-integration-test`.

### 2. Availability rule: skip locally, fail in CI

`@RequiresPostgres` = `@ExtendWith(PostgresAvailabilityCondition.class)`. The condition opens a TCP connection to `DB_HOST:DB_PORT` (1000 ms timeout, defaults `localhost`, `5432`):

| Reachable | `CI` env | Result |
|---|---|---|
| yes | any | class runs |
| no | not `true` | `ConditionEvaluationResult.disabled("PostgreSQL nicht erreichbar - <Klasse> uebersprungen")` |
| no | `true` (case-insensitive) | the condition throws `ExtensionConfigurationException("PostgreSQL nicht erreichbar - in der CI duerfen die Integrationstests nicht uebersprungen werden.")`, the class fails |

The pure decision `decide(host, port, ciValue, probe)` is a static method with an injectable probe so it is unit-tested without a socket. The Quarkus JUnit extension (`@QuarkusTest`) is itself an `ExecutionCondition` and may start the application while it evaluates, and JUnit evaluates conditions in registration order. Therefore `@RequiresPostgres` is written above `@QuarkusTest` on the class so that it is registered first; this order is not verified at planning time and task 2.3 checks it. If the application still starts first (Flyway start-up error instead of a skip), the fallback is the existing `@BeforeAll` plus `Assumptions`/`fail` form of `CatalogImportSessionPostgresTest`, put into a small base class or static helper in `testsupport` that keeps the same table of results.

### 3. One migrate profile for all ITs

`PostgresMigrateProfile implements QuarkusTestProfile` with the override `quarkus.flyway.migrate-at-start=true` (no other key). Quarkus restarts the application when the profile changes, so ITs that share this one class cost one restart, and every IT also runs on a fresh database (the CI service starts empty; `CatalogImportSessionPostgresTest` uses an equivalent private profile and is not touched). `StoreOnboardingFullRunIT` keeps its own profile and is excluded anyway.

### 4. CI proof that nothing was skipped

A green `mvn verify` proves little if the condition skips everything (for example a wrong port). `scripts/ci/check_failsafe_reports.py` (standard library) takes `--module backend/indooro_server` (default), `--manual StoreOnboardingFullRunIT` (repeatable) and `--reports target/failsafe-reports`. Rules, each with its own message and exit code 1:

1. Every `*IT.java` under `src/test/java` that is not in `--manual` has a file `TEST-<package>.<Class>.xml` in the report directory.
2. That file has `tests` greater than 0, and `skipped` equals 0 (attributes of the `testsuite` element; a missing attribute counts as an error).
3. The report directory exists (a missing directory means failsafe never ran).
4. A manual class that has a report is allowed; a name in `--manual` that matches no file is an error (stale argument).

Exit 0 otherwise. The step runs only in CI (`ci.yaml`), after `mvn -B verify`, and is itself unit-tested with temporary directories (spec scenarios). It does not parse Maven output and needs no network.

### 5. Workflow change is additive

In `backend-test`: one step `Check that integration tests ran` after `mvn -B verify` (`python3 -I scripts/ci/check_failsafe_reports.py --manual StoreOnboardingFullRunIT`), and the path `backend/indooro_server/target/failsafe-reports/` added to the existing upload step list (a new upload step named `backend-failsafe-reports`, `if: always()`, `if-no-files-found: warn`, 14 days; the existing steps are not edited). No `continue-on-error`, no `|| true`. The existing `postgres:16` service is reused unchanged.

### 6. Test data isolation

The ITs already delete their rows by fixed UUID in `@AfterEach`. This change does not change them. A new IT that does not clean up can break `CatalogImportSessionPostgresTest` (same database); the support Javadoc says so. The audit-log guard trigger of `add-admin-audit-log` blocks `DELETE FROM audit_logs` unless `SET LOCAL indooro.audit_purge = 'on'` is used: that change owns the adaptation of `UnderlayPostgresIT.clearStore`, and after both are merged the IT run in CI is what proves it works.

## Risks

- Run time of `mvn verify` rises by about 40 seconds (two application starts of about 20 s each, measured on this machine: 38 s and 3 s in class time plus start-up). Mitigation: one shared profile.
- The first failsafe run on GitHub may show an environment difference (for example a different PostgreSQL default). Mitigation: the existing service already runs `CatalogImportSessionPostgresTest` with the same defaults.
- A future IT that needs OpenSearch or another service will fail in CI if the service is missing: the failure is the intended signal.
- pom conflicts with EP-68 (adds a test dependency) and EP-70: textual, keep both.

## Migration

None. No data, API or deployment change. Local developers without Docker see the ITs skipped with a German reason.

## Open questions for the team

1. `ci.yaml` runs only for pull requests to `main`: should the backend job also run for pull requests to `eng/integration`, so ITs are checked before the release pull request? (Same open question as EP-28; this change does not change triggers.)
2. Should the new step and the failsafe run become required status checks?
3. Should `StoreOnboardingFullRunIT` get a nightly CI job with OpenSearch and a generated payload? It is not decided here.
