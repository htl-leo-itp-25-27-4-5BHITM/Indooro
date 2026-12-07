## ADDED Requirements

### Requirement: Layout version retention gives up on a busy store within a bounded wait
The purge of one store in the retention step `layout-versions` SHALL wait at most `indooro.retention.layout-versions-lock-timeout-ms` milliseconds for the store lock and for any row lock its delete meets, and SHALL then fail with the store-lock conflict (HTTP 409 `WebApplicationException`) without deleting any row of that store. The wait limit SHALL apply only to the transaction of that purge and SHALL NOT change the lock wait of save, restore, publish or any other caller. The property SHALL default to 2000 and MUST be an integer from 1 to 60000; any other value SHALL stop the start with an error message that names the property and the value. A skipped store SHALL NOT stop the purge of the remaining stores, and the step SHALL end as `FAILED` with a message that names the number of skipped stores.

#### Scenario: Busy store is skipped within the bound
- **GIVEN** a transaction holds the store lock of store A for longer than the configured wait, and store A has more versions than N
- **WHEN** `LayoutVersionPurger.purgeStore` runs for store A
- **THEN** it ends with a 409 after about the configured wait (well below the time the lock is held) and every layout version of store A is still present

#### Scenario: Other stores are still purged and the step fails
- **GIVEN** store A is locked as above and store B has surplus versions
- **WHEN** `LayoutVersionRetention.purgeAll(N)` runs
- **THEN** the surplus versions of store B are deleted, the call ends with an `IllegalStateException` whose message contains the number 1 and the word "skipped", and the rows of store A are untouched

#### Scenario: Skipped store is purged the next run
- **GIVEN** the lock of store A was released after a skipped run
- **WHEN** `LayoutVersionPurger.purgeStore` runs for store A again
- **THEN** the surplus versions are deleted as without a lock

#### Scenario: The wait limit does not leak
- **GIVEN** a purge of a store was skipped because of the wait limit
- **WHEN** a new transaction on the same data source reads `current_setting('lock_timeout')`
- **THEN** the value is `0` (PostgreSQL default, no limit)

#### Scenario: Value 0 is refused
- **GIVEN** `indooro.retention.layout-versions-lock-timeout-ms=0`
- **WHEN** the application starts
- **THEN** the start fails and the message contains `indooro.retention.layout-versions-lock-timeout-ms`

#### Scenario: Value above the bound is refused
- **GIVEN** `indooro.retention.layout-versions-lock-timeout-ms=60001`
- **WHEN** the application starts
- **THEN** the start fails and the message contains the property name
