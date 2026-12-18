# backend-integration-testing Specification

## Purpose
Defines how the backend runs its `*IT` integration tests (failsafe in `mvn verify`), how tests that need PostgreSQL or OpenSearch skip locally and fail in CI when the service is missing, and how CI proves that the integration tests ran (`scripts/ci/check_failsafe_reports.py`). Implemented in `backend/indooro_server/pom.xml`, `src/test/java/at/htl/testsupport` and `.github/workflows/ci.yaml`.
## Requirements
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

### Requirement: Backend tests probe service ports through one helper
Backend test code under `src/test/java` SHALL check whether a service port accepts connections only through `at.htl.testsupport.ServiceProbe`. A test class SHALL NOT declare its own socket probe (a method named `isReachable`, or any `new Socket(` outside `ServiceProbe`), except the documented allow list of the guard test. The probe SHALL return true when the connection is accepted within the timeout and false on any `IOException` or timeout, and SHALL close its socket. OpenSearch test classes SHALL obtain their reachability through `OpenSearchAvailability.probe(port)` and decide through `OpenSearchAvailability.require(...)`. Replacing a private probe with the helper SHALL NOT change the outcome of any test class: reachable runs, unreachable without `CI=true` is skipped, unreachable with `CI=true` fails. A build SHALL fail when a new inline probe is added.

> **Status 2026-12-12 — PARTLY MET:** `ServiceProbeTest.listeningPortIsReachable` failed in the local run on macOS (JDK 24) on 2026-12-12 (`ServiceProbe.isReachable` returned false for a loopback `ServerSocket`); CI on Linux is green. The cause was not diagnosed. Tracked: none.

#### Scenario: Probe of a listening port
- **GIVEN** a `ServerSocket` is bound to a free loopback port chosen by `TestPorts.freePort()`
- **WHEN** `ServiceProbe.isReachable("localhost", port, 500)` is called
- **THEN** it returns true and the probing socket is closed

#### Scenario: Probe of a closed port
- **GIVEN** a loopback port that was free and is closed again
- **WHEN** `ServiceProbe.isReachable("localhost", port, 500)` is called
- **THEN** it returns false and no exception is thrown

#### Scenario: OpenSearch probe uses the local 500 ms probe
- **GIVEN** a listening loopback port
- **WHEN** `OpenSearchAvailability.probe(port)` is called
- **THEN** it returns true, and it returns false for the same port after the listener is closed

#### Scenario: A new inline probe fails the guard
- **GIVEN** a source tree in which one test class declares `private static boolean isReachable(String host, int port)` with a `new Socket()` body
- **WHEN** the guard scans the sources
- **THEN** it reports that file and line, and names `ServiceProbe` as the place for the probe

#### Scenario: The allow list and comments do not trigger the guard
- **GIVEN** `ServiceProbe.java`, an allow-listed class that uses `new Socket(`, and a class that mentions `new Socket(` only in a comment or a string
- **WHEN** the guard scans the sources
- **THEN** it reports no violation

#### Scenario: The real test tree is clean
- **WHEN** the guard scans `backend/indooro_server/src/test/java`
- **THEN** it reports no violation

#### Scenario: Outcomes of the converted classes are unchanged
- **GIVEN** the `backend-test` job with an OpenSearch and a PostgreSQL service
- **WHEN** the job runs on the head of the change
- **THEN** every converted test class reports the same `Tests run` and `Skipped` as in the baseline run recorded before the change, and the classes of the OpenSearch rule report `Skipped: 0`

#### Scenario: Unreachable service keeps the CI rule after conversion
- **GIVEN** no OpenSearch is listening on the configured port
- **WHEN** a converted OpenSearch class runs without `CI=true`, and again with `CI=true`
- **THEN** the first run reports the class as skipped with a reason starting `OpenSearch nicht erreichbar`, and the second reports it as failed naming the port and the class

### Requirement: OpenSearch integration tests skip locally and fail in CI when the service is missing
Every backend test class that needs a real OpenSearch SHALL decide through one shared function `OpenSearchAvailability.decide(reachable, ci, port, className)`. When OpenSearch is reachable on the configured port the class SHALL run. When it is not reachable and the environment variable `CI` is not `true` (case-insensitive), the class SHALL be skipped with a reason that starts with `OpenSearch nicht erreichbar`. When it is not reachable and `CI` is `true`, the class SHALL fail with a message that names the port and the class and says that skipping is not allowed in CI; a test class SHALL NOT pass silently as skipped in CI because OpenSearch is missing. The decision function SHALL NOT read the environment or probe a socket itself.

#### Scenario: OpenSearch reachable
- **GIVEN** the probe reports the OpenSearch port reachable
- **WHEN** the decision is made with `ci` null, empty, `false`, `true` or `TRUE`
- **THEN** the outcome is run and no skip or failure is raised

#### Scenario: OpenSearch unreachable on a developer machine
- **GIVEN** the probe reports the port unreachable and `ci` is null, empty or `false`
- **WHEN** the decision is made and applied
- **THEN** the outcome is skip, the reason starts with `OpenSearch nicht erreichbar` and names the port, and the test is reported as skipped (aborted assumption)

#### Scenario: OpenSearch unreachable in CI
- **GIVEN** the probe reports the port unreachable and `ci` is `true` or `TRUE`
- **WHEN** the decision is made and applied
- **THEN** the outcome is fail, the message contains the port and the class name and states that skipping is not allowed in CI, and the test is reported as failed (assertion failure), not as skipped

#### Scenario: Every OpenSearch test class uses the shared decision
- **WHEN** `src/test/java` is searched for `getenv("CI")` and `isCi()`
- **THEN** the only hits are `PostgresAvailabilityCondition`, `OpenSearchAvailability` and the classes that decide for PostgreSQL

#### Scenario: Tests do not change the REST contract
- **WHEN** the OpenAPI export runs after the change
- **THEN** the generated document equals the committed one; no test class adds an operation

