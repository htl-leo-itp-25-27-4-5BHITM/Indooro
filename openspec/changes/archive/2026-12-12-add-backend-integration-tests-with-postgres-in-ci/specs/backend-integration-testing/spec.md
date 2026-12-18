## ADDED Requirements

### Requirement: Backend integration tests run in the verify phase
The backend build SHALL run every test class whose name ends in `IT` under `backend/indooro_server/src/test/java` with the Maven failsafe plugin in the `integration-test` phase, and SHALL fail the build in the `verify` goal when one of them fails. The class `StoreOnboardingFullRunIT` SHALL be excluded because it is a manual end-to-end run. `mvn test` MUST NOT run classes named `*IT`.

#### Scenario: Verify runs the PostgreSQL integration tests
- **GIVEN** a reachable PostgreSQL with the CI defaults and a checkout of the repository
- **WHEN** `mvn -B verify` runs in `backend/indooro_server`
- **THEN** the files `target/failsafe-reports/TEST-at.htl.resource.admin.UnderlayPostgresIT.xml` and `TEST-at.htl.admin.service.RetentionAnonymisationPostgresIT.xml` exist and the build ends successfully

#### Scenario: A failing integration test fails the build
- **GIVEN** an integration test that fails
- **WHEN** `mvn -B verify` runs
- **THEN** the build ends with a failure in the failsafe `verify` goal and the report names the class

#### Scenario: Test phase does not run integration tests
- **WHEN** `mvn -B test` runs in `backend/indooro_server`
- **THEN** no `*IT` class is executed and no `target/failsafe-reports` directory is written

#### Scenario: The full-run test stays manual
- **WHEN** `mvn -B verify` runs
- **THEN** `StoreOnboardingFullRunIT` is not executed and `scripts/ops/full_run/run_full_local.sh` (surefire with `-Dtest=StoreOnboardingFullRunIT`) still works

### Requirement: PostgreSQL integration tests skip locally and fail in CI when the database is missing
A test class annotated `@RequiresPostgres` SHALL run when TCP port `DB_PORT` (default 5432) on `DB_HOST` (default `localhost`) accepts a connection. When it does not, the class SHALL be skipped with a German reason if the environment variable `CI` is not `true`, and SHALL fail with a German message if `CI` is `true` (case-insensitive). Such classes SHALL run on a database migrated by Flyway through the shared profile `PostgresMigrateProfile`.

#### Scenario: Database reachable
- **GIVEN** the probe reports the port reachable
- **WHEN** the condition is evaluated with any value of `CI`
- **THEN** the class is enabled

#### Scenario: Database unreachable on a developer machine
- **GIVEN** the probe reports the port unreachable and `CI` is unset
- **WHEN** the condition is evaluated
- **THEN** the class is disabled and the reason starts with `PostgreSQL nicht erreichbar`

#### Scenario: Database unreachable in CI
- **GIVEN** the probe reports the port unreachable and `CI` is `true` or `TRUE`
- **WHEN** the condition is evaluated
- **THEN** evaluation fails with an `ExtensionConfigurationException` whose message names the CI rule

#### Scenario: Defaults for host and port
- **GIVEN** neither `DB_HOST` nor `DB_PORT` is set
- **WHEN** the condition decides
- **THEN** it probes `localhost` port 5432

### Requirement: CI proves that the integration tests ran
CI SHALL run `scripts/ci/check_failsafe_reports.py` after the Maven verify step of the backend job. The script SHALL exit with 1 and name the cause when the failsafe report directory is missing, when an `*IT.java` class that is not named as manual has no report file, when its report has zero tests, or when its report has a skipped test; a manual class named on the command line that matches no file SHALL also fail. It SHALL exit with 0 otherwise.

#### Scenario: All integration tests ran
- **GIVEN** two IT files and two reports with `tests="3" skipped="0"` and `tests="1" skipped="0"`
- **WHEN** the script runs
- **THEN** it exits with 0

#### Scenario: Report directory missing
- **GIVEN** an IT file and no report directory
- **WHEN** the script runs
- **THEN** it exits with 1 and the message names the directory

#### Scenario: Integration test without report
- **GIVEN** an IT file `FooIT.java` and a report directory without `TEST-...FooIT.xml`
- **WHEN** the script runs
- **THEN** it exits with 1 and names `FooIT`

#### Scenario: Skipped integration test
- **GIVEN** a report with `skipped="1"`
- **WHEN** the script runs
- **THEN** it exits with 1 and names the class and the skipped count

#### Scenario: Zero tests
- **GIVEN** a report with `tests="0"`
- **WHEN** the script runs
- **THEN** it exits with 1 and names the class

#### Scenario: Manual class is allowed to be absent
- **GIVEN** `StoreOnboardingFullRunIT.java` without a report and `--manual StoreOnboardingFullRunIT`
- **WHEN** the script runs
- **THEN** that class is not reported

#### Scenario: Stale manual name
- **GIVEN** `--manual DoesNotExistIT` and no such file
- **WHEN** the script runs
- **THEN** it exits with 1 and names `DoesNotExistIT`
