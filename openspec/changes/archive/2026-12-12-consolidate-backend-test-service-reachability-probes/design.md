## Context

EP-115 made the decision one function. The probe is still a copy per class (proposal). Today the call pattern is: `reachable = isReachable(host, port)` once (`@BeforeAll`, field initialiser in `ProductAvailabilityOpenSearchTest`), kept in a field because setup and `@AfterAll` cleanup are guarded by it, then `OpenSearchAvailability.require(reachable, port, className)` in `@BeforeEach` (`@BeforeAll` in `CompoundWordListAnalysisTest`). The CI value is read in `OpenSearchAvailability.require` (`System.getenv("CI")`). All 15 probes use `localhost` and 500 ms.

## Goals / Non-Goals

Goals: one socket probe in the test tree; one place per service type that a new test class calls; a guard that fails when a new inline probe appears; no change of any class's outcome.

Non-goals: a JUnit extension, changing ports or timeouts, converting the PostgreSQL CI decisions, production code, workflows.

## Decisions

### D1. `ServiceProbe` (socket) plus `OpenSearchAvailability.probe` (OpenSearch entry point)

```java
public final class ServiceProbe {
    public static boolean isReachable(String host, int port, int timeoutMillis)
    public static boolean isLocalReachable(int port)   // localhost, 500 ms
}
// OpenSearchAvailability
public static boolean probe(int port)                 // ServiceProbe.isLocalReachable(port)
```

`isReachable` is the existing body: `try (Socket s = new Socket()) { s.connect(new InetSocketAddress(host, port), timeoutMillis); return true; } catch (IOException e) { return false; }`. Catching `IOException` only is kept: an unresolvable host or a refused connection throws an `IOException` subclass from `connect`; an out-of-range port throws `IllegalArgumentException`, which stays an error as today for the OpenSearch probes (`TestPorts.parse` validates ports earlier). One edge differs for PostgreSQL: the four PostgreSQL probes today catch `Exception`, so a `DB_PORT` outside 0..65535 (`IllegalArgumentException` from `InetSocketAddress`) counts as unreachable; through `ServiceProbe` it becomes an error. That input is a misconfiguration, not set in CI (`ci.yaml` maps 5432 and sets no `DB_PORT`), and `PostgresAvailabilityConditionTest` injects its probe. Stated here so "no outcome changes" is exact for every valid configuration. The timeout stays a parameter because PostgreSQL probes use 1000 ms and the OpenSearch ones 500 ms; the convenience method fixes the OpenSearch value so that the 15 call sites do not repeat the number.

Why two classes and not a bigger `OpenSearchAvailability`: the PostgreSQL probe needs the same socket code but has its own helper (`PostgresAvailabilityCondition`); a neutral `ServiceProbe` is what both reuse, and the guard names exactly one allowed socket owner. `OpenSearchAvailability.probe` exists so that OpenSearch classes import one type (`OpenSearchAvailability`) for probe and decision, as `@RequiresPostgres` gives PostgreSQL classes one annotation.

Alternative: extend `OpenSearchAvailability` with `requireReachable(int port, String className)` that probes and decides in one call. Rejected: classes need the boolean for guarded setup and cleanup, so they would probe twice; this is the reason EP-115 D1 kept `reachable` per class.

### D2. CI behaviour per class (uniform; nothing changes)

| Class | Service | Use today | Uses shared decision | Behaviour after |
|---|---|---|---|---|
| SearchQualityTest, CompoundQueryScenarioRankingTest, PartQueryCompoundRankingTest, ProductAvailabilityOpenSearchTest, StoreIsolationOpenSearchIntegrationTest, OfflinePackageOpenSearchIntegrationTest, StoreOffersOpenSearchIntegrationTest, ProductWriteVisibilityIntegrationTest, ProductReindexIntegrationTest (host, port) | OpenSearch | probe in setup, `require` in `@BeforeEach` | yes (EP-115) | unchanged: run / skip locally / fail in CI; same 500 ms |
| BelegplanImportOpenSearchTest, ProductKeyOpenSearchTest, CatalogImportSessionOpenSearchTest, CatalogImportRollbackAvailabilityOpenSearchTest, AdminProductRelocatedReadOpenSearchTest (port) | OpenSearch | same | yes | unchanged |
| CompoundWordListAnalysisTest (port) | OpenSearch | probe and `require` in `@BeforeAll` | yes | unchanged |
| PerfOpenSearch (host, port) | OpenSearch | `decide(boolean, Map)` PROCEED/SKIP/FAIL | no, own tested decision | probe only; decision unchanged (open question 1) |
| DemoStoreSeederPostgresTest `reachable(int)` | OpenSearch half (PostgreSQL half is `@RequiresPostgres`) | `openSearchUp` field, `OpenSearchAvailability.require(openSearchUp, configuredPort(), ...)` in `@BeforeEach` | yes (EP-115) | probe only; unchanged |
| BelegplanReportPostgresTest, CatalogImportSessionPostgresTest, StoreOfferRepositoryPostgresTest, PostgresAvailabilityCondition | PostgreSQL | inline `getenv("CI")` (3) / pure `decide` | partly | probe only (1000 ms kept); decisions unchanged |
| StoreOnboardingFullRunIT | OpenSearch of the manual run | throws on failure | no | not touched (allow list) |

"Uniform" holds for the decision of the 15 classes since EP-115. The CI rule for PostgreSQL stays in four places (three inline); that follow-up is not hidden here, it is named as open question 2.

### D3. The guard: a JUnit test over the sources

`ServiceProbeGuardTest` has a pure `static List<String> violations(Map<String,String> sources)` and one test that feeds it the real tree (`Files.walk` over `src/test/java` relative to the module directory, the surefire working directory; the test finds the directory with `Path.of("src/test/java")` and fails with a clear message when it does not exist, not by skipping). Rules after stripping comments and string literals (regex, as in `check_backend_test_ports.py`):
1. `new Socket(` (regex `new\s+(java\.net\.)?Socket\s*\(`, so a fully qualified use is caught too) anywhere except `at/htl/testsupport/ServiceProbe.java` and the allow list `{ at/htl/fullrun/StoreOnboardingFullRunIT.java : "probe-or-fail of the manual full run, not an availability rule" }`;
2. a declaration `boolean isReachable(` outside `ServiceProbe.java` (also catches a copy that wraps another socket API);
3. the guard file itself contains these strings in its own tests; it is excluded by path and its fixtures are built from concatenated strings so a plain grep of the tree stays at the known set.
A Python script was considered (`scripts/ci`, as the port guard). Rejected: those scripts run in `extra-tests.yaml`, whose path filter and job are separate from `backend-test`; a JUnit test runs wherever the backend suite runs, including a developer's `mvn test`, and appears in the surefire report. Cost: reading files from the test tree inside a test, acceptable and deterministic.
The guard does not stop a probe via `HttpClient`, `URL.openConnection` or a Testcontainers API; that is stated, not hidden (open question 3).

### D4. Evidence that nothing changes (CI-provable)

Per-class counts of the `backend-test` job (surefire summary lines `Tests run: N, Failures: 0, Errors: 0, Skipped: S, ... in at.htl...Class`) of the PR head are compared with the baseline taken in task 0.4 from the newest `backend-test` run that includes EP-115 (reference: job 146274906320, the 15 converted OpenSearch classes and `DemoStoreSeederPostgresTest` `Skipped: 0`, total 1732 tests, 0 failures, 0 errors, 1 skipped (`BelegplanFixturesTest`)). Expected: identical `Tests run` and `Skipped` for every changed class; the total grows only by the new test classes (named in task 3.2). Local unreachable and `CI=true` unreachable runs of the same classes repeat EP-115's (b) and (c).

## Data shapes and error cases

`isReachable`: false on connect failure or timeout, true when the connect succeeds; the socket is closed. A closed local port answers `ConnectException` at once; a firewall-dropped port waits the timeout (500 ms), as before. No retries, no state.

## Risks / Migration

- A class forgotten keeps its copy: the guard fails the build, which is its purpose; task 3.1 greps first.
- Merge conflicts with another change that adds a test class carrying the old probe: it is converted in that PR or fails the guard after both merge; task 0.3 checks open PRs.
- Guard false positive on a legitimate new socket use: add it to the allow list with a reason in the same PR; the list is short and reviewed.

## Open questions for the team

1. Should `PerfOpenSearch.decide` delegate to `OpenSearchAvailability` (EP-115 question 4)? Here only its probe is shared.
2. Should the three inline PostgreSQL CI decisions become `@RequiresPostgres` (a follow-up idea)?
3. Should the guard also catch HTTP-based probes (`HttpClient` to `/_cluster/health`)? None exists today (grep 2026-12-07).
4. Should `@RequiresOpenSearch` as `ExecutionCondition` replace probe plus `require` (EP-115 question 1)? It would remove the per-class `reachable` field only if setup moves into the condition.
