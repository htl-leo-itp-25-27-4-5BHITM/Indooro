## MODIFIED Requirements

### Requirement: Store-scoped catalogue writes are refused while legacy documents exist

While the product index holds at least one document without `storeCode`, every write that creates or replaces store-scoped product documents SHALL be refused with HTTP 409 and the text "Legacy products without storeCode still exist (N). Run the catalog migration (docs/pilot-readiness/operations/CATALOG_MIGRATION.md) before writing store-scoped products." before any document is written. This applies to the single upsert and delete, the availability endpoint, `POST /api/admin/products/bulk`, the apply of a catalogue import session and the deprecated `POST /api/products/bulk`. The deprecated bulk endpoint SHALL check the index once per request after authorization and request-level validation, including when the stores are supplied in individual items. When the legacy documents cannot be counted, the write SHALL be refused with HTTP 500 (fail closed). Reading, previewing an import and rolling back an applied import are not blocked.

#### Scenario: Bulk import while legacy documents exist
- **GIVEN** the product index holds 153 documents without `storeCode`
- **WHEN** an admin posts a valid bulk request for a store to `POST /api/admin/products/bulk`
- **THEN** the response is HTTP 409 with the migration text and no product is written

#### Scenario: Import apply while legacy documents exist
- **GIVEN** the product index holds legacy documents and an import session in status OPEN
- **WHEN** the user applies the session
- **THEN** the response is HTTP 409, the session stays OPEN and nothing is written

#### Scenario: Count fails
- **GIVEN** the search index cannot count the legacy documents
- **WHEN** a store-scoped bulk write is requested
- **THEN** the response is HTTP 500 and nothing is written

#### Scenario: Deprecated bulk query parameter supplies the store
- **GIVEN** the product index contains a document without `storeCode`
- **WHEN** an authorized administrator submits a valid bulk request with a store query parameter
- **THEN** the endpoint responds with HTTP 409 and the catalog migration message
- **AND** no products in the request are written

#### Scenario: Deprecated bulk items supply their own stores
- **GIVEN** the product index contains a document without `storeCode`
- **WHEN** an authorized administrator submits a valid bulk request with items naming different stores and no store query parameter
- **THEN** the endpoint responds with HTTP 409 and the catalog migration message
- **AND** no products in the request are written

#### Scenario: No legacy documents remain for a deprecated bulk request
- **GIVEN** the legacy document count is zero
- **WHEN** an authorized administrator submits a valid bulk request
- **THEN** the endpoint proceeds with normal row processing and store resolution
