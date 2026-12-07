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

PostgreSQL reports a timeout as SQLSTATE 55P03; Hibernate's PostgreSQL dialect converts that to a locking exception,
which `lockStore` already maps to the 409 (`LockTimeoutException | PessimisticLockException`). If the dialect of the
pinned Quarkus 3.6 stack converted 55P03 to something else, the skip test (task 1.2) fails and task 3.3 adds the
missing type to the catch in `LayoutVersionRetention` (`PersistenceException` is already caught there).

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
of the purger (message names the property and the value), because the property is not part of the retention registry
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

A profile subclass of `PostgresMigrateProfile` sets the timeout to 500 ms so the test is fast. Assertions: elapsed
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
