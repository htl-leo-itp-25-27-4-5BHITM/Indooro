## MODIFIED Requirements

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

## ADDED Requirements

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
