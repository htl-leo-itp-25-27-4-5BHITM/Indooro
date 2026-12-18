# backend-test-port-safety Specification

## Purpose
Defines the rules that keep backend tests independent of fixed local ports (random HTTP test port, free ports for stubs, one OpenSearch port resolver) and the guard `scripts/ci/check_backend_test_ports.py`. Implemented in `backend/indooro_server/src/test` and `scripts/ci`.
## Requirements
### Requirement: Backend tests start their HTTP server on a random port

The test profile of the backend SHALL set `quarkus.http.test-port=0` so that every `@QuarkusTest` class and every failsafe integration test starts its HTTP server on a free port. No test source SHALL depend on port 8081.

#### Scenario: Port 8081 is occupied

- **GIVEN** another process listens on port 8081
- **WHEN** `mvn -B test -Dtest=CorsPolicyTest` runs in `backend/indooro_server`
- **THEN** the test passes and the Quarkus start log shows a listening port other than 8081

#### Scenario: Two runs at the same time

- **GIVEN** two `@QuarkusTest` classes started in two Maven processes at the same time on one machine
- **WHEN** both finish
- **THEN** neither failed with "Port ... already bound"

#### Scenario: Server runs on a bound random port

- **WHEN** a `@QuarkusTest` class reads the configuration value `quarkus.http.test-port` after start-up
- **THEN** it is greater than 0 and not 8081 (Quarkus replaces the configured `0` by the port it bound)

### Requirement: Stub servers in tests use a free port chosen at run time

A test that starts a local stub server SHALL take its port from `TestPorts.freePort()` or bind port `0`; it SHALL NOT declare a fixed port constant. `OpenAiRankingClientTimeoutTest` and `OpenAiRankingBulkheadTest` SHALL use `TestPorts.freePort()` for `STUB_PORT`.

#### Scenario: Free port is usable

- **WHEN** `TestPorts.freePort()` is called twice
- **THEN** each result is in the range 1 to 65535 and a `ServerSocket` can bind it right after the call

#### Scenario: Stub test with a busy former port

- **GIVEN** another process listens on port 18761
- **WHEN** `OpenAiRankingClientTimeoutTest` runs
- **THEN** it passes

#### Scenario: Guard rejects a fixed stub port

- **GIVEN** a test source with `static final int STUB_PORT = 18761;`
- **WHEN** `scripts/ci/check_backend_test_ports.py` scans it
- **THEN** the checker reports a finding for that file and exits with code 1

### Requirement: One rule resolves the OpenSearch port of every test class

All backend test classes that connect to a real OpenSearch SHALL obtain the port from `TestPorts.openSearchPort`: `SEARCH_QUALITY_PORT` first, then `STORE_ISOLATION_OPENSEARCH_PORT`, then 9201. Blank values SHALL be ignored. A value that is not a number from 1 to 65535 SHALL raise an error that names the variable.

#### Scenario: Only the CI variable is set

- **GIVEN** `STORE_ISOLATION_OPENSEARCH_PORT=9200` and no `SEARCH_QUALITY_PORT`
- **WHEN** the port is resolved for `ProductReindexIntegrationTest`
- **THEN** the result is 9200

#### Scenario: Specific variable wins

- **GIVEN** `SEARCH_QUALITY_PORT=9301` and `STORE_ISOLATION_OPENSEARCH_PORT=9200`
- **WHEN** the port is resolved
- **THEN** the result is 9301

#### Scenario: Nothing set

- **GIVEN** neither variable is set (or both are blank)
- **WHEN** the port is resolved
- **THEN** the result is 9201 for every class, including `ProductKeyOpenSearchTest` and `CatalogImportSessionOpenSearchTest`

#### Scenario: Invalid value

- **GIVEN** `SEARCH_QUALITY_PORT=abc`
- **WHEN** the port is resolved
- **THEN** an `IllegalArgumentException` whose message contains `SEARCH_QUALITY_PORT` is thrown

#### Scenario: Existing resolver tests stay valid

- **WHEN** `SearchQualityDataTest` runs
- **THEN** all its cases pass unchanged

### Requirement: The Maven wrapper of the backend is executable in git

`backend/indooro_server/mvnw` SHALL have git mode `100755`.

#### Scenario: Fresh checkout

- **GIVEN** a fresh clone
- **WHEN** `cd backend/indooro_server && ./mvnw -v` runs
- **THEN** it starts without "permission denied"

#### Scenario: Mode regression is caught

- **GIVEN** the index entry of `backend/indooro_server/mvnw` has mode `100644`
- **WHEN** the unit tests of `scripts/ci` run
- **THEN** the guard test fails and names the file

### Requirement: A guard keeps the port rules in CI

`scripts/ci/check_backend_test_ports.py` SHALL check, from the repository files, (a) the mode of `mvnw`, (b) the line `%test.quarkus.http.test-port=0` in `application.properties`, and (c) that no Java test source declares a fixed port constant or uses the literals 8081, 18761 or 18762 outside a documented allow-list. Its unit tests SHALL run the checker against the real repository so that the existing `scripts/ci` unit test step of `extra-tests.yaml` fails on a regression.

#### Scenario: Repository is clean

- **WHEN** `python3 -I scripts/ci/check_backend_test_ports.py` runs at the repository root
- **THEN** it prints no finding and exits with code 0

#### Scenario: Property removed

- **GIVEN** `application.properties` without the test-port line
- **WHEN** the checker runs on it
- **THEN** it reports a finding for the property and exits with code 1

#### Scenario: Allow-listed default

- **GIVEN** `TestPorts.java` declares the default 9201 as a constant
- **WHEN** the checker scans the test sources
- **THEN** it reports no finding for that file

