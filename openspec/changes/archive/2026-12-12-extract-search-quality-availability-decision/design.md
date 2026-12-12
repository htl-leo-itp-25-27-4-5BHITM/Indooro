## Context

`PostgresAvailabilityCondition` (testsupport, EP-86) is an `ExecutionCondition` for class level `@RequiresPostgres`. Its pure core `decide(host, port, ci, probe, className)` returns `enabled`, `disabled` (skip) or throws `ExtensionConfigurationException` (fail in CI), and `PostgresAvailabilityConditionTest` drives all branches without a socket. The OpenSearch tests grew the same rule by copy and paste, one block per class. The probe is done in `@BeforeAll` because the same method also builds the test index; the decision runs in `@BeforeEach` so that every test is reported as skipped or failed (`SearchQualityTest`), except in `CompoundWordListAnalysisTest`, where it runs in `@BeforeAll`. A fourth, already pure variant is `PerfOpenSearch.decide(boolean, Map)` (enum `PROCEED/SKIP/FAIL`, tested); it is kept as is (open question 4). Three variants exist today: (a) `if (!reachable && "true".equalsIgnoreCase(System.getenv("CI"))) fail(...)` then `assumeTrue(reachable, ...)` (13 classes, some through a private `isCi()`; `DemoStoreSeederPostgresTest` uses a field `openSearchUp` instead of `reachable`), (b) the same inside `@BeforeAll` with `assumeTrue(false, ...)` (`CompoundWordListAnalysisTest`), (c) `assumeTrue` only (`ProductWriteVisibilityIntegrationTest`, `ProductReindexIntegrationTest`). Source: grep of 2026-12-06 named in the proposal.

## Goals / Non-Goals

Goals:
- One pure, tested decision for "OpenSearch missing": skip locally with a reason, fail in CI with a message that names the service and the port.
- Every OpenSearch integration test class uses it, so a new class copies one line, not a block.
- No weakened assertion: the CI failure branch stays a failure (`Assertions.fail`), the local branch stays a skip; the two skip-only classes become strict in CI.

Non-goals: a JUnit extension, changing how reachability is probed, changing ports or workflows, the PostgreSQL classes, any product code.

## Decisions

### D1. A static helper with a pure `decide`, not a new framework

```java
public final class OpenSearchAvailability {
    public enum Outcome { RUN, SKIP, FAIL }
    public record Decision(Outcome outcome, String message) {}

    static Decision decide(boolean reachable, String ci, int port, String className)
    public static void require(boolean reachable, int port, String className)   // reads System.getenv("CI")
}
```

`decide`: reachable -> `RUN` ("OpenSearch erreichbar"); else `ci` equal to `true` ignoring case -> `FAIL` with `"OpenSearch nicht erreichbar auf localhost:<port> - <className> darf in der CI nicht uebersprungen werden. Dienst opensearch von Job backend-test pruefen."`; else `SKIP` with `"OpenSearch nicht erreichbar - <className> uebersprungen (localhost:<port>)"`. Messages are German like `PostgresAvailabilityCondition`; the English variants of the four older classes are not asserted by any test (checked: grep for the message texts in `src/test` and `docs`: no hit outside the producing classes), so unifying them breaks nothing. The decision does not read the environment, the probe or the clock: it is a function of its four arguments (this is the seam the matrix row asks for).

`require` is the only code that touches the environment and JUnit: `FAIL` -> `org.junit.jupiter.api.Assertions.fail(message)`, `SKIP` -> `org.junit.jupiter.api.Assumptions.assumeTrue(false, message)`, `RUN` -> return. It is public and static so the classes in other packages (`at.htl.service`, `at.htl.admin...`) can call it.

Alternatives: (1) JUnit `ExecutionCondition` plus annotation `@RequiresOpenSearch`, like `@RequiresPostgres`: class-level, no `@BeforeEach`. Rejected for this change: the OpenSearch classes probe in `@BeforeAll` and need `reachable` there to skip index setup and the `@AfterAll` cleanup (`if (reachable) delete...`); a condition would have to probe a second time and the setup guard would stay inline. It also changes the report shape (class skipped instead of each test). A candidate follow-up, listed under open questions. (2) Leave `SearchQualityTest` alone and only add a test for a copied method: rejected, a test of a copy proves nothing about the 15 others. (3) Put the decision into `TestPorts`: rejected, `TestPorts` is about ports.

### D2. How the tests drive the two branches

`OpenSearchAvailabilityTest` (pure) covers `decide` directly: reachable with every CI value is `RUN`; unreachable with `null`, `""`, `"false"` is `SKIP` and the message starts with `OpenSearch nicht erreichbar`; unreachable with `"true"` and `"TRUE"` is `FAIL`, and the message contains the port and the class name. `require` is tested by a package-private overload `require(Decision)` taking the already computed decision (so no environment variable has to be set in a test): `FAIL` throws `AssertionFailedError`, `SKIP` throws `TestAbortedException`, `RUN` returns. `require(reachable, port, className)` is then a one-line composition of `decide` and `require(Decision)` with `System.getenv("CI")`, covered by the two environment-independent assertions and by the classes themselves running in CI (task 3.2: with OpenSearch up they run, which proves the `RUN` path end to end). No test sets environment variables; no test needs Docker.

### D3. What stays per class

Each class keeps its own `reachable` field, its probe and its index setup. Replaced blocks keep the lifecycle method they are in. `getClass().getSimpleName()` is used for the class name; on a Quarkus test the instance class is the test class itself, not a subclass proxy (the `@QuarkusTest` instance is the test class), so the message names the right class; if a class turns out to run under a generated name, task 2.x falls back to the literal class name.

### D4. The two skip-only classes

`ProductWriteVisibilityIntegrationTest` and `ProductReindexIntegrationTest` get the strict behaviour. Risk: a CI run in which they were silently skipped and nobody noticed becomes red. Evidence it does not happen today: `ci.yaml` sets `STORE_ISOLATION_OPENSEARCH_PORT: "9200"` for `mvn -B verify` and starts the service with a health check, and `TestPorts.configuredOpenSearchPort()` reads that variable (the job log of `backend-test` run 47703101302 shows both classes with `Skipped: 0`, quoted in the proposal; `backend-test` is skipped on most `eng/integration` pushes, so task 3.2 requires the same check on the `backend-test` job of this change's own PR before merge). If that log shows a skip, that is a finding, not a reason to keep them lenient.

### D5. Overlap with EP-110 and PR #465

`CompoundWordListAnalysisTest` (EP-110) and the two classes of PR #465 (`PartQueryCompoundRankingTest`, `CompoundQueryScenarioRankingTest`) are on `eng/integration` (verified: `git ls-tree`, PR #465 state closed and merged), so all 16 classes can be converted in one change. A class added by another change before this one merges and carrying the inline pattern is converted in that other change or in task 3.1's grep follow-up.

Capability placement: `backend-integration-testing` has no file in `openspec/specs/` until EP-86 (`add-backend-integration-tests-with-postgres-in-ci`) is archived, so the requirement is ADDED, as `make-backend-tests-port-safe` does for its own capability. Archive EP-86 first; archiving this change first would create the capability with only this requirement (still valid, just incomplete).

## Data shapes and error cases

`Decision(Outcome, String)`. No I/O. A blank class name is not special-cased. A negative or zero port is not validated here (`TestPorts.parse` does it). Unreachable service plus `CI=true` throws `AssertionFailedError` from `fail`, which JUnit reports as a failure, not an error in the setup.

## Risks / Migration

- A class forgotten in the replacement keeps its inline block: task 3.1 greps for `getenv("CI")` and `isCi()` in `src/test/java` and expects hits only in the PostgreSQL classes and in `PostgresAvailabilityCondition` / `OpenSearchAvailability`.
- Messages change: nobody asserts them (D1); a CI log search for the old texts stops matching. No migration.
- Merge conflicts with open test PRs (proposal, Impact): resolved by rebasing; the edits are one-block replacements.

## Open questions for the team

1. Should a later change introduce `@RequiresOpenSearch` as an `ExecutionCondition` (alternative 1) and move the probes into it, accepting that tests become class-level skips?
2. Should the PostgreSQL classes that still have inline `CI` checks (`BelegplanReportPostgresTest`, `CatalogImportSessionPostgresTest`, `StoreOfferRepositoryPostgresTest`, PostgreSQL half of `DemoStoreSeederPostgresTest`) be converted to `@RequiresPostgres` (probably a follow-up idea for the queue)?
3. Should the 13 copies of the private `isReachable` socket probe move into the same class (not done here to keep the diff to one concern)?
4. Should `PerfOpenSearch.decide` (own enum `PROCEED/SKIP/FAIL`, own test) delegate to `OpenSearchAvailability` so that one rule remains?
