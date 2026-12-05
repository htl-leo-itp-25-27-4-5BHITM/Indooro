## Context

Verified state:

- Document model `at.htl.model.Product`: `id` (Integer), `name`, `price` (Double), `layoutCode`, `storeId`, `storeCode`. OpenSearch document id `<storeCode>:<id>` (`OpenSearchService.documentId`). `ProductBulkService.validateProduct` requires id, non-blank name, price >= 0 and non-blank layout code; `MAX_PRODUCTS_PER_REQUEST` = 500; a duplicate document id inside one request answers 400 for the whole request. Writes use `refresh=wait_for`, so a read after a write sees it.
- `AdminProductResource.bulkImport`: query `storeId|storeCode` required, store scope via `adminAccessService.requireStoreAccess`, optional `Idempotency-Key`, in-memory `BulkIdempotencyCache`, audit `PRODUCT_CATALOG/BULK_IMPORT`, 503 on transport failure with rows `unknown`.
- `StoreProductSource.loadStoreProducts(storeId, storeCode)` pages with `search_after` on `id`, `PAGE_SIZE` 500, `MAX_PAGES` 20 (so at most 10 000 documents, then `truncated`), returns only id, name, layoutCode; it also loads the global catalogue and filters.
- `ShelfMatching` (`admin/readiness`): category base exact, meter from element or category; layout code needs at least base and numeric meter. Layout validator rules for published shelves: category `^[1-9]\d{0,3}/[1-9]\d{0,2}$`; layout code format `^\d{1,4}/\d{1,3}/\d{1,2}/\d{1,2}$` and must start with `category + "/"` (audit 1.1).
- Layout has no capacity for `fach` or `reihe` (audit 4.4); `productPositions` is a free list.
- UI import: `ProductCsvImport.tsx` and `CatalogImport.tsx` use `catalogCsv.ts` (RFC 4180, BOM, delimiter, Windows-1252 fallback), `catalogSheet.ts` (`reviewSheet`: required columns `name, kategorie, meter, fach, reihe`, `preis` mandatory to import, optional `id`, `regal_label`, automatic ids from `startId` skipping existing ids), `catalogImportRunner.ts` (blocks of 100, one `Idempotency-Key` per block). `reviewSheet` already validates shelf existence and previews overwrite ids. Reuse its parsing, row validation feedback and overwrite preview before the authoritative server diff. `AdminProductResource` already provides ordinary upsert, delete and bulk writers, with bulk request validation and per-row results. Keep those entry points and coordinate their writes with session apply and rollback.
- `%test` profile: `quarkus.flyway.migrate-at-start=false`, no database in the default suite; precedent for external services: `StoreIsolationOpenSearchIntegrationTest` skips locally if unreachable and fails when `CI=true`. `DataRetentionJob` and `DataRetentionService` exist for purges. Latest Flyway migration is `V20__store_released.sql`.

## Goals / Non-Goals

**Goals:**
- No product is written, changed or removed before the operator saw a per-row preview computed by the server against the real current catalogue and the real active layout.
- A re-import of the same file changes nothing; an updated file changes exactly the differing products.
- One-step rollback with a precise precondition.
- Bounded work, resumable after a restart.

**Non-Goals:**
- Parsing CSV on the server (the admin UI already does and is well tested; the server validates the normalised rows).
- XLSX, PDF/Belegplan with prices, images, multi-store, changing the search mapping.
- Multi-step history or redo; only the latest applied session per store can be rolled back.

## Decisions

### 1. Data model (migration `V<next>__catalog_import_sessions.sql`, next free number at merge)

- `catalog_import_sessions`: `id uuid pk`, `store_id uuid fk`, `status` (`OPEN`, `APPLYING`, `APPLIED`, `APPLY_PARTIAL`, `STALE`, `ROLLED_BACK`, `DISCARDED`, `EXPIRED`), `source_file_name`, `source_sha256`, `rows_sha256` (hash of the normalised row list), `idempotency_key` (nullable), `layout_version_id`, `base_hash` (hash of the catalogue at plan time), `options jsonb` (`removeMissing`, `skipRejected`), `summary jsonb` (counts per action and reason), `created_by_role`, `created_by_label`, `created_at`, `updated_at`, `applied_at`, `rolled_back_at`, `expires_at`. Unique `(store_id, idempotency_key)` where the key is not null; unique partial index `(store_id) where status = 'APPLYING'`.
- `catalog_import_rows`: `session_id`, `row_no`, `source_line`, `product_id` (nullable for rejected rows without a valid id), `action` (`NEW`, `CHANGED`, `UNCHANGED`, `MISSING`, `REJECTED`), `reason_code`, `reason_text`, `payload jsonb` (normalised incoming product), `before jsonb` (current document for CHANGED and MISSING), `apply_status` (`PENDING`, `SAVED`, `FAILED`, `UNKNOWN`), `apply_reason`, `post_apply_document_hash` (full canonical stored document hash or explicit absence for a confirmed delete). Index `(session_id, action, row_no)`.
- `catalog_import_snapshots`: `session_id pk`, `products jsonb` (all own products of the store at apply start, at most 10 000), `created_at`.
- Retention: OPEN sessions expire after 24 h; terminal sessions and snapshots are purged after 30 days (provisional) by a new `DataRetentionService` method called from `DataRetentionJob`; the newest APPLIED session per store is kept until superseded.
- Store access and role: `admin`, `region-manager`, `store-manager` with scope (`requireStoreAccess`), as the bulk endpoint.

### 2. Limits

At most 10 000 rows per session (equals the 10 000 products `StoreProductSource` can read), request body at most 8 MiB, `name` at most 180 characters, at most 3 OPEN sessions per store (the oldest is discarded), `page size` at most 200 for row listing. A store with more than 10 000 own products or a truncated read answers 422 `CATALOG_TOO_LARGE` (same boundary the UI enforces today). A store without an ACTIVE layout answers 409 `NO_ACTIVE_LAYOUT` (the import order is layout first). Apply works in batches of 500 documents.

### 3. Identity rule

Within a store a product is identified by `id`, the retailer article number as an integer in 1..2 147 483 647. Rows are processed in this order:
1. Row has `id`: valid integer, otherwise REJECTED `ID_INVALID`. The same `id` twice in the file marks every occurrence REJECTED `ID_DUPLICATE_IN_FILE`.
2. Row has no `id`: exact match of (trimmed, Unicode NFC) `name` and `layoutCode` against the store's catalogue; exactly one match adopts that product's id; more than one match is REJECTED `ID_AMBIGUOUS`; no match gets a new id. New ids are assigned in row order starting at `max(existing ids, ids in file) + 1`.
3. Rows without `id` and adopted ids count as the same product in a re-import; a changed name or layout code of an id-less row is therefore NEW (and the old product MISSING). This is stated in the UI text.
The identity rule is a decision of AD-12; if real article numbers are not integers it changes (Open Questions).

### 4. Row validation and diff

For every incoming row the server validates: name non-blank and at most 180 characters (`NAME_EMPTY`, `NAME_TOO_LONG`); price present, finite, 0 to 1 000 000, at most two decimals after rounding to cents (`PRICE_MISSING`, `PRICE_INVALID`); layout code matching `^\d{1,4}/\d{1,3}/\d{1,2}/\d{1,2}$` with `fach` and `reihe` between 1 and 99 (`LAYOUT_CODE_FORMAT`, `FACH_OUT_OF_RANGE`, `REIHE_OUT_OF_RANGE`); a shelf exists in the ACTIVE layout whose `ShelfMatching.matches(category, meter, layoutCode)` is true (`SHELF_NOT_FOUND`, text names `kategorie/meter`); when the row carries `regalLabel` it equals the label of the matching shelf, comparison trimmed and case-insensitive (`SHELF_LABEL_MISMATCH`, text lists the layout labels). The layout has no `fach`/`reihe` capacity, so only the format range is checked and the response says so in `summary.fachReiheChecked = "format"`; a capacity check is possible only after the layout carries such data (Open Questions).
Valid rows are classified against the store's current own products: id absent is NEW; id present with equal name (trimmed, NFC), equal price in cents and equal layout code is UNCHANGED; otherwise CHANGED (the row stores `before`). MISSING = own products whose id appears in no row of the file (valid or rejected), so a rejected row never causes a removal. Unknown OpenSearch fields on existing documents are preserved only if they are in the model (`Product`); other fields do not exist in the mapping.

### 5. Hashes and staleness

`base_hash` is SHA-256 over canonical full stored documents sorted by id. Compare it and the active layout id at apply start under the store writer lock. On a mismatch mark the session STALE and return 409 `SESSION_STALE`. Record each affected row’s full post-apply document hash or an explicit absence marker for deletes.

### 6. Apply (asynchronous, resumable)

`POST .../{id}/apply` body `{ removeMissing, skipRejected, confirmChanged, confirmRemoved, confirmMassRemoval }`, header `Idempotency-Key` optional. Preconditions, each a 409 or 422 with a code: status OPEN (APPLY_PARTIAL resumes; APPLIED returns the stored result with `Idempotent-Replay: true`); `confirmChanged` equals the CHANGED count when CHANGED > 0; with `removeMissing` the confirmed count equals MISSING; rejected rows exist and `skipRejected` is false (`REJECTED_ROWS_PRESENT`); removal of more than 50 % of the current catalogue (provisional) needs `confirmMassRemoval`. Then: acquire a store-scoped writer lock shared by session apply/resume/rollback and every ordinary upsert, delete and bulk writer for that store (including any legacy path), snapshot written (own products, full documents), status APPLYING, worker on a managed executor (`202 Accepted`, `Location` = session). The worker writes NEW and CHANGED rows in batches of 500 through `ProductBulkService.write` (store stamping, conflict handling, `refresh=wait_for`) and deletes MISSING products in batches through a new `OpenSearchService.deleteProducts(storeCode, ids)` bulk call; per-row `apply_status` is recorded; transport failures mark rows UNKNOWN and keep the session APPLY_PARTIAL pending reconciliation. Before retrying or marking a row saved or failed, verify the stored document by id (or absence for a delete). An intended post-image confirms success, the unchanged pre-image permits retry, and a different document is a conflict. An inconclusive read leaves the row UNKNOWN. Never mark the session applied or failed while a row is UNKNOWN. APPLY_PARTIAL and a session whose APPLYING heartbeat (`updated_at`) is older than 10 minutes are resumable: a repeated apply reconciles UNKNOWN rows first, then processes only unfinished rows whose full pre-image is unchanged. Normal writers receive HTTP 409 while the apply or rollback lock is held. During a pause they may write, and resume preserves those edits as conflicts. On completion without failures: status APPLIED, per-row post-image hashes stored, audit entry with counts.

### 7. Rollback

`POST .../{id}/rollback` is allowed for the newest APPLIED or APPLY_PARTIAL session. Under the shared writer lock, reconcile all UNKNOWN rows first. Restore only affected rows whose current full-document hash (or absence) equals the confirmed post-apply hash (or absence). Re-index their pre-image, or delete them if the pre-image was absent. Preserve conflicting rows and report skipped ids and reasons in the response and audit. Store ROLLED_BACK and the result for idempotent replay.

### 8. Bulk endpoint validation

`ProductBulkService` gets a `LayoutCodeChecker` (shared with sessions) used by `POST /api/admin/products/bulk` when the store has an ACTIVE layout: invalid rows become `failed` rows with the reason text of decision 4 and the rest is written as before. Without an active layout the check is skipped and the response message says "Layout-Code nicht geprüft: kein aktives Layout". Config `indooro.catalog.layout-code-validation` = `enforce` (default) or `off`. The legacy `POST /api/products/bulk` (global catalogue) is unchanged. The in-memory `BulkIdempotencyCache` stays for the bulk endpoint; sessions do not use it.

### 9. API summary

| Method and path | Result |
|---|---|
| `POST /api/stores/{storeId}/catalog/import-sessions` | 201 session with `summary`; 200 replay for same idempotency key or same `rows_sha256` while OPEN |
| `GET .../import-sessions` | last 20 sessions |
| `GET .../import-sessions/{id}` | session, `summary`, status, progress counts |
| `GET .../import-sessions/{id}/rows?action=&reason=&page=&size=` | rows with `action`, `reasonCode`, `reasonText`, `sourceLine`, `payload`, `before` |
| `POST .../{id}/apply` | 202 |
| `POST .../{id}/rollback` | 200 |
| `DELETE .../{id}` | 204 for OPEN sessions only |

Create body: `{ fileName, fileSha256?, rows:[{line, id?, name, price, layoutCode, regalLabel?}], options:{removeMissing?, skipRejected?} }`. Error body is the existing `ApiErrorResponse`; codes above appear as the message prefix `CODE: text` (the existing mapper has no machine code field).

### 10. Admin UI

`ProductCsvImport.tsx` keeps parsing and local review (`reviewSheet`); a new step "Mit Markt abgleichen" posts normalised rows (automatic id assignment in the UI is removed: ids are the server's job, the UI sends `id` only when the file has one). `CatalogImportSessionPanel.tsx` shows tabs Neu, Geändert, Unverändert, Fehlt im Import, Abgelehnt with counts and paged tables (reason, line, before/after for CHANGED), the switch "Fehlende Produkte entfernen" with the count to confirm, a progress bar while APPLYING (poll every 1 s, stop on terminal status), the result, and "Rückgängig machen" for the newest applied session. `catalogImportRunner.ts` is deleted if `scripts/live-catalog-bulk.mjs` does not need it.

## Risks / Trade-offs

- Identity rule: real retailer article numbers may not fit (non-numeric, leading zeros, more than 9 digits). Mitigation: decision is explicit and `(Mensch)`-flagged; the name+layoutCode fallback keeps pilots working.
- Apply is not atomic across OpenSearch; resumability and the snapshot are the answer, not a transaction.
- Default `enforce` on the bulk endpoint can break scripts that load products before the layout exists. Mitigation: documented, config switch, ops scripts checked in task 5.4. `(Mensch: Team-Entscheid)` on the default.
- Snapshots hold whole catalogues; 10 000 documents of about 200 bytes are about 2 MB per session; purge after 30 days.
- A restart during APPLYING leaves a session that the heartbeat rule recovers; the single-writer index prevents parallel applies.
- Provisional thresholds: 24 h expiry, 30 days retention, 50 % mass-removal guard.

## Migration Plan

Additive tables; deploy; the UI switches to sessions in the same release; the bulk endpoint keeps its contract and gains the layout check (config `off` restores the old behaviour). Rollback: redeploy the previous image (tables unused), set `indooro.catalog.layout-code-validation=off` if needed.

## Test Strategy

- Linux cloud, default suite (no database): service logic against an in-memory implementation of the session store interface and a stub catalogue reader: diff classification, identity rule, reasons, hashes, staleness, apply and rollback state machine, confirmations, limits, idempotency, resume after simulated failure; resource tests for status codes and roles; `ProductBulkService` layout check. Test ordinary writes from a second worker, a timed-out commit confirmed by read, and a post-apply edit to a field outside the import columns.
- Linux cloud with services (CI backend job gets a Postgres service container and the existing OpenSearch container): `CatalogImportSessionPostgresTest` (Flyway migration applied, constraints, partial unique indexes) and `CatalogImportSessionOpenSearchTest` (apply, delete, rollback against real OpenSearch; skip locally if unreachable, fail when `CI=true`, like `StoreIsolationOpenSearchIntegrationTest`).
- Admin UI: unit tests for the client and panel logic, Playwright with mocked API for the whole flow, `npm run contract:check`.
- Local (Mensch/Docker): `scripts/ops/full_run/run_full_local.sh` extended by a re-import step; first real retailer file.

## Definition of Done

- Re-importing the same 205-product file twice reports 0 NEW, 0 CHANGED, 205 UNCHANGED and writes nothing (OpenSearch test).
- A changed price shows as CHANGED with before and after; apply, then rollback restores the previous documents exactly (compared by hash).
- A row with an unknown shelf is REJECTED by the session and `failed` in the bulk endpoint, with the same text.
- Limits and staleness verified by tests; migration verified in the CI Postgres job; `openspec validate add-catalog-import-sessions --strict` green.

## Open Questions

- (Mensch: Team-Entscheid) Do real retailer article numbers fit the integer `id`? If not, a separate `articleNumber` keyword in the OpenSearch mapping (reindex) becomes necessary. Real data and its provenance are not available (open tasks 3.6, 5.2 of `prepare-pilot-store-operations`). Not a blocker for this change.
- (Mensch: Team-Entscheid) Default of `indooro.catalog.layout-code-validation` (`enforce` proposed).
- Should the layout record per-shelf `fach` and `reihe` counts so the bounds check can be exact? Not decided; format check only for now.
- Retention periods and the 50 % guard are provisional.
