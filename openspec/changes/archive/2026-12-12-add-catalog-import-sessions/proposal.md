## Why

Importing and re-importing a store's catalogue is the second large manual and error-prone step of onboarding (audit `docs/engineering/audit/03-backend-and-digitalization.md` section 4.4, hotspot 4; AD-12). Verified today:

- `POST /api/admin/products/bulk` (`AdminProductResource.bulkImport`, `ProductBulkService.write`) writes at once. Same id in the store means overwrite; the only preview is client-side (`admin-ui/src/catalogSheet.ts` `reviewSheet`, `catalogImportRunner.ts`), which reads at most 10 000 existing ids (`existingIds`).
- Re-importing a file without ids creates new products with new automatic ids, so every re-import duplicates the catalogue. There is no "remove products that are no longer in the file", no import batch id and no rollback (documented caveat in `scripts/pilot-data/README.md`).
- The backend never checks `layoutCode` against a layout; only the UI, the converter script and readiness (`PRODUCT_NO_SHELF`) do. A script or old client can write products that point to no shelf.
- The idempotency cache for bulk batches is in memory on one replica (`BulkIdempotencyCache`); a restart forgets it.
- Real retailer data has not been converted yet and its provenance is open (audit tasks 3.6, 5.2), so the first real import will be a re-import loop of corrections; this is when diff and rollback pay off.

## What Changes

- New import session API under `/api/stores/{storeId}/catalog/import-sessions`: create (validated rows from the admin UI, server re-validates everything and computes a diff against the store's current catalogue), paged row listing by action, apply (asynchronous, resumable), rollback of rows that still match their full post-apply state, with skipped rows reported, discard, list. Sessions, rows and snapshots are stored in PostgreSQL (migration), so they survive restarts.
- Diff classes per row: NEW, CHANGED, UNCHANGED, MISSING (in the store but not in the file), REJECTED with a machine-readable reason code and a German text.
- Identity rule per store: `id` (the retailer article number as an integer). Rows without `id` are matched by exact name plus layout code when exactly one product matches, so re-importing an id-less file does not duplicate; otherwise they are NEW with deterministically assigned ids. Rules and edge cases in `design.md`.
- Idempotent create (`Idempotency-Key` or content hash while a session is open) and idempotent apply; stale detection when the catalogue or the active layout changed between preview and apply.
- Optional removal of MISSING products with explicit count confirmation; mass-removal guard.
- `POST /api/admin/products/bulk` validates `layoutCode` against the ACTIVE layout of the store server-side (rows fail with the same reason codes); it remains the low-level write primitive and the endpoint for scripts. Default `enforce`, configurable.
- Admin UI: CSV import page gets a server preview step (tabs per diff class, reasons, paging), confirm, progress, result and "Rückgängig machen". Audit entries for create, apply, rollback.
- Docs: catalogue re-import runbook.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `catalog-maintenance-operations`: import sessions, diff, apply, rollback, limits, server-side layout code validation in the bulk endpoint, session-based import for store staff (modified requirement "Store staff can import product spreadsheets safely").
- `product-catalog-search`: product identity within a store.

## Impact

- Backend: new package `at.htl.admin.catalogimport` (service, resource, entities, repositories), `service/ProductBulkService.java` (layout code check hook), `service/OpenSearchService.java` (bulk delete, full store read), `admin/readiness/StoreProductSource.java` (shared reader, or new `StoreCatalogReader`), `admin/service/DataRetentionService.java`/`DataRetentionJob.java` (purge), migration `V<next>__catalog_import_sessions.sql`, `resource/admin/AdminProductResource.java`.
- Admin UI: `ProductCsvImport.tsx`, `CatalogImport.tsx`, `catalogImportRunner.ts`, new `catalogImportSession.ts`, `CatalogImportSessionPanel.tsx`, `api/` client.
- Contract: `openspec/specs/shared-api/openapi.yaml`, generated types. CI: Postgres service container in the backend job (task 6.1).
- Scripts: `scripts/ops/load_store_catalog.py`, `scripts/ops/migrate_products_to_store.py`, `scripts/pilot-data/csv_to_ndjson.py` use the bulk endpoint or produce files for it; they keep working with a valid active layout (task 5.4 checks).
- Depends on: nothing hard; `add-store-scoped-catalog` and `prepare-pilot-store-operations` should be archived first (their conventions are reused). Shares a Flyway version number and `openapi.yaml` with EP-14 and EP-16.
- Cloud class 1 (Postgres and OpenSearch service containers). The first real retailer file is a `(Mensch)` step.
- Relation to existing changes: builds on `add-store-scoped-catalog` (store scoping, bulk endpoint, idempotency key) and `add-store-setup-checklist` (the checklist links to the CSV import); `release-pilot-backend` is unaffected. Out of scope: PDF/Belegplan conversion with prices, product images, multi-store catalogues, XLSX parsing, changing the OpenSearch mapping or a separate `articleNumber` field (open question), `fach`/`reihe` capacity per shelf (the layout has none).
