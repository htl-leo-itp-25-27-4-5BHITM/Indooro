## Why

A product has only one identity today: the integer `id` of `at.htl.model.Product`, which is also the OpenSearch document id (`<storeCode>:<id>`, `OpenSearchService.documentId`). The admin UI assigns ids automatically when a file has none (`admin-ui/src/catalogSheet.ts`, `startId`). Verified consequences (audit `docs/engineering/audit/03-backend-and-digitalization.md`, lifecycle gap "stable external product key instead of auto ids", line 333; AD-12 "stable product identity rule per store"):

- Other data points at the integer id: `ingredient_product_mappings.product_id` (`IngredientProductMappingEntity`, recipe to product), upsell data (`at.htl.admin.service.UpsellSuggestionService` reads products by numeric id), shopping lists in the apps. If an id changes or a product is re-created with a new id, these references break silently.
- `add-catalog-import-sessions` (EP-15) defines identity as the integer `id` plus a fallback on exact name and layout code. Both are weak for real retailer data: a GTIN/EAN-13 (13 digits, up to 9 999 999 999 999) does not fit `Integer` (max 2 147 483 647), a renamed or moved product matches nothing, and the EP-15 design lists "do real article numbers fit the integer id" as an open question.
- A file exported from the retailer system carries an article number or EAN per row but no store-local integer. Without a stable key, every re-import either duplicates products or depends on the operator keeping a private id column.

## What Changes

- New optional field `productKey` (string) on the product document: the stable external key of a product within a store, either a GTIN (8, 12, 13 or 14 digits, check digit verified, canonical form 14 digits) or a retailer article number (1 to 40 characters from `A-Z a-z 0-9 . _ / -`, canonical form upper case). The integer `id` stays the primary id and the document id; `productKey` never replaces it.
- Key normalisation and validation as one pure class (`ProductKeys`), reason codes `KEY_INVALID`, `KEY_CHECKDIGIT`, `KEY_TOO_LONG`.
- OpenSearch mapping: `productKey` as `keyword` in `products-index.json`; additive `putMapping` for the existing index at start-up so no reindex is required.
- Uniqueness per store: one product per (store, `productKey`). Checked on every write path (single upsert, bulk, import session apply); conflicts answer a per-row `failed` with a German reason, or 409 for the single upsert.
- Identity rule of the import session (extends EP-15 decision 3): key first, then id, then name plus layout code among products without key. A re-import matches by key, keeps the existing `id` (so recipe mappings, upsell data and shopping lists survive), updates name, price and `layoutCode` (the shelf assignment follows the file), and attaches the key to existing products that had none (adoption). A row never changes the `id` of an existing product.
- Diff additions: reason codes `KEY_ID_MISMATCH`, `KEY_DUPLICATE_IN_FILE`, `KEY_CONFLICT`; CHANGED rows report a changed `productKey` and a changed `layoutCode` as field names; MISSING is never computed for a product whose key appears in the file.
- Admin UI: optional sheet column `produktschluessel` (aliases `ean`, `gtin`, `artikelnummer`) in `catalogSheet.ts`, shown in the preview and in the products table.
- Contract: `Product.productKey` (nullable) in `openspec/specs/shared-api/openapi.yaml`, generated types.
- Docs: short section in the re-import runbook (written by EP-15) on keys and adoption.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `product-catalog-search`: product documents may carry a `productKey`; its format and per-store uniqueness (ADDED requirements).
- `catalog-maintenance-operations`: key-based matching in re-imports, key checks on write endpoints, additive mapping update (ADDED requirements). The existing requirement "Store staff can import product spreadsheets safely" is modified by EP-15; this change adds new requirements next to it and does not restate it.

## Impact

- Backend: `model/Product.java` (field), new `service/ProductKeys.java` (pure normaliser) and `service/ProductKeyIndex.java` (lookup of key owners per store), `service/OpenSearchService.java` (term lookup, mapping update), `service/ProductBulkService.java` (key validation and conflict check; the layout-code hook of EP-15 sits next to it), `resource/admin/AdminProductResource.java` (upsert answers 409 on conflict), `config/OpenSearchStartup.java` (additive mapping), `resources/opensearch/products-index.json`, the EP-15 package `at.htl.admin.catalogimport` (identity step and reason codes).
- Admin UI: `catalogSheet.ts`, `ProductCsvImport.tsx`, `ProductsPage.tsx`, the EP-15 panel `CatalogImportSessionPanel.tsx`.
- Contract: `openspec/specs/shared-api/openapi.yaml` (`Product`; one contract change at a time, whatever the lane, see `lane_notes` in `docs/engineering/backlog.yaml`). Swift and web clients decode `Product` with unknown keys ignored by default (`Codable`); no client change.
- Depends on: EP-15 `add-catalog-import-sessions` (hard: this change extends its identity rule and diff). Touches the same files as EP-15, so it starts after EP-15 is merged. Soft: none. Followers EP-44 (availability and relocation) and EP-45 (offers) use `productKey` to address products across imports.
- No Flyway migration (the document store is OpenSearch). Cloud class 1 (OpenSearch service container as in CI).
- NOT in this change: a different primary id or changing the document id, barcode scanning in the app, GS1 prefix/company lookup, product master data (images, brand), multi-store catalogues, PDF/Belegplan parsing (EP-22), merging duplicate products that already exist, and a decision whether real retailer keys are GTINs (open question).
