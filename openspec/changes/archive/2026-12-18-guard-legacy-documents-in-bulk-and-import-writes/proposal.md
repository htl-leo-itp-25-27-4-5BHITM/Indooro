## Why

`LegacyDocumentGuard.requireNoLegacyDocuments` blocks store-scoped writes with HTTP 409 while the product index still holds documents without `storeCode`, because a store-scoped document id (`<storeCode>:<id>`) next to a legacy document (`<id>`) would list a product twice. The single upsert, the delete, the availability endpoint and the legacy `POST /api/products` call it. `POST /api/admin/products/bulk` and the catalogue import-session apply write the same documents and do not. The status notes of "Products belong to exactly one store", "The bulk endpoint validates layout codes against the active layout" and "Store staff can import product spreadsheets safely" record this gap; `docs/agents/KNOWN-ISSUES.md` lists it in KI-09.

## What Changes

- `POST /api/admin/products/bulk` answers 409 (same body and text as the single upsert) before it writes anything while legacy documents exist; 500 when they cannot be counted (fail closed).
- `POST /api/stores/{storeId}/catalog/import-sessions/{sessionId}/apply` does the same before the worker starts. Preview (create, rows, get) and rollback are not blocked.
- Status notes of the three requirements are updated; KI-09 shrinks to the store scoping of the recipe and upsell lookups plus the deprecated `POST /api/products/bulk`.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `product-catalog-search`: adds the requirement that store-scoped catalogue writes are refused while legacy documents exist.

## Impact

- `backend/indooro_server`: `AdminProductResource.bulkImport`, `CatalogImportSessionResource.apply`; tests `AdminProductBulkTest`, `CatalogImportSessionResourceTest`.
- No API shape change; one more 409 case on two endpoints. Stores that have no legacy documents (the local stack and any migrated cluster) see no difference.
