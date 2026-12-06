## 0. Preconditions

- [ ] 0.1 Branch `eng/make-backend-tests-port-safe` from `eng/integration`. In `docs/engineering/backlog.yaml` no other change with `lane: ci` is `in-progress` (one writing session at a time).
- [ ] 0.2 Record the start state: `git ls-files -s backend/indooro_server/mvnw` prints mode `100644`; `grep -rn "test-port" backend/indooro_server/src backend/indooro_server/pom.xml` is empty; `grep -rn "STUB_PORT = " backend/indooro_server/src/test` prints the two constants 18761 and 18762; `grep -rln "configuredPort" backend/indooro_server/src/test/java` lists the classes of the proposal (if the list differs, use the real list in group 2).
- [ ] 0.3 `grep -rn "ssl" backend/indooro_server/src/test | head` shows no TLS test server (decides that no `test-ssl-port` line is needed).
- [ ] 0.4 `grep -rn "8081" scripts .github docs backend/indooro_server/README.md` shows no document or script that depends on the old test port (a hit is edited in group 5 or named in the PR).
- [ ] 0.5 Start state of the two OpenSearch classes that skip in CI: with a local `opensearch:2.9.0` on a free port (see group 5 recipe), `SEARCH_QUALITY_PORT=<port> mvn -B test -Dtest='ProductWriteVisibilityIntegrationTest,ProductReindexIntegrationTest' -Dquarkus.http.test-port=0` (heavy slot) and record the counts. Without Docker, say so in the PR and keep D3 open.

## 1. `TestPorts`, tests first

- [ ] 1.1 Create `backend/indooro_server/src/test/java/at/htl/testsupport/TestPortsTest.java` (JUnit 5, no Quarkus): `freePort` result in range and bindable twice in a row; `openSearchPort` cases (only `STORE_ISOLATION_OPENSEARCH_PORT=9200` gives 9200, both set gives the `SEARCH_QUALITY_PORT` value, empty and blank map give 9201, `abc` and `70000` and `0` throw `IllegalArgumentException` whose message contains the variable name). Run `mvn -B test -Dtest=TestPortsTest -Dquarkus.http.test-port=0`: fails (class missing).
- [ ] 1.2 Create `backend/indooro_server/src/test/java/at/htl/testsupport/TestPorts.java` as in design D2 (`freePort`, `openSearchPort(Map)`, `configuredOpenSearchPort()`). Run the test of 1.1 until green.
- [ ] 1.3 `SearchQualityData.resolvePort` and `configuredPort` delegate to `TestPorts`; run `mvn -B test -Dtest=SearchQualityDataTest -Dquarkus.http.test-port=0`: green without editing that test.

## 2. Switch the test classes

- [ ] 2.1 `StoreIsolationOpenSearchIntegrationTest`, `OfflinePackageOpenSearchIntegrationTest`, `ProductKeyOpenSearchTest`, `CatalogImportSessionOpenSearchTest`, `ProductWriteVisibilityIntegrationTest`, `ProductReindexIntegrationTest`: remove the private `ENV_PORT`, `DEFAULT_PORT` and `configuredPort()` and call `TestPorts.configuredOpenSearchPort()`. Update the class comments that name the variable and the default (9201; CI sets 9200 through `STORE_ISOLATION_OPENSEARCH_PORT`). `SearchQualityTest` already goes through `SearchQualityData` (task 1.3).
- [ ] 2.2 `OpenAiRankingClientTimeoutTest` and `OpenAiRankingBulkheadTest`: `static final int STUB_PORT = TestPorts.freePort();` (the `IOException` handled with an `UncheckedIOException` in a small static helper), the profile keeps reading the constant. Run both classes with `-Dquarkus.http.test-port=0`: green.
- [ ] 2.3 Per D3: with the local OpenSearch of 0.5, `mvn -B test -Dtest='ProductWriteVisibilityIntegrationTest,ProductReindexIntegrationTest,StoreIsolationOpenSearchIntegrationTest,OfflinePackageOpenSearchIntegrationTest,ProductKeyOpenSearchTest,CatalogImportSessionOpenSearchTest,SearchQualityTest' -Dquarkus.http.test-port=0` with `STORE_ISOLATION_OPENSEARCH_PORT=<port>` only: all seven classes run (none skipped). A class that fails for a reason unrelated to ports keeps its old resolution with a comment, is named in the PR under "Found, not fixed" (design D3). Without Docker: `(Lokal: Docker)` and leave unticked.

## 3. Port property and wrapper mode

- [ ] 3.1 Add a test `backend/indooro_server/src/test/java/at/htl/config/TestPortConfigTest.java` (`@QuarkusTest`): `ConfigProvider.getConfig().getValue("quarkus.http.test-port", Integer.class)` equals `0`. Run it without the `-D` flag: fails.
- [ ] 3.2 `backend/indooro_server/src/main/resources/application.properties`: add `%test.quarkus.http.test-port=0` with a one-line comment next to the other `%test.` lines. Run `mvn -B test -Dtest='TestPortConfigTest,CorsPolicyTest'` (no `-D` flag): green, log shows a random port.
- [ ] 3.3 `git update-index --chmod=+x backend/indooro_server/mvnw`; `git ls-files -s backend/indooro_server/mvnw` prints `100755`; `git diff --cached --stat` shows a mode change only (no content change).

## 4. Guard script, tests first

- [ ] 4.1 Create `scripts/ci/test_check_backend_test_ports.py` (unittest, standard library, style of `test_check_failsafe_reports.py`): fixture cases for `check_mvnw_mode` (`100644` fails, `100755` passes, empty output means not in git: skipped with reason), `check_test_port_property` (present, absent, commented out, `=8081`), `find_fixed_ports` (`static final int STUB_PORT = 18761;` fails, `TestPorts.freePort()` passes, literal `8081` fails, the same literal inside a `//` comment passes, the allow-listed `TestPorts.java` default passes), and one test that runs the checker over the real repository root (it fails until groups 2 and 3 are done). Run `python3 -I -m unittest discover -s scripts/ci -p 'test_*.py'`: new tests fail.
- [ ] 4.2 Create `scripts/ci/check_backend_test_ports.py` per design D5 (pure functions, `main(argv)` returning 0/1/2, allow-list with one reason per entry). Run the unit tests until green. If a real finding appears outside the nine known classes, fix it in group 2 or add an allow-list entry with a reason; do not weaken a rule.
- [ ] 4.3 `python3 -I scripts/ci/check_backend_test_ports.py` at the repository root: no finding, exit 0. `python3 scripts/ci/check_test_inventory.py` stays consistent (new Java tests live under the listed `backend/indooro_server/src/test/java/` prefix, the Python files under `scripts/ci/`).

## 5. Documentation

- [ ] 5.1 `backend/indooro_server/README.md`: section "Running the tests next to other runs" (design D6): random HTTP test port, `DB_HOST`/`DB_PORT`, the two OpenSearch variables and the single rule, the two `docker run` recipes on a free port (`python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1])'` for the port), and reword the `sh ./mvnw test` remark (the wrapper is executable in git; the remark stays for Windows checkouts).

## 6. Verification

- [ ] 6.1 `(Lokal: Docker)` proof of the claim: start a listener on 8081 (`python3 -c "import socket,time; s=socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1); s.bind(('127.0.0.1', 8081)); s.listen(); time.sleep(600)"` in a second shell), then run `mvn -B test -Dtest=CorsPolicyTest` and `-Dtest=OpenAiRankingClientTimeoutTest` without any `-D` flag: both green. Record in the PR.
- [ ] 6.2 Two full runs at the same time: `/tmp/claude-0/heavy.sh` is a two-slot lock, so run `cd backend/indooro_server && mvn -B verify > /tmp/claude-0/ep92-a.log 2>&1` and the same into `-b.log` from a second worktree started within one minute of the first, each with its own Postgres on a free `DB_PORT` and OpenSearch on a free `STORE_ISOLATION_OPENSEARCH_PORT`. Neither log contains "already bound" or "Address already in use"; both end with the same test counts as a single run (record the counts). If Docker or the slots are not available, run the single `mvn -B verify` and list 6.2 as `(Lokal: Docker)`.
- [ ] 6.3 `python3 -I -m unittest discover -s scripts/ci -p 'test_*.py'` green (counts in the PR); `cd backend/indooro_server && mvn -B verify` (CI=true as in `ci.yaml`) green with the counts of the start state plus the new tests.
- [ ] 6.4 `npx -y @fission-ai/openspec@1.3.1 validate make-backend-tests-port-safe --strict` and `npx -y @fission-ai/openspec@1.3.1 validate --all --strict` pass.
- [ ] 6.5 PR description: start-state output (0.2), D3 result (0.5, 2.3), the proof of 6.1 and 6.2, "Found, not fixed" (`build.sh` mode, any class that kept its old resolution), questions of `design.md`. Mention that the agent brief advice `-Dquarkus.http.test-port=0` is redundant after merge (the orchestrator owns that text).
