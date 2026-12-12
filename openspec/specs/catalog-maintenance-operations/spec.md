# catalog-maintenance-operations Specification

## Purpose
Defines catalog maintenance behavior for OpenSearch-backed products and categories, including index setup/reset, write and bulk import endpoints, deployment readiness checks, health checks, and PDF export utilities.
## Requirements
### Requirement: OpenSearch product index can be initialized
The backend SHALL provide a catalog maintenance operation for creating the OpenSearch product index used by product search, and SHALL allow it only for authenticated users with the `admin` role.

#### Scenario: Product index is created
- **GIVEN** OpenSearch is reachable and the product index is absent
- **WHEN** an admin calls `POST /api/admin/index/create`
- **THEN** the backend creates the product index with the documented product field mappings

#### Scenario: Product index already exists
- **GIVEN** the product index already exists
- **WHEN** an admin calls the index-create endpoint again
- **THEN** the backend returns an explicit failure instead of silently redefining existing data

#### Scenario: Store manager tries to create the index
- **GIVEN** a user authenticated with the `store-manager` role
- **WHEN** they call `POST /api/admin/index/create`
- **THEN** the backend responds with HTTP 403

### Requirement: OpenSearch product index reset is destructive
The backend SHALL expose product index deletion only as an explicit maintenance/reset operation for authenticated users with the `admin` role because it removes indexed product data.

#### Scenario: Product index is deleted
- **GIVEN** an admin intentionally resets product search data
- **WHEN** they call `DELETE /api/admin/index`
- **THEN** the backend deletes the product index and the operator must recreate and reimport product data before search is complete

#### Scenario: Reset is considered for production
- **GIVEN** production-like product data exists
- **WHEN** a future change automates index reset
- **THEN** it must define authorization, backup, and recovery expectations before implementation

#### Scenario: Region manager tries to reset the index
- **GIVEN** a user authenticated with the `region-manager` role
- **WHEN** they call `DELETE /api/admin/index`
- **THEN** the backend responds with HTTP 403 and the index remains

### Requirement: Product write endpoints maintain catalog documents
The backend SHALL support indexing one product with `POST /api/products` and bulk indexing many products with `POST /api/products/bulk` as deprecated legacy paths (headers `Deprecation`, `Sunset` 2027-05-28 by default, `Link` to the `/api/v1/admin/products` successors), and SHALL require the `admin` role plus an active Indooro admin assignment for both write paths. New writes use `/api/admin/products`.

#### Scenario: Single product is indexed
- **GIVEN** an authenticated `admin` supplies a valid product JSON document
- **WHEN** the client calls `POST /api/products`
- **THEN** the backend creates or updates the corresponding OpenSearch document

#### Scenario: Product list is bulk indexed
- **GIVEN** an authenticated `admin` supplies a JSON array of valid products
- **WHEN** the client calls `POST /api/products/bulk`
- **THEN** the backend indexes the supplied products in bulk and reports the processed count

#### Scenario: Non-admin attempts legacy product write
- **GIVEN** Keycloak authentication and Indooro access assignments are configured
- **WHEN** an anonymous user, `region-manager`, or `store-manager` calls `POST /api/products` or `POST /api/products/bulk`
- **THEN** the backend rejects the mutation without changing product catalog data

### Requirement: Catalog health check is available for operations
The backend SHALL provide a health check endpoint at `GET /api/admin/health` for deployment and smoke-test workflows.

#### Scenario: Backend is reachable
- **GIVEN** the backend process is running
- **WHEN** an operator with role `admin` calls `/api/admin/health`
- **THEN** the backend returns `{"status": "UP"}`; other roles and anonymous callers are refused (`AdminResource.health` is `@RolesAllowed("admin")`)

#### Scenario: Protected-route policy applies
- **GIVEN** Keycloak route protection is active
- **WHEN** `/api/admin/health` is evaluated
- **THEN** the expected authentication boundary matches the current `application.properties` permission policy and the `@RolesAllowed("admin")` annotation; the reviewed contract `openspec/specs/shared-api/openapi.yaml` still says `authenticated` for `adminHealth` (see `shared-api`)

### Requirement: Product data is not automatically imported on deployment
The deployment SHALL NOT assume that product JSON files in the repository automatically populate OpenSearch; operators must trigger import or bulk indexing when catalog data is needed.

#### Scenario: Backend starts with empty index
- **GIVEN** the backend is deployed and OpenSearch is reachable
- **WHEN** no product import has been run
- **THEN** product search may return empty results even though the backend itself is healthy

#### Scenario: Operator imports demo data
- **GIVEN** `backend/indooro_server/belegplan.json` or another valid catalog file is available
- **WHEN** an authenticated admin posts it to `/api/products/bulk`
- **THEN** product search can return the imported documents

### Requirement: PDF export creates belegplan PDFs from product data
The backend SHALL expose `POST /api/export/pdf` to authenticated users with the `admin` role to generate a PDF belegplan-style export from supplied product data.

#### Scenario: Product list is exported
- **GIVEN** an admin submits product JSON to `/api/export/pdf`
- **WHEN** PDF generation succeeds
- **THEN** the backend returns an `application/pdf` response with a download filename

#### Scenario: Export fails
- **GIVEN** the product payload or PDF generation fails
- **WHEN** the export endpoint cannot generate a valid PDF
- **THEN** the backend returns an explicit server error instead of a corrupt PDF

#### Scenario: Anonymous export
- **GIVEN** no authenticated session
- **WHEN** a client posts product JSON to `/api/export/pdf`
- **THEN** the backend responds with HTTP 401

### Requirement: Admin product writes use protected catalog maintenance API
The backend SHALL expose protected product catalog maintenance operations under `/api/admin/products` for Admin Platform product creation and updates. Writes SHALL be allowed for the roles `admin`, `region-manager`, `store-manager` and `store-editor` within their store scope and SHALL require a store (`storeId` or `storeCode`); reads additionally allow `store-viewer`.

#### Scenario: Admin indexes single product through admin API
- **GIVEN** an authenticated user with a write role and an active Indooro access assignment for the store submits a valid product document
- **WHEN** the client calls `POST /api/admin/products`
- **THEN** the backend validates the product and creates or updates the matching OpenSearch document

#### Scenario: Public search remains available
- **GIVEN** public customer product search routes are configured
- **WHEN** an anonymous customer calls product read or search endpoints under `/api/products`
- **THEN** product search/read behavior remains available without requiring an admin login

#### Scenario: Invalid admin product is submitted
- **GIVEN** an authenticated admin submits a product missing id, name, price, or layout code
- **WHEN** the backend validates the request
- **THEN** it returns a bad-request response and does not index the product

### Requirement: Catalog admin surfaces maintenance readiness
The redesigned Admin Platform SHALL provide catalog maintenance UI that separates routine product/category editing from higher-risk bulk/import/index maintenance and exposes readiness states for the catalog data used by search and layout navigation.

#### Scenario: Admin opens catalog management
- **WHEN** an `admin` opens catalog management
- **THEN** products and categories can be searched, filtered, sorted, inspected, created, edited, or removed through protected admin workflows with explicit loading, empty, validation, conflict, and error states

#### Scenario: Catalog has missing layout data
- **WHEN** products exist without usable layout codes, store context, category context, or routable position readiness
- **THEN** the UI marks those records as incomplete for navigation without blocking ordinary catalog search visibility

### Requirement: Bulk catalog operations are reviewed before commit
The redesigned Admin Platform SHALL guide bulk product/category imports through upload, parse, review, validation, conflict resolution, commit, and summary states before writing catalog data.

#### Scenario: Admin uploads bulk data
- **WHEN** an `admin` uploads product or category data for import
- **THEN** the UI shows parsed counts, validation errors, warnings, duplicate/conflict rows, and the exact commit action before sending write requests

#### Scenario: Bulk import fails partially
- **WHEN** a bulk import request fails or reports invalid rows
- **THEN** the UI preserves the review context and clearly separates saved, skipped, failed, and retryable records

### Requirement: Destructive catalog maintenance is isolated
The redesigned Admin Platform SHALL isolate destructive index or reset operations from routine product editing and SHALL require explicit confirmation and recovery guidance before such operations are triggered.

#### Scenario: Admin considers index reset
- **WHEN** an `admin` opens a destructive catalog maintenance action such as index reset
- **THEN** the UI explains that product data may need reimport, requires confirmation, and links to the relevant verification/recovery workflow

### Requirement: Category maintenance supports lookup and protected bulk import
The backend SHALL support public category listing and category-code lookup, and SHALL protect bulk category indexing as an admin-only catalog maintenance write path.

#### Scenario: Category code is requested
- **GIVEN** a category has been indexed
- **WHEN** an anonymous or authenticated client calls `GET /api/categories/{categoryCode}`
- **THEN** the backend returns the category or a not-found response without requiring Admin Platform login

#### Scenario: Categories are bulk imported
- **GIVEN** an authenticated `admin` with an active Indooro access assignment supplies a JSON array of category objects
- **WHEN** the client calls `POST /api/categories/bulk`
- **THEN** the backend indexes the categories and reports the count

#### Scenario: Non-admin attempts category bulk import
- **GIVEN** Keycloak authentication and Indooro access assignments are configured
- **WHEN** an anonymous user, `region-manager`, or `store-manager` calls `POST /api/categories/bulk`
- **THEN** the backend rejects the mutation without changing category catalog data

### Requirement: Store staff can import product spreadsheets safely
The admin catalog import SHALL accept CSV files based on the pilot template (and XLSX when supported), SHALL create an import session so that every row is validated by the server against the selected store's active layout and compared with the store's current catalogue before commit, SHALL show a per-row error table and a preview of new, changed, unchanged, missing and rejected rows, SHALL require explicit confirmation before changing existing products or removing missing ones, SHALL commit through the session's apply step with per-row results, SHALL offer a rollback of the newest applied import, and SHALL write audit log entries per session step.

> **Status 2026-12-12 — PARTLY MET:** the session flow (preview, confirmed apply, rollback, audit) is implemented (`CatalogImportSessionResource`, `admin/catalogimport/`, `admin-ui/src/CatalogImportSessionPanel.tsx`). The admin UI accepts only CSV (`ProductCsvImport.tsx`; XLSX is deliberately unsupported, as the clause "when supported" allows). The legacy-document guard (`LegacyDocumentGuard`) is not applied to the session apply, so an apply succeeds while the store still holds legacy documents without `storeCode` that single-product writes refuse with 409. Tracked: none.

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

### Requirement: Admin can read the search index state
`GET /api/admin/index` SHALL be restricted to role `admin` (HTTP 401 without login, 403 for other roles) and SHALL return the alias name, the source index with its document count, the version indices `<prefix><N>` in ascending order with their document counts and an `active` flag, and the version indices that carry the alias. The call SHALL NOT create, change or delete an index or alias. A document count that cannot be read SHALL be `null`. An unreachable search cluster SHALL answer 503 without internal details.

#### Scenario: Overview with an unreadable count
- **GIVEN** the count of `products_v2` fails
- **WHEN** an admin calls `GET /api/admin/index`
- **THEN** the response lists `products_v2` with `docCount: null` and the other versions with their counts

### Requirement: Admin catalog imports show reviewed outcomes
The Admin Platform SHALL parse selected product or category input before mutation, show row-level validation and conflicts, and submit only a reviewed set through authorized maintenance APIs. If the available API cannot guarantee the promised commit behavior, the UI SHALL block that import path and explain the missing capability rather than report an unverified success.

#### Scenario: Imported row is invalid
- **WHEN** a selected catalog file contains a product without a valid identifier, name, price, or supported layout code
- **THEN** the review step identifies the row and reason and does not submit it as a valid item

#### Scenario: Backend returns a partial result
- **WHEN** an authorized import returns a mixture of saved, skipped, and failed rows
- **THEN** the UI reports those counts and affected rows from the backend response and does not label the whole import successful

#### Scenario: Bulk transport outcome is ambiguous
- **WHEN** the bulk request loses its OpenSearch response after submission
- **THEN** the API reports every submitted row as unknown, and the UI keeps automatic commit and retry disabled until staff can reconcile the document IDs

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

> **Status 2026-12-12 — PARTLY MET:** layout-code validation is implemented in `ProductBulkService` (limit 500 products per request). The endpoint does not call `LegacyDocumentGuard.requireNoLegacyDocuments`, unlike the single upsert, delete and availability writes. Tracked: none.

#### Scenario: Script posts an unknown shelf
- **GIVEN** a store whose ACTIVE layout has no shelf `999/1`
- **WHEN** a bulk request with layoutCode `999/1/1/1` is posted
- **THEN** the row is `failed` with the `SHELF_NOT_FOUND` text and the other rows are `saved`

#### Scenario: Validation switched off
- **GIVEN** `indooro.catalog.layout-code-validation=off`
- **WHEN** the same request is posted
- **THEN** the row is saved as before

### Requirement: Re-import matches products by stable key
The catalogue import SHALL match an incoming row to an existing product of the store by `productKey` first, then by product id, and only for products without any key by exact name and layout code. A matched product SHALL keep its product id; the import SHALL update name, price and layout code from the row and SHALL attach the key to a matched product that had none. A row SHALL NOT change the id of an existing product. An absent key in a row SHALL NOT clear a stored key. A product whose key or id appears in the file SHALL NOT be classified as missing.

#### Scenario: Re-import with unchanged file
- **GIVEN** a store whose products carry keys and a file with the same keys, names, prices and layout codes
- **WHEN** the import preview is computed
- **THEN** every row is UNCHANGED and no product would be created

#### Scenario: Product moved to another shelf
- **GIVEN** product 17 with key `04006381333931` at layout code `310/1/1/1`
- **WHEN** the file names the same key with layout code `310/2/1/1`
- **THEN** the row is CHANGED with `changedFields` containing `layoutCode`, apply keeps id 17, and a recipe mapping to product 17 still resolves

#### Scenario: Key adopted by an existing product
- **GIVEN** product 5 without key, name `Milch 1l`, layout code `120/1/1/1`, and no other keyless product with that name and code
- **WHEN** the file contains a row without id, key `04006381333931`, the same name and layout code
- **THEN** the row is CHANGED with `changedFields` containing `productKey`, no new product is created, and the product keeps id 5

#### Scenario: Ambiguous adoption
- **GIVEN** two keyless products with the same name and layout code
- **WHEN** a keyed row without id matches both
- **THEN** the row is REJECTED with reason `ID_AMBIGUOUS` and nothing is attached

#### Scenario: Id and key disagree
- **GIVEN** product 17 holds key K
- **WHEN** a row names id 18 and key K
- **THEN** the row is REJECTED with reason `KEY_ID_MISMATCH` and product 17 is not renumbered

#### Scenario: Same key twice in the file
- **GIVEN** a file in which two rows carry the same canonical key
- **WHEN** the preview is computed
- **THEN** both rows are REJECTED with reason `KEY_DUPLICATE_IN_FILE`

#### Scenario: Row without key keeps the stored key
- **GIVEN** product 17 holds key K and the file row matches it by id without a key column
- **WHEN** the import is applied
- **THEN** product 17 still holds key K

#### Scenario: Keyed product is not removed as missing
- **GIVEN** product 17 holds key K and the file contains K on a row that is rejected for another reason
- **WHEN** missing products are computed
- **THEN** product 17 is not listed as missing

### Requirement: Product write endpoints check the product key
`POST /api/admin/products`, `POST /api/admin/products/bulk` and the import session apply SHALL normalise `productKey`, SHALL refuse invalid keys with reason `KEY_INVALID`, `KEY_CHECKDIGIT` or `KEY_TOO_LONG`, and SHALL refuse a key already owned by another product of the same store with reason `KEY_CONFLICT`, naming the owning product id. In a bulk request other rows SHALL still be written. Products without a key SHALL be written as before.

#### Scenario: Bulk with one conflicting row
- **GIVEN** product 1 of store A holds key K
- **WHEN** a bulk request of 3 products includes product 2 with key K
- **THEN** the response has 2 `saved` rows and 1 `failed` row with a German reason that names product 1

#### Scenario: Invalid key in single upsert
- **GIVEN** an admin with access to the store
- **WHEN** they save a product with a 13-digit key with a wrong check digit
- **THEN** the response is 400 and nothing is stored

### Requirement: Product key mapping is added without reindex
At start-up the backend SHALL ensure that the active product index maps `productKey` as `keyword`, adding the mapping to an existing index when it is missing, and SHALL NOT start accepting product writes with keys when the field exists with a different type.

#### Scenario: Existing index without the field
- **GIVEN** a product index created before this change
- **WHEN** the backend starts
- **THEN** the mapping contains `productKey` as `keyword` and existing documents are unchanged

#### Scenario: Mapping clash
- **GIVEN** an index where `productKey` is mapped as `text`
- **WHEN** the backend prepares the index
- **THEN** preparation reports not ready with a message that names the field and no product is written

### Requirement: Store staff can record availability and relocation of products in bulk
The system SHALL provide `POST /api/admin/products/availability` for a store named by `storeId` or `storeCode`, accepting 1 to 500 items that each address one product by `id` or by `productKey` (exactly one) and set `availability` to `AVAILABLE`, `UNAVAILABLE` (with `reason` `OUT_OF_STOCK` or `DISCONTINUED`) or `RELOCATED` (with `relocatedLayoutCode`). The caller SHALL have access to the store. The request SHALL change only the availability fields and `availabilityUpdatedAt` of the addressed products. `AVAILABLE` SHALL remove all four availability fields. The response SHALL contain one row per item in request order with status `saved`, `failed` (with a German reason and a reason code) or `unknown`.

#### Scenario: Mark a product out of stock
- **GIVEN** product 12 exists in store S1
- **WHEN** an authorised admin sends `[{"id":12,"availability":"UNAVAILABLE","reason":"OUT_OF_STOCK"}]` for `storeCode=S1`
- **THEN** row 1 is `saved`, product 12 has `availability` `UNAVAILABLE` and its name, price and `layoutCode` are unchanged

#### Scenario: Address by product key
- **GIVEN** product 12 has `productKey` `04006381333931`
- **WHEN** an item names `"productKey":"4006381333931"` with `UNAVAILABLE`
- **THEN** product 12 is changed

#### Scenario: Return a product to normal
- **GIVEN** product 12 is `RELOCATED` to `520/2/3/1`
- **WHEN** an item sets `AVAILABLE`
- **THEN** none of the four availability fields remains on the document and shoppers see the home shelf

#### Scenario: One bad row does not stop the others
- **GIVEN** a request with three items of which the second names an unknown id
- **WHEN** it is processed
- **THEN** rows 1 and 3 are `saved` and row 2 is `failed` with reason code `PRODUCT_NOT_FOUND`

#### Scenario: Request limits
- **WHEN** a request has 0 or 501 items, or names no store
- **THEN** the response is HTTP 400 and nothing is written

#### Scenario: No access to the store
- **WHEN** a caller without access to the store sends the request
- **THEN** the response is HTTP 403 and nothing is written

### Requirement: Availability items are validated per row
Each item SHALL be rejected as a `failed` row when: it names both or neither of `id` and `productKey` (`ADDRESS_INVALID`) or an invalid key (`KEY_INVALID`, `KEY_CHECKDIGIT`, `KEY_TOO_LONG`); the product does not exist in the store (`PRODUCT_NOT_FOUND`); the status is unknown (`AVAILABILITY_INVALID`); `UNAVAILABLE` has no valid reason (`REASON_REQUIRED`) or another status carries a reason (`REASON_NOT_ALLOWED`); `RELOCATED` has no target (`TARGET_REQUIRED`) or another status carries one (`TARGET_NOT_ALLOWED`); the target is not a valid layout code of the store, checked against the active layout when one exists (`TARGET_INVALID`); the target equals the home `layoutCode` (`TARGET_SAME_AS_HOME`); or the same product is addressed twice in the request (`DUPLICATE_ROW`, all occurrences).

#### Scenario: Reason missing
- **WHEN** an item sets `UNAVAILABLE` without `reason`
- **THEN** the row is `failed` with `REASON_REQUIRED` and the product is unchanged

#### Scenario: Target is not a shelf of the active layout
- **GIVEN** the store has an active layout without shelf `999/9/9/9`
- **WHEN** an item relocates a product to `999/9/9/9`
- **THEN** the row is `failed` with `TARGET_INVALID`

#### Scenario: Target without active layout
- **GIVEN** the store has no active layout
- **WHEN** an item relocates a product to `520/2/3/1`
- **THEN** the format is checked, the row is `saved`, and the response message states that the shelf was not checked

#### Scenario: Same product twice
- **WHEN** two items address product 12 by `id` and by its `productKey`
- **THEN** both rows are `failed` with `DUPLICATE_ROW` and product 12 is unchanged

#### Scenario: Relocation to the home shelf
- **GIVEN** product 12 has `layoutCode` `310/1/1/1`
- **WHEN** an item relocates it to `310/1/1/1`
- **THEN** the row is `failed` with `TARGET_SAME_AS_HOME`

### Requirement: Availability changes are audited and tolerate transport failure
Each saved availability change SHALL write an audit entry with the previous and the new availability fields. When OpenSearch cannot be reached the response SHALL be HTTP 503, the rows SHALL be `unknown`, and a retry of the same request SHALL be safe because the operation sets state.

#### Scenario: Audit entry
- **WHEN** product 12 is marked `UNAVAILABLE`
- **THEN** an audit entry of type `PRODUCT` with action `AVAILABILITY` exists for product 12 with before and after values

#### Scenario: OpenSearch down
- **GIVEN** OpenSearch is unreachable
- **WHEN** a request is sent
- **THEN** the response is HTTP 503 and every row is `unknown`

### Requirement: Whole-document product writes keep availability
Every write that replaces a whole product document (single upsert, bulk import, import session apply and rollback, legacy product endpoints) SHALL keep the stored availability fields of that product and SHALL ignore availability fields in the request body. A product without stored availability SHALL stay without it.

#### Scenario: Spreadsheet re-import
- **GIVEN** product 12 is `UNAVAILABLE`
- **WHEN** a bulk import changes the price of product 12 and the row carries no availability
- **THEN** the price is updated and product 12 is still `UNAVAILABLE`

#### Scenario: Request body tries to set availability
- **WHEN** an upsert body for product 12 contains `"availability":"UNAVAILABLE"` and product 12 is available
- **THEN** the stored document stays available

#### Scenario: Rollback after an availability change
- **GIVEN** an applied import session changed the price of product 12 and product 12 was then marked `UNAVAILABLE`
- **WHEN** the session is rolled back
- **THEN** the price is restored, product 12 is still `UNAVAILABLE`, and the row is not skipped for having been edited

#### Scenario: Shelf change by import keeps the relocation
- **GIVEN** product 12 is `RELOCATED` to `520/2/3/1`
- **WHEN** an import moves its home `layoutCode` to `310/2/1/1`
- **THEN** the home shelf is updated and the product is still `RELOCATED` to `520/2/3/1`

### Requirement: The index mapping contains the availability fields
The product index definition and the start-up preparation SHALL define `availability`, `availabilityReason` and `relocatedLayoutCode` as `keyword` and `availabilityUpdatedAt` as `date`, and SHALL add missing fields to an existing index without a reindex. A field that exists with another type SHALL make the preparation fail with a log message naming the field.

#### Scenario: Existing index without the fields
- **GIVEN** an active product index created before this change
- **WHEN** the backend starts
- **THEN** the four fields are added and a term query on `availability` matches stored documents

#### Scenario: Type clash
- **GIVEN** `availability` exists with type `text`
- **WHEN** the backend prepares the index
- **THEN** preparation reports not ready and the log names `availability`

