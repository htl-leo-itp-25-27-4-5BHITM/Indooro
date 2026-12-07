## ADDED Requirements

### Requirement: Admin bulk import answers a transport failure with the error envelope
`POST /api/admin/products/bulk` SHALL answer an outcome whose transport failed with status 503 and a body that contains all members of `ApiErrorResponse` (`status`, `error`, `method`, `path`, `timestamp`, `correlationId`, `type`, `title`, `detail`, `instance`, `code` `SERVICE_UNAVAILABLE`) and, unchanged, all members of `CatalogBulkResult` (`message`, `count`, `saved`, `failed`, `unknown`, `rows`), as the schema `CatalogBulkError` describes. The answer SHALL NOT be stored for replay of an `Idempotency-Key`. The OpenAPI document SHALL name `CatalogBulkError` as the 503 schema of `bulkImportAdminProducts`.

#### Scenario: Transport failure during a bulk import
- **GIVEN** an admin with write rights and OpenSearch failing with an `IOException` while the two products are indexed
- **WHEN** the client calls `POST /api/admin/products/bulk?storeCode=<code>` with two products
- **THEN** the response status is 503, `code` is `SERVICE_UNAVAILABLE`, `correlationId` is a non-empty string, `unknown` is 2 and `rows[0].status` is `unknown`

#### Scenario: Retry with the same idempotency key after a transport failure
- **GIVEN** a request with an `Idempotency-Key` that ended with the 503 above
- **WHEN** the client sends the same request with the same key and OpenSearch works
- **THEN** the response status is 200, the header `Idempotent-Replay` is absent and the products are written

#### Scenario: Problem media type on request
- **GIVEN** the transport failure above
- **WHEN** the request lists `application/problem+json` in `Accept`
- **THEN** the response `Content-Type` is `application/problem+json` and the body members are the same

### Requirement: Search index maintenance answers an unreachable OpenSearch with CATALOG_UNAVAILABLE
`POST /api/admin/index/reindex` and `POST /api/admin/index/activate` SHALL answer an `IOException` of the OpenSearch client with status 503 and `code` `CATALOG_UNAVAILABLE`, like the other operations of the index maintenance routes. The body SHALL NOT contain the exception message or a stack text. A document count mismatch after the copy SHALL keep answering 500. The OpenAPI document SHALL list a `503` response for both operations.

#### Scenario: Reindex while OpenSearch is down
- **GIVEN** an admin and an OpenSearch client that throws `IOException("connect to opensearch:9200 timed out")` on reindex
- **WHEN** the client calls `POST /api/admin/index/reindex`
- **THEN** the response status is 503, `code` is `CATALOG_UNAVAILABLE` and the body does not contain `timed out`

#### Scenario: Activate while OpenSearch is down
- **GIVEN** an admin and an OpenSearch client that throws `IOException` on `activateIndex("products_v1", false)`
- **WHEN** the client calls `POST /api/admin/index/activate?index=products_v1`
- **THEN** the response status is 503, `code` is `CATALOG_UNAVAILABLE` and the body does not contain the exception message

#### Scenario: Count mismatch after the copy
- **GIVEN** a reindex that copies documents but ends with different counts in source and target
- **WHEN** the client calls `POST /api/admin/index/reindex`
- **THEN** the response status is 500 and the body is the error envelope with `code` `INTERNAL_ERROR`
