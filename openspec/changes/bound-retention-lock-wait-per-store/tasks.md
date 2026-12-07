## 0. Preconditions

- [ ] 0.1 Check the starting state: `cd backend/indooro_server && ./mvnw -B test -Dtest='LayoutVersionRetentionTest,DataRetentionJobTest,StoreAdminServiceLockTest'` passes.
- [ ] 0.2 Check EP-90 is on the base branch and the lock is still unbounded: `test -f backend/indooro_server/src/main/java/at/htl/admin/service/LayoutVersionPurger.java` and `grep -rn "lock.timeout\|lock_timeout" backend/indooro_server/src/main` finds nothing. If a bound already exists, stop and mark EP-129 `dropped` in the queue.
- [ ] 0.3 Check a PostgreSQL 16 is reachable as in CI (`DB_HOST`, `DB_PORT`, user `indooro`, password `test-only-not-a-secret`), else the new Postgres tests are skipped locally (they fail when `CI=true`).
- [ ] 0.4 Conflict check: `git log --oneline origin/eng/integration -- backend/indooro_server/src/main/java/at/htl/admin/service/LayoutVersionPurger.java backend/indooro_server/src/main/resources/application.properties`. EP-123/EP-128 (problem envelope) do not touch the purger; if they touched `application.properties`, rebase and keep both lines.

## 1. Tests first

- [ ] 1.1 New `backend/indooro_server/src/test/java/at/htl/admin/service/LayoutVersionPurgerTimeoutConfigTest.java` (plain JUnit, no Quarkus): the validation method of `LayoutVersionPurger` accepts 1, 2000, 60000 and rejects 0, -1, 60001, each with a message containing `indooro.retention.layout-versions-lock-timeout-ms` and the value.
- [ ] 1.2 New `backend/indooro_server/src/test/java/at/htl/admin/service/LayoutVersionPurgerLockTest.java` (`@RequiresPostgres`, `@QuarkusTest`, `@TestProfile(LayoutVersionPurgerLockTest.ShortTimeoutProfile.class)` extending `PostgresMigrateProfile` with config `indooro.retention.layout-versions-lock-timeout-ms=500`; seed and cleanup pattern of `LayoutVersionPurgerPostgresTest`, own UUIDs with prefix `a9000000-0000-4000-8000-0000000000c`): a helper holds `PESSIMISTIC_WRITE` on store A in a second thread via `QuarkusTransaction.requiringNew()` with two `CountDownLatch`es (design "Test design"). Tests: (a) busy store: `purgeStore(A, 5)` throws `WebApplicationException` with status 409, elapsed below 5000 ms, 12 rows of store A remain; (b) `retention.purgeAll(5)` with A held and B having 12 versions: `IllegalStateException` whose message contains "1" and "skipped", store B has 5 versions, store A 12; (c) after releasing the lock `purgeStore(A, 5)` returns 7; (d) after (a), `QuarkusTransaction.requiringNew().call(() -> em.createNativeQuery("select current_setting('lock_timeout')").getSingleResult())` is `0` or `0ms` (print the value in the assertion message). Run: `./mvnw -B test -Dtest=LayoutVersionPurgerLockTest` and see (a) and (b) fail or time out (the purge waits) before the change; use `@Timeout(60)` on each test so the red run ends.
- [ ] 1.3 In `.../LayoutVersionRetentionTest.java` no change (the mocked 409 test stays as the unit-level check); add a comment line pointing to `LayoutVersionPurgerLockTest` as the real-lock proof.
- [ ] 1.4 In `LayoutVersionPurgerLockTest` add a diagnostic test (c2) that records which exception type `lockStore` sees: assert the thrown exception's cause chain contains `LockTimeoutException` or `PessimisticLockException` (or, if the stack delivers another type, this is the finding for task 3.3).

## 2. Implementation

- [ ] 2.1 `backend/indooro_server/src/main/java/at/htl/admin/service/LayoutVersionPurger.java`: inject `@ConfigProperty(name = "indooro.retention.layout-versions-lock-timeout-ms", defaultValue = "2000") int lockTimeoutMs`; add package-visible `static void requireValidTimeout(int value)` throwing `IllegalStateException` with property name and value outside 1 to 60000; add `void validateAtStart(@Observes StartupEvent event)` calling it.
- [ ] 2.2 Same class, `purgeStore`: after the `keep < 1` guard and before `lockStore`, run `em.createNativeQuery("select set_config('lock_timeout', :value, true)").setParameter("value", lockTimeoutMs + "ms").getSingleResult()`. Update the class Javadoc (German, as the file) with one sentence: Wartezeit auf die Filialsperre ist begrenzt, danach 409 und die Filiale wird uebersprungen.
- [ ] 2.3 `backend/indooro_server/src/main/resources/application.properties`: in the retention block after `indooro.retention.layout-versions-per-store=0` add `# Hoechstwartezeit (ms, 1 bis 60000) der naechtlichen Layout-Version-Aufbewahrung auf die Filialsperre; danach wird die Filiale uebersprungen` and `indooro.retention.layout-versions-lock-timeout-ms=2000`.
- [ ] 2.4 Make 1.1 and 1.2 green: `cd backend/indooro_server && ./mvnw -B test -Dtest='LayoutVersionPurgerTimeoutConfigTest,LayoutVersionPurgerLockTest,LayoutVersionPurgerPostgresTest,LayoutVersionRetentionTest'` with PostgreSQL reachable.

## 3. Findings handling

- [ ] 3.1 If 1.4 shows that PostgreSQL's 55P03 does not arrive as `LockTimeoutException` or `PessimisticLockException`, add the observed type to the catch in `StoreAdminService.lockStore` only if it is a locking exception; otherwise catch it in `LayoutVersionRetention.purgeAll` (already catches `PersistenceException`). Do not change the 409 text.
- [ ] 3.2 Run `./mvnw -B test -Dtest='StoreAdminServiceLockTest,DataRetentionJobTest'`: unchanged and green.

## 4. Documentation

- [ ] 4.1 Retention operations text: `grep -rn "layout-versions-per-store" docs/` finds the place EP-90 task 4.2 wrote; add one German sentence: Die naechtliche Aufbewahrung wartet hoechstens `indooro.retention.layout-versions-lock-timeout-ms` (Standard 2000 ms) auf die Filialsperre, ueberspringt die Filiale danach, markiert den Schritt `FAILED` und versucht es in der naechsten Nacht erneut.
- [ ] 4.2 `docs/engineering/routine/SCENARIO-MATRIX.md` row EP-90 "Locked store is skipped": do not edit by hand; the matrix is regenerated by its script (see `docs/engineering/routine/` for the command) after the PR merges.

## 5. Verification and hand-over

- [ ] 5.1 `cd backend/indooro_server && ./mvnw -B test` (full backend suite, PostgreSQL and OpenSearch services as in CI) is green.
- [ ] 5.2 `npx -y @fission-ai/openspec@1.3.1 validate bound-retention-lock-wait-per-store --strict` and `npx -y @fission-ai/openspec@1.3.1 validate --all --strict` pass.
- [ ] 5.3 `git diff --stat origin/eng/integration` shows only `LayoutVersionPurger.java`, `application.properties`, the new tests, one docs file and this change; no OpenAPI or generated-type file.
- [ ] 5.4 In the PR description: the measured time of the skipped purge (from the test output), the observed exception type of 1.4, and the three open questions of design.md.
