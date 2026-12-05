## ADDED Requirements

### Requirement: Catalogue imports run as sessions with a server-side preview
`POST /api/stores/{storeId}/catalog/import-sessions` SHALL create an import session from at most 10 000 normalised rows (`line`, optional `id`, `name`, `price`, `layoutCode`, optional `regalLabel`) of at most 8 MiB, for roles `admin`, `region-manager` and `store-manager` within their store scope (HTTP 403 outside it, 401 without login). The server SHALL validate every row, SHALL compare the rows with the store's current own products and SHALL store the result without writing any product. It SHALL answer 409 `NO_ACTIVE_LAYOUT` for a store without an ACTIVE layout, 422 `CATALOG_TOO_LARGE` when the store has more than 10 000 own products or the read was truncated, and 400 for more than 10 000 rows. Every row SHALL get exactly one action: NEW, CHANGED, UNCHANGED, MISSING or REJECTED. Rows SHALL be listable by action and reason in pages of at most 200. A session SHALL expire 24 hours after creation while OPEN, and at most 3 sessions per store SHALL be OPEN (the oldest is discarded).

#### Scenario: Preview of an updated file
- **GIVEN** a store with 205 products and a file with 200 unchanged rows, 3 rows with a new price and 2 new products
- **WHEN** a session is created
- **THEN** the summary shows 2 NEW, 3 CHANGED, 200 UNCHANGED, 5 MISSING and 0 REJECTED, each CHANGED row carries the current document as `before`, and no product document was written

#### Scenario: Store without layout
- **GIVEN** a store without an ACTIVE layout version
- **WHEN** a session is created
- **THEN** the response is HTTP 409 with `NO_ACTIVE_LAYOUT` and no session exists

#### Scenario: Out-of-scope manager
- **WHEN** a store manager of another store creates a session
- **THEN** the response is HTTP 403

#### Scenario: Too many rows
- **WHEN** a request contains 10 001 rows
- **THEN** the response is HTTP 400 and nothing is stored

### Requirement: Import rows are validated with documented reasons
The server SHALL REJECT a row with a reason code and a German text for each of: `ID_INVALID`, `ID_DUPLICATE_IN_FILE` (all occurrences), `ID_AMBIGUOUS`, `NAME_EMPTY`, `NAME_TOO_LONG` (over 180 characters), `PRICE_MISSING`, `PRICE_INVALID` (negative, not finite, above 1 000 000), `LAYOUT_CODE_FORMAT` (not `kategorie/meter/fach/reihe`), `FACH_OUT_OF_RANGE` and `REIHE_OUT_OF_RANGE` (outside 1 to 99), `SHELF_NOT_FOUND` (no shelf of the ACTIVE layout matches category and meter by `ShelfMatching`) and `SHELF_LABEL_MISMATCH` (a given `regalLabel` differs from the matching shelf's label). The summary SHALL state that `fach` and `reihe` are checked by format only because the layout holds no capacity for them.

#### Scenario: Unknown shelf
- **GIVEN** an ACTIVE layout without a shelf `999/1`
- **WHEN** a row with layoutCode `999/1/2/1` is submitted
- **THEN** it is REJECTED with `SHELF_NOT_FOUND` and a text that names `999/1`

#### Scenario: Duplicate ids in the file
- **WHEN** two rows have id 42
- **THEN** both are REJECTED with `ID_DUPLICATE_IN_FILE`

#### Scenario: Prefix is not a match
- **GIVEN** a shelf `310/1` and a row with layoutCode `31/1/1/1`
- **WHEN** the row is validated
- **THEN** it is REJECTED with `SHELF_NOT_FOUND`

### Requirement: Product identity within an import follows a fixed rule
A product of a store SHALL be identified by `id`, an integer from 1 to 2 147 483 647. A row without `id` SHALL adopt the id of the store product whose trimmed, NFC-normalised `name` and `layoutCode` both equal the row's when exactly one exists, SHALL be REJECTED with `ID_AMBIGUOUS` when several exist, and SHALL otherwise be NEW with an id assigned in row order starting at one more than the largest id in the store and in the file. Classification SHALL be UNCHANGED when name, price in cents and layout code are equal, CHANGED otherwise, and a store product SHALL be MISSING only when its id occurs in no row of the file, valid or rejected.

#### Scenario: Re-import without ids
- **GIVEN** a store catalogue that was imported from an id-less file
- **WHEN** the same file is imported again
- **THEN** every row adopts the existing id, all rows are UNCHANGED and no product is NEW

#### Scenario: Rejected row does not remove
- **GIVEN** a store product 7 and a file whose row for id 7 is REJECTED
- **WHEN** the session is created
- **THEN** product 7 is not MISSING

### Requirement: Apply is confirmed, asynchronous, resumable and detects staleness
`POST .../import-sessions/{id}/apply` SHALL require the status OPEN (or APPLY_PARTIAL to resume), SHALL require `confirmChanged` equal to the CHANGED count when CHANGED rows exist, SHALL require `confirmRemoved` equal to the MISSING count when `removeMissing` is true, SHALL answer 409 `REJECTED_ROWS_PRESENT` when REJECTED rows exist and `skipRejected` is not true, SHALL require `confirmMassRemoval` when more than 50 % of the store's products would be removed (provisional), and SHALL answer 409 `SESSION_STALE` and mark the session STALE when the store's catalogue hash or its ACTIVE layout differs from the values at session creation. A valid apply SHALL take a snapshot of all own products first, answer 202, and write NEW and CHANGED rows in batches of 500 and delete MISSING products when requested; apply, resume and rollback SHALL share a store writer lock with ordinary upsert, delete and bulk writers. A competing writer SHALL receive HTTP 409 while a session holds the lock. Per-row results SHALL be recorded; transport failures SHALL mark affected rows UNKNOWN and leave the session APPLY_PARTIAL. Before retry or final applied/failed status, a verification read SHALL compare the full stored document or absence with the intended post-image and pre-image. A confirmed post-image counts as saved, the unchanged pre-image may be retried, a conflicting document is preserved and reported, and an inconclusive read stays UNKNOWN. Resume SHALL check the full pre-image before writing any unfinished row. A session that is APPLYING without progress for 10 minutes SHALL be resumable. Applying an APPLIED session SHALL return the stored result with `Idempotent-Replay: true`. REJECTED rows SHALL never be written.

#### Scenario: Apply with removal
- **GIVEN** a session with 2 NEW, 3 CHANGED, 5 MISSING and `removeMissing=true`
- **WHEN** apply is called with `confirmChanged` 3 and `confirmRemoved` 5
- **THEN** the response is 202 and afterwards the store holds the 200 unchanged, 3 updated and 2 new products and none of the 5 missing ones

#### Scenario: Wrong confirmation
- **WHEN** apply is called with `confirmRemoved` 4 for 5 MISSING rows
- **THEN** the response is HTTP 409 and nothing is written

#### Scenario: Catalogue changed meanwhile
- **GIVEN** a session created before another user deleted a product
- **WHEN** apply is called
- **THEN** the response is 409 `SESSION_STALE` and the session status is STALE

#### Scenario: Repeat after success
- **WHEN** apply is called again on an APPLIED session
- **THEN** the response carries the stored result, `Idempotent-Replay: true`, and no product is written again

#### Scenario: Resume after failure
- **GIVEN** an apply interrupted after 1000 of 1500 writes
- **WHEN** apply is called again
- **THEN** only the remaining 500 rows are written and the final status is APPLIED

#### Scenario: OpenSearch commits before timing out
- **GIVEN** a write returned a timeout after OpenSearch saved the intended document
- **WHEN** the session reconciles the UNKNOWN row through a verification read
- **THEN** the row is recorded as saved without rewriting it and final status reflects the verified result

### Requirement: The newest applied session can be rolled back in one step
`POST .../import-sessions/{id}/rollback` SHALL be allowed only for the newest APPLIED or APPLY_PARTIAL session of the store. Under the shared writer lock, it SHALL reconcile UNKNOWN rows before rollback and restore only rows changed by the session whose current full stored document hash or absence matches the confirmed post-apply state. It SHALL re-index the pre-image or delete the row if the pre-image was absent. It SHALL preserve and report skipped rows with ids and reasons in the response and audit, set ROLLED_BACK, and return the stored result on repeat calls.

#### Scenario: Rollback restores prices
- **GIVEN** an applied session that changed 3 prices
- **WHEN** it is rolled back
- **THEN** the store catalogue hash equals the hash before the apply

#### Scenario: Edited after apply
- **GIVEN** a product whose stored description was manually edited after apply and a second product whose stored document is unchanged
- **WHEN** rollback is called
- **THEN** the edited product is preserved and reported as skipped, and the unchanged product is restored

#### Scenario: Older session
- **GIVEN** two applied sessions
- **WHEN** rollback is called for the older one
- **THEN** the response is HTTP 409

### Requirement: Import sessions are idempotent, audited and retained for a bounded time
Creating a session with the same `Idempotency-Key` and the same rows SHALL return the existing session with `Idempotent-Replay: true`; the same key with different rows SHALL answer 409. Without a key, identical rows (same row hash) while a session of the store is OPEN SHALL return that session. Session state SHALL be stored in PostgreSQL and survive a restart. Create, apply, rollback and discard SHALL each write an audit entry of type `PRODUCT_CATALOG` with the session id, file name, file hash and counts. Terminal sessions and their snapshots SHALL be purged after 30 days (provisional) except the newest applied session per store.

#### Scenario: Retry of a lost create response
- **WHEN** the same create request with the same key is sent twice
- **THEN** one session exists and the second response is marked as a replay

#### Scenario: Restart
- **GIVEN** an OPEN session and a backend restart
- **WHEN** the session is requested again
- **THEN** it is returned unchanged

### Requirement: The bulk endpoint validates layout codes against the active layout
`POST /api/admin/products/bulk` SHALL, for a store with an ACTIVE layout and configuration `indooro.catalog.layout-code-validation=enforce` (default), report each row whose layout code fails the rules `LAYOUT_CODE_FORMAT`, `FACH_OUT_OF_RANGE`, `REIHE_OUT_OF_RANGE` or `SHELF_NOT_FOUND` as a `failed` row with the session's reason text and SHALL write the other rows as before. For a store without an ACTIVE layout, or with the value `off`, the layout code SHALL NOT be checked and the response message SHALL say so. Request limits, store scoping, `Idempotency-Key` semantics and the audit entry SHALL be unchanged; the legacy `POST /api/products/bulk` SHALL be unchanged.

#### Scenario: Script posts an unknown shelf
- **GIVEN** a store whose ACTIVE layout has no shelf `999/1`
- **WHEN** a bulk request with layoutCode `999/1/1/1` is posted
- **THEN** the row is `failed` with the `SHELF_NOT_FOUND` text and the other rows are `saved`

#### Scenario: Validation switched off
- **GIVEN** `indooro.catalog.layout-code-validation=off`
- **WHEN** the same request is posted
- **THEN** the row is saved as before

## MODIFIED Requirements

### Requirement: Store staff can import product spreadsheets safely
The admin catalog import SHALL accept CSV files based on the pilot template (and XLSX when supported), SHALL create an import session so that every row is validated by the server against the selected store's active layout and compared with the store's current catalogue before commit, SHALL show a per-row error table and a preview of new, changed, unchanged, missing and rejected rows, SHALL require explicit confirmation before changing existing products or removing missing ones, SHALL commit through the session's apply step with per-row results, SHALL offer a rollback of the newest applied import, and SHALL write audit log entries per session step.

#### Scenario: Row without shelf
- **GIVEN** a CSV with 120 rows of which row 37 references a missing shelf
- **WHEN** the store manager uploads it
- **THEN** row 37 is listed as rejected with the reason, and apply stays blocked until the row is fixed or "abgelehnte überspringen" is chosen explicitly

#### Scenario: Retry after network loss
- **GIVEN** an apply request whose response was lost
- **WHEN** the user retries
- **THEN** no product is created twice

#### Scenario: Wrong file imported
- **GIVEN** an applied import of the wrong file
- **WHEN** the user chooses "Rückgängig machen" before any other catalogue change
- **THEN** the previous catalogue is restored
