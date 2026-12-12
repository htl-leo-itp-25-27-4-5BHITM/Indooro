## Context

Verified in the worktree (base `eng/integration` 564644e3):

- `quarkus.http.port=8080` (`application.properties` line 88); no `quarkus.http.test-port` anywhere in `src/main/resources`, `src/test/resources` or `pom.xml` (`grep -rn "test-port" backend/indooro_server/src backend/indooro_server/pom.xml .github` is empty). The Quarkus default for tests is 8081. `grep -rn 8081 backend/indooro_server/src` is empty, so no test depends on the number. No test uses `RestAssured.port` or `@TestHTTPResource`; RestAssured is configured by the Quarkus test extension, which honours a random port (run: `mvn -B -q test -Dtest=CorsPolicyTest -Dquarkus.http.test-port=0` green, `Listening on: http://localhost:46021`).
- Fixed stub ports: `OpenAiRankingClientTimeoutTest.STUB_PORT = 18761`, `OpenAiRankingBulkheadTest.STUB_PORT = 18762`. Both build `getConfigOverrides()` of a `QuarkusTestProfile` from the constant, which Quarkus evaluates before `@BeforeAll`, so the port has to be known when the class is loaded. `OpenAiStubServer.start(int port)` accepts `0`; `OpenAiStubServer.port()` returns the real one.
- OpenSearch port lookup, per class (variable, default): `StoreIsolationOpenSearchIntegrationTest` (STORE_ISOLATION, 9201), `OfflinePackageOpenSearchIntegrationTest` (STORE_ISOLATION, 9201), `ProductKeyOpenSearchTest` (STORE_ISOLATION, 9200), `CatalogImportSessionOpenSearchTest` (STORE_ISOLATION, 9200), `ProductWriteVisibilityIntegrationTest` (SEARCH_QUALITY, 9201), `ProductReindexIntegrationTest` (SEARCH_QUALITY, 9201), `SearchQualityTest` via `SearchQualityData.configuredPort()` (SEARCH_QUALITY, then STORE_ISOLATION, then 9201; unit tested in `SearchQualityDataTest`: `resolvePort(Map.of("STORE_ISOLATION_OPENSEARCH_PORT","9200")) == 9200`, defaults 9201, blank ignored). All classes check reachability with a 500 ms socket connect and skip locally or (with `CI=true`) fail, except the two SEARCH_QUALITY classes which only skip (`Assumptions.assumeTrue`).
- `ci.yaml` job `backend-test` sets `STORE_ISOLATION_OPENSEARCH_PORT: "9200"` (line 244) and has `postgres:16` and `opensearch` service containers on 5432 and 9200 (lines 166 to 175). It sets no `SEARCH_QUALITY_PORT`.
- `PostgresAvailabilityCondition` (EP-86) and `CatalogImportSessionPostgresTest` read `DB_HOST`/`DB_PORT` (default 5432); the application does the same through `quarkus.datasource.jdbc.url`.
- `git ls-files -s backend/indooro_server/mvnw` is `100644`; the file starts with `#!/bin/sh`; `.mvn/wrapper/maven-wrapper.properties` exists. `backend/indooro_server/build.sh` is also `100644`. `scripts/**/*.sh` files are `100755`.
- `extra-tests.yaml` runs `python3 -I -m unittest discover -s scripts/ci -p 'test_*.py'` (line 192) for pull requests to `main` and `eng/integration`; `.github/test-inventory.json` already lists `scripts/ci/` and `backend/indooro_server/src/test/java/` as suites (a new test file under those prefixes needs no inventory edit).

## Goals / Non-Goals

Goals:

1. Two `mvn -B verify` runs on one machine do not collide on a port that this repository chooses (HTTP test port, stub ports); the only ports that stay machine-global are those of the external services the operator starts (Postgres, OpenSearch), and for those one documented variable each is enough.
2. One OpenSearch port rule for all test classes.
3. `./mvnw` works on a fresh checkout.
4. The three facts cannot silently regress.

Non-goals: running Postgres or OpenSearch automatically (Testcontainers/Dev Services), parallelising a run, changing the CI service containers, making the `StoreOnboardingFullRunIT` automatic.

## Decisions

### D1. `%test.quarkus.http.test-port=0` in `application.properties`

Alternatives: (a) `<quarkus.http.test-port>0</quarkus.http.test-port>` in `systemPropertyVariables` of surefire and failsafe in `pom.xml`: does not cover IDE runs, needs two edits in a file that EP-68 and EP-86 also edit, and a command-line `-D` overrides it anyway; (b) keep the manual `-D` flag: what happens today, fails when forgotten. Chosen: one profile line. A command-line `-Dquarkus.http.test-port=8081` still wins. The `%test.` prefix keeps `quarkus.http.port=8080` for dev and prod untouched. No `test-ssl-port` entry: no test starts TLS (`grep -rni ssl src/test` finds only unrelated words (`RequestContext...` logger names); re-checked in task 0.3).

Risk: a test that derives an absolute URL from 8081 would break. None exists (grep above); the guard test of group 4 additionally bans the literal `8081` in test sources.

### D2. `TestPorts` in `at.htl.testsupport`

```java
public final class TestPorts {
    public static int freePort() throws IOException       // ServerSocket(0, 1, loopback), read port, close
    public static int openSearchPort(Map<String,String> env) // SEARCH_QUALITY_PORT, STORE_ISOLATION_OPENSEARCH_PORT, 9201
    public static int configuredOpenSearchPort()            // System.getenv first, then System.getProperty, same keys
}
```

`openSearchPort` is the existing `SearchQualityData.resolvePort` generalised; `SearchQualityData.resolvePort` and `configuredPort` become one-line delegations so `SearchQualityDataTest` stays valid unchanged. The default stays 9201 (not the 9200 of the application, so a developer's real OpenSearch on 9200 is never touched by tests that create and delete indices); the two classes that defaulted to 9200 change to 9201, and CI is unaffected because it sets `STORE_ISOLATION_OPENSEARCH_PORT=9200`. A non-numeric value throws `IllegalArgumentException("<NAME> must be a port number, got '<value>'")` instead of a bare `NumberFormatException`.

`freePort()` has a small race (the port is free when probed, someone else could take it before the stub binds). The window is milliseconds, the alternative (starting the stub inside `getConfigOverrides()` and keeping it in a static field) is more code and ties the stub's lifetime to the profile. Accepted; the stub start fails loudly (`BindException`) if it ever happens.

Alternatives for the OpenSearch tests: start a container from the test (Testcontainers: new test dependency, Docker needed for every run, differs from the CI service container); not chosen, out of scope.

### D3. Unification activates two CI tests

`ProductWriteVisibilityIntegrationTest` and `ProductReindexIntegrationTest` currently skip in CI (variable not set there). After D2 they resolve 9200 in CI and run against the service container, each in its own index (`INDEX`, `SOURCE`/`PREFIX`/`ALIAS` constants, never the product index). Plan: the implementer first runs both against a local `opensearch:2.9.0` (`docker run ... -p 127.0.0.1:<free>:9200 ...`) and records the result. If they pass, the activation is the intended gain (a real test no longer silently skipped). If one fails for a reason unrelated to ports, keep its old resolution (`SEARCH_QUALITY_PORT` only, constant moved into the class with a comment), record it in the PR under "Found, not fixed" and open an idea in the queue. Either way the spec scenario only requires one rule for all classes that use `TestPorts.openSearchPort`.

### D4. Mode of `mvnw`

`git update-index --chmod=+x backend/indooro_server/mvnw` (committed as a mode change, content identical). The README line "If the wrapper is not executable on your local checkout, use `sh ./mvnw test`" stays valid for Windows checkouts and is rewritten as such. `build.sh` is out of scope (open question 2).

### D5. Guard without a new CI job

`scripts/ci/check_backend_test_ports.py` (standard library) exposes pure functions and a `main()`:

- `check_mvnw_mode(ls_files_output)`: the `git ls-files -s backend/indooro_server/mvnw` line must start with `100755`; outside a git work tree (source tarball) the check returns "skipped" with a reason.
- `check_test_port_property(properties_text)`: a line `%test.quarkus.http.test-port=0` (whitespace around `=` tolerated, not commented out).
- `find_fixed_ports(java_sources: dict[path, text])`: flags `static final int <NAME containing PORT> = <digits>` (today: the two `STUB_PORT` constants and five `DEFAULT_PORT` constants, in `StoreIsolationOpenSearchIntegrationTest`, `OfflinePackageOpenSearchIntegrationTest`, `ProductWriteVisibilityIntegrationTest`, `ProductReindexIntegrationTest` and `SearchQualityData`, which groups 1 and 2 remove; `ProductKeyOpenSearchTest` and `CatalogImportSessionOpenSearchTest` use an inline `9200` in a ternary, no constant) and the literals `8081`, `18761`, `18762` (comments stripped first), outside an allow-list that lives in the script with one reason per entry. The only entry at the start is `TestPorts.java` (the 9201 default of the shared rule). `StoreOnboardingFullRunIT` needs no entry: its `59200` is the default of a system property inside a call, not a constant; `docs/pilot-readiness/operations/SECRET_ROTATION.md` mentions 8081 for a `kubectl port-forward` and is not scanned.

The unit tests feed small fixture strings for every rule (mode `100644` fails, `100755` passes, property absent fails, constant `STUB_PORT = 18761` fails, `freePort()` call passes) and one test runs `main()` against the real repository root. Because `extra-tests.yaml` runs `discover -s scripts/ci`, the guard is part of CI for pull requests to `main` and `eng/integration` without a workflow edit. Alternative: a step in `ci.yaml` job `backend-test`: needs a workflow edit in a file other `ci` changes also touch; not needed.

### D6. Documentation

README section in `backend/indooro_server/README.md` (English, like the file): the HTTP test port is random by itself; Postgres via `DB_HOST`/`DB_PORT` (tests that need it use `@RequiresPostgres` and skip locally); OpenSearch via `SEARCH_QUALITY_PORT` or `STORE_ISOLATION_OPENSEARCH_PORT`; a concrete recipe with `docker run -p 127.0.0.1:<free>:5432` / `:9200` using the container settings of `ci.yaml` (postgres:16, user `indooro`, database `indooro`, password equal to `%test.quarkus.datasource.password`; `opensearch:2.9.0`, `discovery.type=single-node`, `plugins.security.disabled=true`). No secret is printed: the password named in the README is the value that already stands in `application.properties` for the `%test` profile.

## Data shapes

`TestPorts.openSearchPort(env)` input: any `Map<String,String>`; output: int in 1..65535 or `IllegalArgumentException` for non-numeric or out-of-range values. Checker result: a list of `(rule, path, message)` findings; exit code 0 without findings, 1 otherwise, 2 for usage errors.

## Error cases

- `freePort()` cannot bind (no loopback): the `IOException` propagates and the test fails with that message.
- Variable set to `abc` or `70000`: `IllegalArgumentException` naming the variable.
- Guard run outside git: mode check skipped with an explicit line in the output, the other rules still run.
- Test source with a fixed port inside a Java text block or comment: the scan strips `//` and `/* */` comments before matching; a text block is not parsed (accepted false positives go to the allow-list with a reason).

## Risks / Trade-offs

- A random HTTP port changes log lines that scripts might grep (`Listening on: http://localhost:8081`). `grep -rn "8081" scripts .github docs` is checked in task 0.4; none expected.
- Activating two tests in CI may expose failures that existed unseen (D3). The plan limits the blast radius.
- The guard bans a literal `8081` in tests, which also blocks a legitimate future test of that number; it can go on the allow-list with a reason.
- `freePort()` race (D2).

## Migration

1. Tests first: `TestPortsTest` and the guard tests fail (module missing).
2. Add `TestPorts`, switch the classes, then the properties line, then the mode change, then the README.
3. Run the whole backend suite twice at the same time (two Maven processes, same machine) as proof.
4. No rollback needed beyond reverting the commits; the CI behaviour of existing tests is unchanged except D3.

## Open questions for the team

1. Should `ProductWriteVisibilityIntegrationTest` and `ProductReindexIntegrationTest` run in CI (D3)? Proposed: yes, if they pass locally.
2. Make `backend/indooro_server/build.sh` executable too (mode `100644`, bash shebang)? Not named in the PRs; proposed: yes in a follow-up one-liner, or add it to this change on the team's word.
3. Add Testcontainers for Postgres and OpenSearch so that no operator-started service is needed at all (new test dependency, Docker for every local run, different from the CI service containers)?
4. Should the agent brief and `CLOUD-IMPLEMENTATION-GUIDE.md` drop the `-Dquarkus.http.test-port=0` advice after merge? (They are owned by the orchestrator; this change does not edit them.)
