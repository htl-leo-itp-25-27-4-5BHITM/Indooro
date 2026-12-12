# shared-api Specification

## Purpose
Defines the shared HTTP contract between the backend, the iOS client, the admin UI, and the customer web page: the OpenAPI document `openapi.yaml`, route groups and access classes, JSON conventions, error and pagination envelopes, tolerant-reader evolution rules, and the synchronous-only event model.
## Requirements
### Requirement: Shared HTTP contract is documented as OpenAPI
The project SHALL maintain `openspec/specs/shared-api/openapi.yaml` as an OpenAPI 3.1 document that lists every HTTP route implemented under `backend/indooro_server/src/main/java/at/htl/resource`, with parameters, request bodies, response schemas, error responses, and an access class per operation. A change that adds, removes, or alters a route or a DTO field SHALL update the document in the same change. `openapi.yaml` is hand-written and the authoritative file; `api/openapi/indooro-mobile.yaml`, `admin-ui/src/api/generated/schema.d.ts` and the `types/api.d.ts` files under `backend/indooro_server/src/main/resources/META-INF/resources/` are generated from it and SHALL NOT be edited by hand.

> **Status 2026-12-12 — PARTLY MET:** the document lists all 129 operations at version `2026.12.07.1` and the operation set equals the backend's runtime document (`scripts/contract/check-parity.mjs`). The access class is not checked by CI (the parity check ignores `x-*` keys, `security` and response codes) and has drifted: `listAdminProducts`, `upsertAdminProduct` and `deleteAdminProduct` say `role:admin`, but `AdminProductResource` allows `admin`, `region-manager`, `store-manager`, `store-editor` (list also `store-viewer`); `getAdminProduct` omits `store-editor` and `store-viewer`, `bulkImportAdminProducts` omits `store-editor`; `adminHealth` says `authenticated`, but `AdminResource` requires `admin`. 26 known parity differences are listed in `scripts/contract/parity-known-diffs.json`. Tracked: none.

#### Scenario: A DTO field is added
- **GIVEN** a change adds `openingHours` to `MobileStoreSummary`
- **WHEN** the change is implemented
- **THEN** `openapi.yaml` lists `openingHours` in the `MobileStoreSummary` schema

#### Scenario: The contract is reviewed
- **GIVEN** a reviewer wants to know which routes the iOS client may call anonymously
- **WHEN** the reviewer reads `openapi.yaml`
- **THEN** every operation carries the extension `x-indooro-access` with one of `public`, `authenticated`, `role:admin`, `role:admin|region-manager`, or `role:admin|region-manager|store-manager`

### Requirement: Routes are grouped by consumer and access class
The shared contract SHALL classify routes as follows: `mobile` routes under `/api/mobile/**` are public and consumed by the iOS client; `catalog` read routes `GET /api/products`, `GET /api/products/search`, `GET /api/products/{id}`, `GET /api/categories`, and `GET /api/categories/{categoryCode}` are public and consumed by the iOS client, the admin UI, and the customer web page; `legacy-layout` routes under `/api/layout/**` are consumed by the iOS fallback, the customer web page, and the legacy editor mode; `admin` routes under `/api/admin/**`, `/api/regions/**`, `/api/stores/**`, and `/api/beacons/**` are consumed only by the admin UI and API tests; `utility` routes `/api/convert/pdf-to-json` and `/api/export/pdf` are not consumed by any shipped client.

#### Scenario: A new iOS feature needs data
- **GIVEN** the iOS client needs store opening hours
- **WHEN** the route is designed
- **THEN** it is placed under `/api/mobile/**` and classified as public

#### Scenario: A utility route is considered for a client
- **GIVEN** a proposal wants the admin UI to call `/api/convert/pdf-to-json`
- **WHEN** the proposal is reviewed
- **THEN** it must first make the route admin-only as required by `protect-legacy-write-endpoints`

### Requirement: JSON payloads follow shared conventions
Request and response bodies SHALL be `application/json` except the PDF upload (`multipart/form-data`, part `file`) and the PDF export (`application/pdf`). Field names SHALL be camelCase. Entity identifiers from PostgreSQL SHALL be UUID strings; product identifiers and category codes SHALL be integers. Timestamps SHALL be ISO-8601 instants in UTC and MAY contain fractional seconds. Beacon UUIDs in responses SHALL be 32 lowercase hexadecimal characters without hyphens, and beacon identity keys SHALL be `<uuid>` or `<uuid>:<major>:<minor>`. Product layout codes SHALL be strings; the documented store format is `<categoryCode>/<meter>/<level>/<position>`, for example `310/1/1/1`. Layout element `id` SHALL be a positive integer (at most 9007199254740991) in published/mobile layouts and MAY be a short string only in draft documents; `meter` SHALL be an integer or null; `category` SHALL be a string or null.

#### Scenario: A client decodes a timestamp
- **GIVEN** a response field `createdAt` with value `2026-09-17T12:00:00.123456Z`
- **WHEN** a client decodes it
- **THEN** the client accepts fractional seconds

#### Scenario: A beacon is returned
- **GIVEN** a beacon created with UUID `FDA50693-A4E2-4FB1-AFCF-C6EB07647825`, major 1, and minor 2
- **WHEN** it is returned by `/api/beacons/{beaconId}`
- **THEN** `uuid` is `fda50693a4e24fb1afcfc6eb07647825` and `identityKey` is `fda50693a4e24fb1afcfc6eb07647825:1:2`

### Requirement: Mapped errors share one envelope
Errors produced by `WebApplicationException` or unexpected exceptions SHALL use the schema `ApiErrorResponse` (`status` integer, `error` string, `method` string, `path` string, `timestamp` instant). Clients SHALL read the human-readable message from `error` and SHALL decide behavior by HTTP status. Bean Validation failures SHALL return status 400 with `code` `VALIDATION_FAILED` and `violations`. Resource methods that build an error response themselves SHALL use the same envelope, so no error of the JAX-RS layer consists of only `{"error": "..."}`. The full member list and the error codes are defined in the requirements below.

#### Scenario: A client requests an unknown recipe
- **GIVEN** no published recipe with the requested id
- **WHEN** the client calls `GET /api/mobile/recipes/{recipeId}`
- **THEN** the response status is 404 and the body contains `"error":"Rezept nicht gefunden."`

#### Scenario: A client sends an invalid dismissal
- **GIVEN** a dismissal body without `checkedProductId`
- **WHEN** the client calls `POST /api/mobile/upsell/dismiss`
- **THEN** the response status is 400

### Requirement: Paged lists share one envelope
Paged list routes SHALL use `PageResponse` with `content` (array), `page` (zero-based integer), `size` (integer), and `totalElements` (integer). `GET /api/stores`, `GET /api/admin/recipes`, `GET /api/mobile/recipes`, and `GET /api/mobile/recipes/search` SHALL be paged; admin page sizes SHALL be capped at 100 and mobile recipe page sizes at 50. Other list routes SHALL return plain JSON arrays or documented wrapper objects.

#### Scenario: A client requests too many recipes
- **GIVEN** a mobile client requests `size=500`
- **WHEN** `GET /api/mobile/recipes` is answered
- **THEN** the response `size` is 50

#### Scenario: A client reads a store page
- **GIVEN** 30 visible stores
- **WHEN** an admin requests `GET /api/stores?page=1&size=20`
- **THEN** the response contains 10 items in `content` and `totalElements` is 30

### Requirement: Clients read tolerantly and the backend evolves additively
Clients SHALL ignore unknown response fields. The backend SHALL NOT remove, rename, or change the type of a response field consumed by a shipped client without a change that updates the consuming client in the same release or introduces a new route version.

#### Scenario: The backend adds a field
- **GIVEN** the backend adds `openingHours` to `MobileStoreSummary`
- **WHEN** an older iOS build decodes the response
- **THEN** decoding succeeds and the field is ignored

#### Scenario: A field rename is proposed
- **GIVEN** a proposal renames `layoutCode` to `shelfCode`
- **WHEN** the proposal is reviewed
- **THEN** it keeps `layoutCode` or adds a versioned route, because the iOS client depends on it

### Requirement: Client events are synchronous HTTP calls
The system SHALL NOT use message brokers or asynchronous API channels between clients and backend. Client telemetry for upsell prompts SHALL be sent as `POST /api/mobile/upsell/events` and answered with 202 Accepted after the event has been stored.

#### Scenario: A prompt is shown
- **GIVEN** the iOS client shows an upsell prompt
- **WHEN** it reports the impression
- **THEN** it sends `POST /api/mobile/upsell/events` with `eventType` and receives 202

#### Scenario: An AsyncAPI document is requested
- **GIVEN** a stakeholder asks for AsyncAPI documentation
- **WHEN** the request is evaluated
- **THEN** the answer is that no asynchronous channels exist and OpenAPI covers the full contract

### Requirement: Create endpoints return 201 Created with Location
Every backend `POST` endpoint that creates a single resource SHALL answer `201 Created` with a `Location` header that points to a readable `GET` endpoint of the new resource and SHALL NOT return the entity body. Upsert `POST` endpoints SHALL answer `201 Created` when they create and `204 No Content` when they update, both with the `Location` header. Action endpoints (bulk, index, export, import, assign, release, activate, mobile) keep their documented responses.

#### Scenario: Admin creates a store
- **WHEN** an authorized admin sends `POST /api/stores` with a valid body
- **THEN** the response status is `201`
- **AND** the `Location` header points to `/api/stores/{id}` of the new store
- **AND** the response body is empty
- **AND** a `GET` on the `Location` URI with the same token returns the new store

#### Scenario: Upsert updates an existing category
- **WHEN** a client sends the category upsert `POST` for an id that already exists
- **THEN** the response status is `204`
- **AND** the `Location` header points to the category

#### Scenario: Action endpoint is unchanged
- **WHEN** a client sends `POST /api/beacons/{id}/assign`
- **THEN** the response keeps its documented status and body

### Requirement: Clients follow the Location header
Every first-party client that creates resources SHALL read the new resource through the `Location` header or by re-fetching, and the admin web client SHALL also accept a create response with a JSON body during rollout.

#### Scenario: Admin web creates a beacon
- **WHEN** the admin web creates a beacon and the server answers `201` with `Location`
- **THEN** the client fetches the `Location` URI and shows the new beacon without a page reload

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

### Requirement: Generated and reviewed contracts stay in parity
The build SHALL export the backend's generated OpenAPI document and SHALL fail when its paths, operations, parameters, request bodies, or response schemas differ from `openspec/specs/shared-api/openapi.yaml` after normalization. Every operation in the generated document SHALL have an operation id equal to the one in the reviewed contract.

> **Status 2026-12-12 — PARTLY MET:** `check-parity.mjs` compares the operation set, operation ids, first tag, parameters, request body presence and content types, and schema property names and required lists, with 26 documented exceptions in `scripts/contract/parity-known-diffs.json`. It ignores `x-*` keys, descriptions, examples and response codes, so response schemas by status code are not compared. Tracked: none.

#### Scenario: A DTO field is renamed only in Java
- **GIVEN** a developer renames `storeCode` to `code` in `MobileStoreSummary` without updating the reviewed contract
- **WHEN** the contract job runs
- **THEN** the job fails and reports the schema difference

#### Scenario: A new endpoint is documented
- **GIVEN** a change adds an endpoint in Java and the same operation to the reviewed contract
- **WHEN** the contract job runs
- **THEN** the parity check passes

### Requirement: Breaking contract changes require a new API version
The build SHALL detect breaking changes between the reviewed contract on the target branch and the proposed contract, and SHALL reject them unless the affected operations are added under a new version prefix while the previous version remains available.

#### Scenario: A required request field is added to a v1 operation
- **GIVEN** `POST /api/v1/mobile/upsell/plan` gains a new required field
- **WHEN** the breaking-change check runs
- **THEN** the check fails

#### Scenario: A v2 operation is introduced
- **GIVEN** the new behavior is added as `POST /api/v2/mobile/upsell/plan` and v1 is unchanged
- **WHEN** the breaking-change check runs
- **THEN** the check passes

### Requirement: Routes are available under a version prefix
The backend SHALL serve every route under `/api/v1/…` with the same behavior and permissions as the corresponding unversioned `/api/…` route, SHALL add the header `Indooro-Api-Version` to API responses, and SHALL keep unversioned routes as v1 aliases until a change removes them.

#### Scenario: A client calls the versioned route
- **GIVEN** active stores exist
- **WHEN** a client calls `GET /api/v1/mobile/stores`
- **THEN** the response equals `GET /api/mobile/stores` and carries `Indooro-Api-Version: 1`

#### Scenario: An anonymous client calls a versioned admin route
- **GIVEN** no session or token
- **WHEN** the client calls `GET /api/v1/stores`
- **THEN** the backend rejects the request exactly like `GET /api/stores`

### Requirement: Deprecated operations are signalled
The backend SHALL mark deprecated operations in the contract and SHALL return `Deprecation`, `Sunset`, and `Link` (successor) headers for `POST /api/mobile/upsell/suggestions`, `POST /api/products`, `POST /api/products/bulk`, and `POST /api/layout/current`. A deprecated operation SHALL remain available for at least six months after the first release that signals it.

#### Scenario: A client uses the legacy bulk import
- **GIVEN** an admin tool calls `POST /api/products/bulk`
- **WHEN** the response is returned
- **THEN** it includes `Deprecation`, a `Sunset` date at least six months ahead, and a `Link` to the admin product route

#### Scenario: The sunset date has not passed
- **GIVEN** a deprecated operation within its sunset period
- **WHEN** it is called
- **THEN** it still behaves as documented

### Requirement: All API errors use the shared error envelope
Every error response of `/api/**`, including catalog, legacy layout, maintenance, and PDF utility routes, SHALL use `ApiErrorResponse` with content type `application/json`; Bean Validation failures MAY keep the Quarkus violation report.

#### Scenario: A product search without query is sent
- **GIVEN** a client calls `GET /api/products/search` without `q`
- **WHEN** the error is returned
- **THEN** the body is an `ApiErrorResponse` with status 400

#### Scenario: A PDF upload without file is sent
- **GIVEN** a client posts an empty multipart body to `/api/convert/pdf-to-json`
- **WHEN** the error is returned
- **THEN** the body is an `ApiErrorResponse` with status 400 and content type `application/json`

### Requirement: Client types are generated from the contract
The filtered iOS contract `api/openapi/indooro-mobile.yaml` SHALL be generated from the reviewed contract by `scripts/export-mobile-openapi.mjs` (operations whose `x-indooro-consumers` include `ios`; 20 at version `2026.12.07.1`) and SHALL be the input for the Swift wire types generated with `swift-openapi-generator`, and the Admin UI SHALL type-check its API usage against TypeScript declarations generated from the reviewed contract. Generated files SHALL be reproducible and checked in CI.

#### Scenario: The contract changes a schema
- **GIVEN** a change adds `openingHours` to `MobileStoreSummary`
- **WHEN** the generators run
- **THEN** the Swift type and the TypeScript declaration contain `openingHours` and the CI up-to-date check passes only if the regenerated files are committed

#### Scenario: Admin code reads a missing field
- **GIVEN** `app.js` reads `layout.active` from `LayoutVersionSummary`
- **WHEN** `npm run admin:typecheck` runs
- **THEN** the type check reports that `active` does not exist

### Requirement: Contract tests validate real and mocked responses
The httpYac suites SHALL validate response bodies against the contract schemas, and the Admin UI smoke mocks SHALL be validated against the same schemas.

#### Scenario: The deployed API returns an undocumented shape
- **GIVEN** the LeoCloud backend returns `stores.items` instead of `stores.content`
- **WHEN** `npm run api:test` runs
- **THEN** the schema validation step fails

#### Scenario: A mock is outdated
- **GIVEN** a smoke mock lacks a required field
- **WHEN** `npm run admin:test` runs
- **THEN** the mock validation fails

### Requirement: Rebuild-owned HTTP changes preserve reviewed consumers
Every rebuild-owned new or modified operation SHALL have a reviewed OpenAPI definition, access class, consumer list, request and response examples, and contract verification before its frontend route cuts over. Existing iOS and customer consumers SHALL remain compatible unless a separate versioned change specifies their migration.

#### Scenario: A rebuilt page needs a new operation
- **WHEN** implementation adds or changes an admin HTTP operation
- **THEN** `openspec/specs/shared-api/openapi.yaml`, resource behavior, tests, and the admin client agree on its path, method, auth, payload, and error response before the route is released

#### Scenario: Public layout response is affected
- **WHEN** editor publication changes persisted layout data
- **THEN** the anonymous current-layout response retains fields required by existing mobile and customer consumers and the compatibility fixture passes

### Requirement: Error bodies are problem details with the existing envelope members
Every error response produced inside the JAX-RS layer of the backend (by `WebApplicationException`, unexpected exceptions, Bean Validation failures, the mobile rate limiter and resource methods that build an error response themselves) SHALL be a JSON object that validates against the schema `ApiErrorResponse` of `openspec/specs/shared-api/openapi.yaml`. The object SHALL contain the existing members `status`, `error`, `method`, `path`, `timestamp` (and `correlationId` for 5xx) and the RFC 9457 members `type` (`about:blank`), `title`, `detail` and `instance`, where `detail` equals `error` and `instance` equals `path`. Members without a value SHALL be omitted. No error response of these sources SHALL consist of only `{"error": "..."}`.

#### Scenario: Catalog write rejected for a missing store
- **GIVEN** an authenticated admin
- **WHEN** the client calls `POST /api/admin/products/bulk` without `storeId` and `storeCode`
- **THEN** the status is 400 and the body contains `status` 400, `error` and `detail` with the text "Markt fehlt: storeId oder storeCode angeben.", `method`, `path`, `instance`, `timestamp`, `title` and `code` `STORE_REQUIRED`

#### Scenario: Existing readers keep working
- **GIVEN** a client that reads only `error` and the HTTP status
- **WHEN** any error of the sources above occurs
- **THEN** `error` holds the same human-readable text as before this change

#### Scenario: Unexpected exception
- **GIVEN** a resource method throws `IllegalStateException("secret internal detail")`
- **WHEN** the client calls it
- **THEN** the status is 500, `detail` and `error` are "Interner Serverfehler", `correlationId` is a UUID and the body does not contain the exception text

### Requirement: Errors carry a stable machine code
Every error body SHALL contain `code`, a stable upper-snake-case identifier. The code SHALL default from the HTTP status (`BAD_REQUEST`, `UNAUTHORIZED`, `FORBIDDEN`, `NOT_FOUND`, `METHOD_NOT_ALLOWED`, `CONFLICT`, `PAYLOAD_TOO_LARGE`, `UNSUPPORTED_MEDIA_TYPE`, `RATE_LIMITED`, `SERVICE_UNAVAILABLE`, `CLIENT_ERROR`, `INTERNAL_ERROR`) and SHALL be one of the specific codes `VALIDATION_FAILED`, `DUPLICATE`, `CATALOG_UNAVAILABLE`, `STORE_REQUIRED` where those situations occur. The contract SHALL list all codes as an enumeration. A code SHALL NOT be renamed or reused for a different meaning.

#### Scenario: Unique violation
- **GIVEN** a write that violates a unique constraint (SQLState 23505)
- **WHEN** the backend maps the exception
- **THEN** the status is 409 and `code` is `DUPLICATE`

#### Scenario: Unknown entity
- **WHEN** the client calls `GET /api/mobile/recipes/{recipeId}` for a recipe that does not exist
- **THEN** the status is 404 and `code` is `NOT_FOUND`

#### Scenario: Code list is complete
- **WHEN** the backend test enumerates `ApiErrorCode`
- **THEN** every value appears in the `code` enumeration of `ApiErrorResponse` in `openapi.yaml` and vice versa

### Requirement: Bean Validation failures list their violations
A Bean Validation failure (`ConstraintViolationException`) SHALL be answered with status 400, `code` `VALIDATION_FAILED`, and `violations`, an array of objects with `field` (the property name without method or parameter prefix) and `message`, sorted by `field` and then `message` and limited to 100 entries. The schema `ViolationReport` SHALL be removed from the contract because `ApiErrorResponse` with `violations` replaces it.

#### Scenario: Invalid region request
- **GIVEN** an authenticated admin
- **WHEN** the client calls `POST /api/regions` with an empty name
- **THEN** the status is 400, `code` is `VALIDATION_FAILED` and `violations` contains an entry with `field` "name"

#### Scenario: Deterministic order
- **GIVEN** a request that violates the constraints of three fields
- **WHEN** the response is read twice
- **THEN** `violations` has the same order both times

#### Scenario: Too many violations
- **GIVEN** a request with 150 violating list items
- **WHEN** the backend answers
- **THEN** `violations` has 100 entries and `detail` states that the list was cut

### Requirement: Problem media type is offered by content negotiation
The backend SHALL answer errors with `Content-Type: application/problem+json` when the request `Accept` header lists `application/problem+json`, and with `application/json` otherwise. The body SHALL be identical in both cases.

#### Scenario: Client asks for problem details
- **WHEN** a client sends `Accept: application/problem+json` to a request that fails with 404
- **THEN** the response `Content-Type` is `application/problem+json` and the body is the same object as with `application/json`

#### Scenario: Client sends no Accept header
- **WHEN** a client sends no `Accept` header to a request that fails with 404
- **THEN** the response `Content-Type` is `application/json`

### Requirement: Rate limiting uses the same error builder
The mobile rate limiter SHALL answer status 429 with `Retry-After` and an error body built by the same factory as the exception mappers, with `code` `RATE_LIMITED`. The contract SHALL document 429 with the `Retry-After` header on `POST /api/mobile/upsell/suggestions`, `/plan`, `/events` and `/dismiss`.

#### Scenario: Limit exceeded
- **GIVEN** a client that has used up its upsell request budget
- **WHEN** it sends another `POST /api/mobile/upsell/plan`
- **THEN** the status is 429, the header `Retry-After` is a positive integer, `code` is `RATE_LIMITED` and `title` is "Zu viele Anfragen"

### Requirement: Error bodies are covered by contract tests
The repository SHALL contain one golden error body per case (`bad-request`, `not-found`, `conflict-duplicate`, `validation-failed`, `rate-limited`, `server-error`, `catalog-bulk`) under `scripts/contract/fixtures/error-envelope/`. A Node test SHALL validate each against the reviewed contract schema, and a backend test SHALL compare live error bodies of the same cases with the fixtures by member names, `status`, `code`, `type` and `title`. A change to the error record that is not reflected in the contract and the fixtures SHALL fail one of the two tests.

#### Scenario: Member added to the record only
- **GIVEN** a developer adds a member to `ErrorLogDtos.ApiErrorResponse` without changing the contract and fixtures
- **WHEN** the backend contract test runs
- **THEN** it fails and names the unexpected member

#### Scenario: Fixture drifts from the schema
- **GIVEN** a fixture with an unknown `code`
- **WHEN** `npm run contract:test` runs
- **THEN** the test fails for that fixture

### Requirement: The admin UI shows German texts by error code
The admin UI API client SHALL expose `code` and `correlationId` on `ApiClientError`. When the code is present in the German message table it SHALL show that text instead of the backend text; for unknown codes it SHALL keep the existing behaviour (status-based fixed text for 401, 403, 404 and 5xx; the backend `detail` or `error` for other 4xx). A 5xx text SHALL end with the reference "(Referenz: <correlationId>)" when a correlation id is present. Field errors SHALL still be read from `violations`.

#### Scenario: Known code
- **GIVEN** a 409 response with `code` `DUPLICATE`
- **WHEN** the client creates the error
- **THEN** `kind` is `conflict` and the message is the German text of the table for `DUPLICATE`

#### Scenario: Server error with reference
- **GIVEN** a 500 response with a `correlationId`
- **WHEN** the client creates the error
- **THEN** the message contains "Serverfehler" and "Referenz: " followed by the id, and does not contain backend text

#### Scenario: Older backend without code
- **GIVEN** a 400 response with only `{"error": "Eingaben ungültig"}`
- **WHEN** the client creates the error
- **THEN** the message is "Eingaben ungültig" as before

