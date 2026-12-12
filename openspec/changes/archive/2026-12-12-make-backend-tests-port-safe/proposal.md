## Why

Several agents and developers run the backend test suite on one machine at the same time. PRs #318 ("Port 8081 already bound ... several classes errored"), #365 ("first attempt failed only on the shared test port 8081", "`backend/indooro_server/mvnw` is not executable") and #373 ("`mvnw` is not executable in the repo (run with `sh ./mvnw`)") name the same three gaps, and `AGENT-BRIEF.md` works around them by hand ("pass `-Dquarkus.http.test-port=0`"). Verified in this worktree (base `eng/integration` 564644e3):

- **Quarkus test HTTP port is the default 8081.** `backend/indooro_server/src/main/resources/application.properties` sets `quarkus.http.port=8080` (line 88) and no `quarkus.http.test-port`; no test file names 8081 (`grep -rn 8081 src/test` is empty), so every `@QuarkusTest` class binds 8081. A second Maven run on the same machine fails with "Port 8081 already bound". With `-Dquarkus.http.test-port=0` a `@QuarkusTest` class starts on a random port (checked: `mvn -B -q test -Dtest=CorsPolicyTest -Dquarkus.http.test-port=0` is green and logs `Listening on: http://localhost:46021`).
- **Two tests bind fixed stub ports.** `OpenAiRankingClientTimeoutTest` (`STUB_PORT = 18761`) and `OpenAiRankingBulkheadTest` (`STUB_PORT = 18762`) start `OpenAiStubServer` on a fixed loopback port and pass it into their `QuarkusTestProfile` as `openai.base-url`. The same class run twice at once collides. (`OpenAiRankingClientTest` already uses `OpenAiStubServer.start(0)`.)
- **OpenSearch port resolution exists eight times and disagrees.** The tests that need a real OpenSearch connect to `localhost:<port>`; each class has its own copy of the lookup. `StoreIsolationOpenSearchIntegrationTest`, `OfflinePackageOpenSearchIntegrationTest` read `STORE_ISOLATION_OPENSEARCH_PORT` (default 9201); `ProductKeyOpenSearchTest` and `CatalogImportSessionOpenSearchTest` read the same variable but default to **9200**; `ProductWriteVisibilityIntegrationTest` and `ProductReindexIntegrationTest` read only `SEARCH_QUALITY_PORT` (default 9201); `SearchQualityTest` reads `SEARCH_QUALITY_PORT`, then `STORE_ISOLATION_OPENSEARCH_PORT`, then 9201 (`SearchQualityData.resolvePort`). Consequences: an agent that starts its own OpenSearch container on a free port must know which variable each class reads; and in CI, where `ci.yaml` line 244 sets only `STORE_ISOLATION_OPENSEARCH_PORT: "9200"`, `ProductWriteVisibilityIntegrationTest` and `ProductReindexIntegrationTest` look at 9201, find nothing and skip silently (their `@BeforeEach` uses `Assumptions.assumeTrue`).
- **`mvnw` is not executable.** `git ls-files -s backend/indooro_server/mvnw` shows mode `100644` (its shebang is `#!/bin/sh`); `backend/indooro_server/README.md` line 25 documents the workaround `sh ./mvnw test`, while the same README tells users to run `./mvnw test`.
- PostgreSQL is already configurable: `quarkus.datasource.jdbc.url` reads `${DB_HOST}`/`${DB_PORT}` (`application.properties` line 68) and the Postgres tests and EP-86's `@RequiresPostgres` read the same variables. This change documents it, it does not change it.

EP-86 (`add-backend-integration-tests-with-postgres-in-ci`, merged) added failsafe and `at/htl/testsupport/RequiresPostgres`, `PostgresAvailabilityCondition`, `PostgresMigrateProfile`. Its proposal names this change as "independent". Nothing here edits those files.

## What Changes

- `application.properties`: one line `%test.quarkus.http.test-port=0` next to the other `%test.` lines. Every `@QuarkusTest` and every failsafe IT then starts on a random port, with or without the `-D` flag.
- New test support `backend/indooro_server/src/test/java/at/htl/testsupport/TestPorts.java`: `freePort()` (bind `ServerSocket(0)`, read the port, close) and `openSearchPort(Map<String,String> env)` with one rule for all eight classes: `SEARCH_QUALITY_PORT`, then `STORE_ISOLATION_OPENSEARCH_PORT`, then default 9201; blank values ignored; a non-numeric value fails with a message that names the variable. `configuredOpenSearchPort()` reads environment first, then system properties of the same names (the behaviour the classes have today). Unit test `TestPortsTest`.
- The eight classes drop their private copies and call `TestPorts`. `OpenAiRankingClientTimeoutTest` and `OpenAiRankingBulkheadTest` take `STUB_PORT` from `TestPorts.freePort()`.
- `backend/indooro_server/mvnw` becomes executable in git (mode `100755`).
- A regression guard that needs no new CI job: `scripts/ci/check_backend_test_ports.py` with `scripts/ci/test_check_backend_test_ports.py`. The unit tests also run the checker over the real repository files, so the existing step `python3 -I -m unittest discover -s scripts/ci -p 'test_*.py'` of `extra-tests.yaml` (which also runs for pull requests to `eng/integration`) fails when `mvnw` loses its mode, `%test.quarkus.http.test-port=0` disappears, or a test source declares a fixed port constant again.
- `backend/indooro_server/README.md`: a short section "Running the tests next to other runs" with the free-port recipe (Postgres, OpenSearch container, environment variables) and the corrected `./mvnw` remark.

## Capabilities

### New Capabilities

- `backend-test-port-safety`: how backend tests choose their ports so that concurrent runs do not collide, and the guard that keeps it so.

### Modified Capabilities

- None. `backend-test-coverage-reporting` and (EP-86) `backend-integration-testing` are untouched.

## Impact

- Files: `backend/indooro_server/src/main/resources/application.properties` (one `%test.` line; the file is shared with the backend-platform lane, one-line edit), new `backend/indooro_server/src/test/java/at/htl/testsupport/TestPorts.java` and `TestPortsTest.java`, edits of `ProductKeyOpenSearchTest`, `CatalogImportSessionOpenSearchTest`, `StoreIsolationOpenSearchIntegrationTest`, `OfflinePackageOpenSearchIntegrationTest`, `ProductWriteVisibilityIntegrationTest`, `ProductReindexIntegrationTest`, `SearchQualityTest`/`SearchQualityData`, `OpenAiRankingClientTimeoutTest`, `OpenAiRankingBulkheadTest` (all under `backend/indooro_server/src/test/java/at/htl/`), mode of `backend/indooro_server/mvnw`, new `scripts/ci/check_backend_test_ports.py` and `scripts/ci/test_check_backend_test_ports.py`, `backend/indooro_server/README.md`.
- No production Java code, no `pom.xml` edit, no workflow edit, no API, no Flyway, no dependency.
- Dependencies by EP id: none hard. Soft EP-86 (merged; its support classes are read, not edited), EP-68 (`add-backend-property-tests`, edits `pom.xml` and adds tests; no shared file), EP-93 (same lane `ci`, browser tests, no shared file).
- Lane `ci` (the lane text covers "test configuration"); one writing session at a time with the other `ci` changes. The only file shared with a product lane is `application.properties` (one added `%test.` line).
- Cloud class: 1 (everything runs on Linux; the proof needs a Docker daemon only for the optional OpenSearch part, tagged `(Lokal: Docker)`).
- Behaviour change to be aware of: `ProductWriteVisibilityIntegrationTest` and `ProductReindexIntegrationTest` will run in CI after the unification instead of skipping silently (they then reach the CI OpenSearch on 9200). They must be verified against a local `opensearch:2.9.0` first; see `design.md` D3.
- Not in this change: CI triggers for pull requests to `eng/integration` (EP-28 open question), the failsafe wiring (EP-86), container-based test resources (Testcontainers/Dev Services: new dependency, different design), parallel test execution inside one Maven run, `StoreOnboardingFullRunIT` (manual; its ports are already `-Dfullrun.os.port`), the Playwright and admin-ui ports (EP-93), the `build.sh` mode.
