## Why

The nightly step `layout-versions` (EP-90) is documented to skip a store whose lock is busy, mark the step `FAILED`
and retry the next night (`openspec/changes/add-layout-version-retention/design.md`, "Error cases": "Lock timeout for
a store: skipped, logged, step `FAILED`"). In code this path cannot fire:

- `LayoutVersionPurger.purgeStore` (`backend/indooro_server/src/main/java/at/htl/admin/service/LayoutVersionPurger.java:39`)
  calls `StoreAdminService.lockStore`, which does `findByIdOptional(storeId, LockModeType.PESSIMISTIC_WRITE)` and maps
  `LockTimeoutException | PessimisticLockException` to a 409 (`StoreAdminService.java:263-270`).
- No lock timeout is configured anywhere. `grep -rn "lock.timeout\|lock_timeout\|lockTimeout" backend/indooro_server/src`
  (2026-12-07) finds only test names. PostgreSQL's default `lock_timeout` is 0 = wait forever (documented PostgreSQL
  behaviour, confirmed in the probe below).
- A JPA hint `jakarta.persistence.lock.timeout` with a positive value is not a way out on PostgreSQL: Hibernate's
  PostgreSQL dialect supports `NOWAIT` and `SKIP LOCKED` but, to my knowledge, not `WAIT n` (not verified here, no
  Hibernate jar in the sandbox; task 1.4 proves what the stack does). The design below does not depend on it.

So when an editor holds the store lock (save, restore, publish, underlay upload, offer writes all use it), the
retention job blocks on that store, the store is not skipped, the other stores after it are not purged, and the job
thread hangs for as long as the other transaction runs. The only test of the skip (`LayoutVersionRetentionTest.
lockTimeoutOfOneStoreLetsOthersRunAndEndsWithFailureNamingSkippedCount`) throws a mocked 409, so it never touches a
real lock (`SCENARIO-MATRIX.md` row EP-90 "Locked store is skipped": `partial`). Source: PR #503 review, queue row EP-129.

Verified 2026-12-07 with a local PostgreSQL 16.15 (two `psql` sessions, session 1 holds `select ... for update` on a
row for 6 s): session 2 with `begin; set local lock_timeout='1500ms'; select ... for update;` fails after 1.54 s with
`ERROR: canceling statement due to lock timeout` (SQLSTATE 55P03). Without the `set local` the second session waits
until the first commits. The CI database is PostgreSQL 16 (`.github/workflows/ci.yaml:185`); tests run on PostgreSQL
(`@RequiresPostgres`), not H2, so this behaviour is the one the tests see.

## What Changes

- `LayoutVersionPurger.purgeStore` sets a transaction-local lock timeout as first statement:
  `select set_config('lock_timeout', :value, true)` (same as `SET LOCAL lock_timeout`), with `:value` from the new
  property `indooro.retention.layout-versions-lock-timeout-ms` (default 2000, source: guess; valid 1 to 60000).
  The setting dies with the `REQUIRES_NEW` transaction, so no other code path and no pooled connection is affected.
- A timed-out lock (PostgreSQL 55P03, arriving as `PessimisticLockException` or `LockTimeoutException`, both caught in
  `lockStore`) becomes the existing 409; the
  existing catch in `LayoutVersionRetention.purgeAll` skips the store, logs it and ends the step with
  `IllegalStateException` ("N store(s) skipped ...") so `DataRetentionJob` records `FAILED`. No change to those two.
- Startup check: a value outside 1 to 60000 stops the start with a message naming the property (0 would mean
  "wait forever" in PostgreSQL, the bug being fixed).
- New real-lock tests on PostgreSQL: a second transaction holds the store lock, the purge of that store is skipped
  within the bound, rows are intact, the other store is purged, the step fails naming the skipped count.
- `application.properties` and the retention operations text get the property.

## Capabilities

### New Capabilities
- none

### Modified Capabilities
- `store-layout-management`: ADDED requirement "Layout version retention gives up on a busy store within a bounded
  wait". (Not `data-retention`: that capability belongs to EP-47 and is not archived; this change adds nothing to it.)

## Impact

- Files: `LayoutVersionPurger.java` (the only product class), `application.properties` (one line plus comment),
  tests `LayoutVersionPurgerPostgresTest.java` or a new `LayoutVersionPurgerLockTest.java`, a `PostgresMigrateProfile`
  subclass for the short timeout, one operations doc paragraph. About 150-250 changed lines.
- API / OpenAPI / contract ledger: none. No endpoint, no DTO, no generated type. The contract lane is not entered.
- Migrations / Flyway order: none, so no "next free number at merge time" is consumed.
- Dependencies: EP-90 (merged: `LayoutVersionPurger` exists on `eng/integration`). No new library.
- Shared files that can conflict: lane `backend-platform` is busy with EP-123 (in-progress in `backlog.yaml`; PR #521 is already merged on `eng/integration`) and EP-128 (after EP-123);
  both are `return-problem-envelope-*` changes in `at/htl/resource/admin/**`, `at/htl/exception/**` and OpenAPI. This
  change touches only `at/htl/admin/service/LayoutVersionPurger.java`, one properties line and test files, so the files
  are disjoint. Soft overlap: `application.properties` (different lines) and the 409 text of `lockStore` is NOT
  touched, so EP-123/EP-128 envelope work on 409 bodies is unaffected.
- Cloud class 1 (Linux, PostgreSQL service as in CI).
- NOT in this change: a lock timeout for user-facing `lockStore` callers (save, restore, publish, underlay, offers);
  `StoreOfferRepository.lockStore` and `PanacheImportSessionStore` locks; a global `lock_timeout` on the datasource;
  retry inside the same night; changing N or the retention registry (nine steps stay nine).
