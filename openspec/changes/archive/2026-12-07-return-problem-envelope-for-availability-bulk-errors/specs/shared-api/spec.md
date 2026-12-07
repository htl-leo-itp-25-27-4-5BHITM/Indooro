## ADDED Requirements

### Requirement: Product availability bulk answers its errors with the error envelope
`POST /api/admin/products/availability` SHALL answer every error with a body that contains all members of `ApiErrorResponse`. A request without `storeId` and `storeCode` SHALL be answered with status 400 and `code` `STORE_REQUIRED`; an unknown store, an empty list and a list above the limit SHALL be answered with status 400 and `code` `BAD_REQUEST`. An OpenSearch transport failure SHALL be answered with status 503, `code` `SERVICE_UNAVAILABLE` and, unchanged, all members of `CatalogBulkResult` (`message`, `count`, `saved`, `failed`, `unknown`, `rows`), as the schema `CatalogBulkError` describes. The OpenAPI document SHALL name `CatalogBulkError` as the 503 schema of `setAdminProductAvailability`.

#### Scenario: Transport failure while writing availability
- **GIVEN** an admin with write rights for the store and OpenSearch failing with an `IOException` on the write
- **WHEN** the client calls `POST /api/admin/products/availability?storeCode=<code>` with two valid items
- **THEN** the response status is 503, `code` is `SERVICE_UNAVAILABLE`, `correlationId` is a non-empty string, `unknown` is 2 and `rows[0].status` is `unknown`

#### Scenario: Problem media type on request
- **GIVEN** the transport failure above
- **WHEN** the request lists `application/problem+json` in `Accept`
- **THEN** the response `Content-Type` is `application/problem+json` and the body members are the same

#### Scenario: Missing store
- **GIVEN** an admin and a request without `storeId` and `storeCode`
- **WHEN** the client calls `POST /api/admin/products/availability` with one item
- **THEN** the response status is 400, `code` is `STORE_REQUIRED` and `error` is the text `CatalogStoreResolver.MISSING_STORE`

#### Scenario: Empty list
- **GIVEN** an admin with access to the store
- **WHEN** the client sends the body `[]`
- **THEN** the response status is 400, `code` is `BAD_REQUEST`, `path` is `/api/admin/products/availability` and `error` is `Produktliste ist erforderlich.`
