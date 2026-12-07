## Context

`DataRetentionJob.purge` runs the step `layout-versions` -> `LayoutVersionRetention.purgeAll(keep)` -> per store
`LayoutVersionPurger.purgeStore(storeId, keep)` (`@Transactional(REQUIRES_NEW)`), which calls `lockStore` and then a
native delete. `lockStore` is the lock that save, restore and publish use, so a retention run can meet an editor
mid-save. The design of EP-90 says the run then skips the store; the code waits instead (see proposal, Why).

Connection facts: PostgreSQL only (`quarkus.datasource.db-kind=postgresql`, `application.properties:64`); the CI
service is `postgres:16`; the tests that need a database use `@RequiresPostgres` and Flyway. There is no H2.

## Goals / Non-Goals

Goals: the purge of one store waits at most a configured short time for the store lock (and any row lock its delete
meets), then gives up through the already specified skip path; proven against a really held lock.

Non-goals: timeouts for interactive callers (their wait is a product decision: editors may prefer to wait a moment);
datasource-wide `lock_timeout`; retry; changing the 409 text; any new endpoint.

## Decisions

### 1. `SET LOCAL lock_timeout` in the purger transaction (chosen)

First statement of `purgeStore` after the `keep < 1` guard:

```java
em.createNativeQuery("select set_config('lock_timeout', :value, true)")
        .setParameter("value", lockTimeoutMs + "ms").getSingleResult();
```

`set_config(name, value, is_local=true)` is the parameter-friendly form of `SET LOCAL` (no string concatenation into
SQL; `SET LOCAL` itself takes no bind parameter). It lasts until the end of the current transaction, which is the
`REQUIRES_NEW` one of the purger, so the pooled connection is clean afterwards. It bounds every lock wait of the
transaction: the `FOR UPDATE` of `lockStore` and a row lock the delete could wait for.

How it is executed and why it is local: `LayoutVersionPurger.em` and the repository inside `StoreAdminService.lockStore`
use the same persistence unit, so inside the `REQUIRES_NEW` JTA transaction both run on the one JDBC connection of that
transaction (Agroal hands out one connection per transaction). The native `select` is therefore executed on the
connection that then runs the `FOR UPDATE` and the delete. `set_config(..., true)` is documented PostgreSQL behaviour
(same as `SET LOCAL`): the value is reset at commit or rollback, so the pooled connection returns clean. The setting
is written before `lockStore`; if `lockStore` times out, the transaction rolls back (the `WebApplicationException` is
a runtime exception) and the setting goes with it. Scenario "The wait limit does not leak" and test (d) prove it.

Exception types: PostgreSQL reports the timeout as SQLSTATE 55P03. Two outcomes are possible in Hibernate 6 and the
plan names both: the PostgreSQL dialect converts 55P03 to `org.hibernate.PessimisticLockException`, which the entity
manager hands out as `jakarta.persistence.PessimisticLockException` when no lock timeout hint is set (the case here;
to my knowledge, not verified in the sandbox), or, when a lock timeout option is present, as
`jakarta.persistence.LockTimeoutException`. `lockStore` catches both (`StoreAdminService.java:267`,
`LockTimeoutException | PessimisticLockException`) and throws the 409, so neither outcome needs a code change.
Task 1.4 records which one the stack delivers. If it is neither, the 409 test fails and task 3.1 decides where to
catch it (`LayoutVersionRetention.purgeAll` already catches `PersistenceException`).

Alternatives:
- Hint `jakarta.persistence.lock.timeout` on `findByIdOptional`: needs a changed `lockStore` signature shared with
  all interactive callers, and a positive timeout is, to my knowledge, ignored by Hibernate's PostgreSQL dialect
  (waits forever; unverified here). `0` (NOWAIT) works but skips on the slightest contact, including a save that
  ends in 50 ms.
- `lock_timeout` on the JDBC URL or datasource (`options=-c lock_timeout=...`): affects the interactive paths too,
  a product decision, not made here.
- `statement_timeout`: bounds also the delete itself, a different failure (long delete) than lock contention.
- `SKIP LOCKED` / `NOWAIT` through a separate lock query: a second code path next to `lockStore`; the specification
  says the purge uses the same lock.

### 2. Value and bounds

Property `indooro.retention.layout-versions-lock-timeout-ms`, default 2000 (guess, no measurement of editor save
duration exists in the repository; the job runs at 03:15 when saves are rare, and one skipped store is retried the
next night). Valid 1 to 60000; the upper bound only keeps a typo from turning the job into a long wait. 0 is refused,
because `lock_timeout = 0` means "off" in PostgreSQL. The check runs at start in an `@Observes StartupEvent` method
of the purger (an exception in a startup observer stops the Quarkus start) (message names the property and the value), because the property is not part of the retention registry
(the registry has exactly nine steps; adding a non-step setting to it would change the endpoint response).

### 3. What stays the same

`lockStore`, the 409 text, `LayoutVersionRetention` (it already catches `WebApplicationException | PersistenceException`
per store and throws the "skipped" `IllegalStateException`), `DataRetentionJob.runStep` (records `FAILED`). The change
is one block in one class plus tests.

## Data shapes

Configuration only: `indooro.retention.layout-versions-lock-timeout-ms` (int, default 2000). No table, no DTO.

## Test design

A real lock needs two transactions at once. The test holds the lock in a second thread:

```java
CountDownLatch locked = new CountDownLatch(1), release = new CountDownLatch(1);
Future<?> holder = pool.submit(() -> QuarkusTransaction.requiringNew().run(() -> {
    em.find(StoreEntity.class, STORE_A, LockModeType.PESSIMISTIC_WRITE);
    locked.countDown(); await(release);
}));
locked.await(10, SECONDS);
// purge on the test thread, measure, then release.value
```

A profile subclass of `PostgresMigrateProfile` sets the timeout to 500 ms so the test is fast. `PostgresMigrateProfile.
getConfigOverrides()` returns an immutable `Map.of("quarkus.flyway.migrate-at-start", "true")`, so the subclass builds a
new map with both keys. A second `@TestProfile` makes Quarkus restart once for this class (a few seconds in CI, accepted).
The holder thread always ends: it waits on `release` for at most 20 s, and the test releases it in a `finally`, so
`wipe()` (`@AfterEach`, deletes the store row) never blocks on the held lock and a red run (purge waits) ends. Assertions: elapsed
time of the skipped purge is below 5000 ms (source: guess, ten times the bound, generous for a loaded CI runner) and
at least the bound minus tolerance is not asserted (no flaky lower bound); the exception is `WebApplicationException`
with status 409; all rows of store A remain; after `release` a second purge deletes the surplus. A check that the
timeout is local: after the skipped purge, a plain `select current_setting('lock_timeout')` on a new transaction
returns `0`.

## Error cases

- Lock busy longer than the bound: store skipped, warning logged with the store id, step `FAILED`, retried next night.
- Value 0, negative, above 60000, or not a number: start fails naming the property.
- Store deleted between the group-by query and the purge: existing 404 path (`NotFoundException`), unchanged
  (a `WebApplicationException`, so it counts as skipped; unchanged behaviour).
- `keep < 1`: returns 0 before any statement, no timeout set.

## Why `store-layout-management` and not `data-retention`

The new requirement is about the store lock that save, restore and publish share and about the 409 of the purger; the
EP-90 requirement it refines ("purge runs under the store lock") is in `store-layout-management` too. `data-retention`
belongs to EP-47, is not archived, and gets no new text here; its nine steps and the `FAILED` record stay as specified.

## Risks / Trade-offs

- 2000 ms is a guess; a store being saved at 03:15 is skipped for one night. Cost: history of that store grows one
  more day. Mitigation: configurable.
- The delete itself can also meet a row lock (for example a concurrent insert into `layout_publications` referencing a
  version); it now fails with the same skip instead of waiting. Intended.
- Test relies on a second thread and a PostgreSQL service; locally skipped when unreachable, failure in CI
  (`@RequiresPostgres`).

## Migration

None. The default (2000 ms) applies from the first run after deployment; the step stays off unless
`indooro.retention.layout-versions-per-store` > 0, so for deployments with the default the change has no runtime effect.

## Open questions for the team

1. Is 2000 ms the right bound, or should the nightly job wait longer (for example 10 s) because a skipped store
   only retries after 24 h?
2. Should interactive callers of `lockStore` (save, restore, publish) also get a bounded wait so that an editor sees
   the existing 409 "Filiallayout wird gerade bearbeitet" instead of a hanging request? Today they wait without limit
   on a stuck transaction. Product decision; separate change if wanted.
3. Should a skipped store be retried once later in the same run before the step is marked `FAILED`?
