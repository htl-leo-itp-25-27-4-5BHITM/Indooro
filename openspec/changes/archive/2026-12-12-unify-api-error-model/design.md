## Context

Verified state of the code (branch base `origin/eng/integration`):

- `ApiWebApplicationExceptionMapper` (`ExceptionMapper<WebApplicationException>`, `@Priority(USER)`) and `ApiThrowableExceptionMapper` (`ExceptionMapper<Throwable>`, `USER + 1`) both call `ErrorLogService.record(...)` and return `ErrorLogDtos.ApiErrorResponse` as `application/json`. 5xx bodies carry the fixed text `ErrorLogService.SERVER_ERROR_MESSAGE` ("Interner Serverfehler") and a random `correlationId`; unique violations (SQLState 23505) become 409 with `UNIQUE_VIOLATION_MESSAGE`. `CatalogBulkWriteException` is wrapped in `CatalogBulkError` with `@JsonUnwrapped`.
- `MobileRateLimitFilter.filter` returns 429 with `Retry-After` and an `ApiErrorResponse` built inline.
- `AdminProductResource.errorResponse` returns `Map.of("error", message)` (used for missing store, unknown store, parse errors, `CONFLICT`).
- Bean Validation: `quarkus-hibernate-validator` with `quarkus-resteasy-reactive-jackson` (Quarkus 3.6.0, `backend/indooro_server/pom.xml`). No project mapper exists for `jakarta.validation.ValidationException`; the framework default produces `{title, status, violations}`.
- Test infrastructure: `ErrorPolicyProbeResource` (test-only `/api/test-error-probe/status/{code}` and `/boom`) and `ErrorPolicyResourceTest` (mocks `ErrorLogService`).
- Contract tooling: `openspec/specs/shared-api/openapi.yaml` is reviewed by hand; `npm run contract:types` writes three TypeScript files; `npm run contract:mobile` writes `api/openapi/indooro-mobile.yaml`; `api-tests/httpyac/support/contract.mjs` already validates a body against a documented response with ajv.
- Admin UI: `createApiClient` in `admin-ui/src/api/client.ts` accepts `application/json` and any `+json`, reads text from `error`, `message`, `detail`, `title` (in that order) and field errors from `errors` and `violations`.

## Goals / Non-Goals

**Goals**

- Every JAX-RS-produced error body validates against one schema and carries a stable `code`.
- Clients can show German text from `code` without parsing backend sentences, and support can find the log line from the reference id.
- Zero required client changes: all current readers keep working.
- The shape is enforced by a test that fails when a mapper drifts from the contract.

**Non-Goals**

- Quarkus path-permission 401/403 (`quarkus.http.auth.permission.*`, answered before JAX-RS), static-resource 404s and proxy errors. The contract keeps documenting `Unauthorized` without a body.
- Swift client changes, a global translation of backend texts, `/api/v2`.
- Deciding what `error` text each of the roughly 80 throw sites says.

## Decisions

### 1. Additive superset of RFC 9457, not a replacement

Alternatives: (a) switch to pure RFC 9457 and drop `error`, `path`, `method`, `timestamp`: breaks `APIError` (iOS reads `error`/`message`), `catalogImportRunner.errorText`, legacy admin and customer pages, httpYac suites; needs `/api/v2`. (b) keep the envelope unchanged and only add `code`: leaves validation bodies and the RFC vocabulary out. (c) chosen: keep every existing field, add RFC members.

Wire shape (fields in bold are new):

```json
{
  "status": 400,
  "error": "Region: Name ist erforderlich.",
  "method": "POST",
  "path": "/api/regions",
  "timestamp": "2026-12-05T10:00:00Z",
  "correlationId": "uuid, 5xx only",
  "type": "about:blank",
  "title": "Ungültige Anfrage",
  "detail": "Region: Name ist erforderlich.",
  "instance": "/api/regions",
  "code": "VALIDATION_FAILED",
  "violations": [{ "field": "name", "message": "darf nicht leer sein" }]
}
```

Rules: `detail` equals `error`; `instance` equals `path`; `type` is always `about:blank` in this change (the RFC default, meaning "the status code is the type"; `code` carries the specific kind); `title` is a fixed German phrase per status class from one table in `ApiProblems` (400 "Ungültige Anfrage", 401 "Nicht angemeldet", 403 "Keine Berechtigung", 404 "Nicht gefunden", 409 "Konflikt", 413/415 "Anfrage nicht verarbeitbar", 429 "Zu viele Anfragen", 503 "Dienst nicht erreichbar", other 5xx "Interner Serverfehler"; any other status "Anfrage fehlgeschlagen"); `violations` is present only for `VALIDATION_FAILED` and sorted by `field` then `message` for stable output. `@JsonInclude(NON_NULL)` stays, so absent members are omitted. 5xx rules of `harden-platform-security-baseline` stay: generic text, correlation id, no internal detail.

### 2. One factory, no mapper-local construction

`ApiProblems.build(int status, String code, String detail, String method, String path, String correlationId, List<Violation> violations)` returns the record. The two mappers, `MobileRateLimitFilter`, `AdminProductResource.errorResponse` and the new `ApiViolationExceptionMapper` call it. `ErrorLogDtos.ApiErrorResponse` gains the five fields; the 5-argument and 6-argument constructors stay so existing code and tests compile. Alternative: make the factory a CDI bean. Rejected: it is pure, a static helper is easier to unit test and usable from the filter.

### 3. Error codes

`ApiErrorCode` is a Java enum, name = wire value, upper snake case (same style as the readiness codes such as `SHELF_UNREACHABLE`). Status-derived defaults: 400 `BAD_REQUEST`, 401 `UNAUTHORIZED`, 403 `FORBIDDEN`, 404 `NOT_FOUND`, 405 `METHOD_NOT_ALLOWED`, 409 `CONFLICT`, 413 `PAYLOAD_TOO_LARGE`, 415 `UNSUPPORTED_MEDIA_TYPE`, 429 `RATE_LIMITED`, 503 `SERVICE_UNAVAILABLE`, other 4xx `CLIENT_ERROR`, other 5xx `INTERNAL_ERROR`. Specific codes: `VALIDATION_FAILED` (Bean Validation), `DUPLICATE` (unique violation, 409), `CATALOG_UNAVAILABLE` (the 503 and 500 "Produktkatalog nicht erreichbar" cases in `RecipeService` and `UpsellSuggestionService` and OpenSearch-down answers of `AdminResource`), `STORE_REQUIRED` (`CatalogStoreResolver.MISSING_STORE`, 400). A resource that needs a specific code throws `ApiException extends WebApplicationException` (constructor `(ApiErrorCode, String message, Response.Status)`); the mapper reads the code from it. Codes are append-only; renaming one is breaking. Other throw sites keep `WebApplicationException` and get the status default.

Alternative: one code per message. Rejected: roughly 80 sites, churn in many lanes, and the codes would be consumed by nobody.

### 4. Media type by `Accept`

RFC 9457 requires `application/problem+json`. The mapper (and filter) answers `application/problem+json` when the request `Accept` header contains `application/problem+json` (exact media type, parameters ignored), otherwise `application/json`. Body identical. Alternatives: always problem+json (iOS `PilotHTTP` and customer page content-type handling was not verified in this planning pass; risk of silent decode failure), never (not RFC-conformant). Open question 1 asks the team whether to flip the default later.

### 5. Bean Validation mapper

`ApiViolationExceptionMapper implements ExceptionMapper<jakarta.validation.ValidationException>` with `@Priority(Priorities.USER)`. For `ConstraintViolationException` it maps each violation to `{field, message}`: `field` is the last path node name of `getPropertyPath()` with method and parameter nodes stripped (`createRegion.request.name` becomes `name`), `message` is the validator message (framework locale, see risk 2). Status 400, `code=VALIDATION_FAILED`, `detail` "Eingaben ungültig." Other `ValidationException` (for example invalid return value, `ValidationException` outside `ConstraintViolationException`) goes to the 500 path via the Throwable mapper, matching the framework behaviour (return value violation is a server bug). The error is recorded through `ErrorLogService.record` like other 4xx so retention rules apply. Task 2.1 writes the test first to prove the project mapper wins over the framework default in Quarkus 3.6.0; if it does not, the fallback is a `@ServerExceptionMapper` method on a provider class, which the same test covers.

### 6. Contract and tests

- `openapi.yaml`: extend `ApiErrorResponse` with the new optional members and add `code` enum; remove `ViolationReport`; `ValidationFailed` references only `ApiErrorResponse`; add a reusable `RateLimited` response with the `Retry-After` header on the mobile upsell operations that return 429 today (`MobileRateLimitFilter.routeGroup` lists the paths; the task verifies which operations exist in the contract). `x-indooro-*` extensions untouched.
- Fixtures: `scripts/contract/fixtures/error-envelope/<case>.json` for `bad-request`, `not-found`, `conflict-duplicate`, `validation-failed`, `rate-limited`, `server-error`, `catalog-bulk` (bulk keeps its unwrapped result fields). `scripts/contract/error-envelope.test.mjs` validates each against `components.schemas.ApiErrorResponse` (and for bulk against `CatalogBulkError`) using the ajv setup of `api-tests/httpyac/support/contract.mjs`.
- Backend `ApiErrorEnvelopeContractTest` (`@QuarkusTest`, `ErrorLogService` mocked as in `ErrorPolicyResourceTest`) calls probe endpoints, parses the fixture of the same case and asserts: same member names, same `status`, `code`, `title`, `type`, and that volatile members (`timestamp`, `path`, `instance`, `correlationId`) have the right form. A new member added to the record without a fixture and schema change fails the member-name comparison.
- Probe endpoints for validation and rate limit are added to `ErrorPolicyProbeResource` (test sources only).

### 7. Admin UI mapping in German

`ApiClientError` gets optional `code` and `correlationId`. `errorForStatus` keeps its status branches; new order: `code` found in the `errorMessages.ts` table gives the German text; otherwise the existing behaviour. For 5xx the text becomes "Serverfehler. Bitte später erneut versuchen." plus " (Referenz: <correlationId>)" when present. Field errors from `violations` keep working as today. The table starts with `VALIDATION_FAILED`, `DUPLICATE`, `CATALOG_UNAVAILABLE`, `STORE_REQUIRED`, `RATE_LIMITED`; adding a code is one line plus one test. The backend `detail` remains the fallback for unknown 4xx codes, so older/newer servers behave sensibly. `catalogImportRunner.errorText` reads `detail` first, then `error`.

## Data shapes

`ApiErrorResponse(int status, String error, String method, String path, Instant timestamp, String correlationId, String type, String title, String detail, String instance, String code, List<Violation> violations)`; `Violation(String field, String message)`. Both `@JsonInclude(NON_NULL)`. `CatalogBulkError` still unwraps `ApiErrorResponse` and `CatalogBulkResult`; the unwrapped members must not collide (`CatalogBulkResult` field names are checked in task 1.3).

## Error cases

- A mapper failing while logging: unchanged (logging exceptions are swallowed, response unchanged).
- `Accept` header missing, `*/*`, or malformed: `application/json`.
- Violation path with no property node: the violation is reported with `field` omitted.
- More than 100 violations: the list is cut at 100 (bounded response) and `detail` says so.
- A 5xx with `violations`: never; the factory ignores violations unless the code is `VALIDATION_FAILED`.

## Risks / Trade-offs

1. Duplicated members (`error`/`detail`, `path`/`instance`) are redundant by design. The contract marks `error` and `path` as retained for compatibility; removal needs a version decision (EP-67, open question 2).
2. Validator messages come in the framework locale (English unless configured). The admin UI therefore never shows `violations[].message` blindly for known fields; it shows them as field hints as today. A German message bundle (`ValidationMessages_de.properties` or `quarkus.default-locale`) is not part of this change; open question 3.
3. A project mapper for `ValidationException` replaces the framework body. Any client that reads `violations[].field` keeps working (same name); `title` text changes from "Constraint Violation" to a German phrase. No consumer in the repo reads `title` of a violation report (`client.ts` reads it only as last fallback).
4. Generated type files change in three places; the `contract` CI job already checks freshness.
5. `AdminProductResource` is also edited by catalog-lane changes; the edit here is limited to `errorResponse` and its callers (small, mechanical).

## Migration

None. Deploy order is irrelevant: old clients ignore new members, new admin UI works against an old backend through the status fallback.

## Open questions for the team

1. Should `application/problem+json` become the default media type once iOS and the customer page are verified to accept it (separate small change)?
2. Which release removes the aliases `error` and `path` (needs an API version policy; relates to EP-67)?
3. Should validator messages be delivered in German by default (`quarkus.default-locale=de` or a message bundle)?
4. Should Quarkus path-policy 401/403 answers get a JSON body (needs a Vert.x failure handler; touches the auth lane and the Keycloak redirect for browsers)?
