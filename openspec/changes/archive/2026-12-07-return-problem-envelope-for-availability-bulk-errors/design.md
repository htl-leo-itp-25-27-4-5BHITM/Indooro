## Context

`ApiProblems` builds error bodies; `ApiWebApplicationExceptionMapper` maps every `WebApplicationException`, including `ApiException` (with a `code`) and `CatalogBulkWriteException` (unwrapped bulk result), and records 5xx in `ErrorLogService`. EP-123 (PR #521) applies this to `AdminProductResource.bulkImport` and the index routes. This change applies the same pattern to the one remaining resource. Verified 2026-12-07 on `2f3583c9`: the resource has five hand-built bodies (four 400, one 503); `AdminProductAvailabilityResourceTest` already has 503 tests (`openSearchDownAnswers503WithUnknownRows`, `lookupFailureAnswers503`) and `requestLimitsAndMissingStoreAreRefused` (asserts `error` contains "500").

## Goals / Non-goals

- Goals: every error of `POST /api/admin/products/availability` is the envelope; the retry-friendly rows stay; the contract says what the backend does.
- Non-goals: UI use of the envelope, new error codes, `MobileOfflinePackageResource`, changes to success bodies.

## Decisions

**D1. Throw `CatalogBulkWriteException(result, exception)`, as EP-123 does.** The mapper owns logging, `correlationId` and `application/problem+json`. The `IOException` becomes the cause, so the log row keeps the stack. Alternative: build `CatalogBulkError` by hand: duplicates the mapper. Rejected.

**D2. Throw `ApiException` for the 400s.** Missing store uses the existing `STORE_REQUIRED` (same as `AdminProductResource.bulkImport`); the other three use `BAD_REQUEST`. No new code (codes are append-only and the admin UI maps them). Alternative: `errorResponse(...)` helper as in `AdminProductResource`: needs `UriInfo`, `Request`, `HttpHeaders` injected; the throw is shorter and gives the same body.

**D3. Contract effect.** 503 schema `CatalogBulkResult` becomes `CatalogBulkError` (`allOf` `ApiErrorResponse` + `CatalogBulkResult`): members are added, none removed. The 400 body already is `ApiErrorResponse` in the document, so the backend now matches it; the `code` enum already contains `STORE_REQUIRED` and `BAD_REQUEST`. oasdiff is expected to report no breaking finding. This is an expectation; task 3.4 measures it, and a finding goes into one new `# @accepted` block (rule R3), never into an existing one.

**D4. Idempotency.** This route has no idempotency cache; the throw does not change retry behaviour. The description "retry is safe" stays true.

## Data shapes

503 (JSON, `application/problem+json` on request): `status`, `error` (generic 5xx text), `method`, `path`, `timestamp`, `correlationId`, `type`, `title` "Dienst nicht erreichbar", `detail`, `instance`, `code` `SERVICE_UNAVAILABLE`, plus `message`, `count`, `saved`, `failed`, `unknown`, `rows[]` unchanged. 400: the envelope with `code` `STORE_REQUIRED` or `BAD_REQUEST` and the old text in `error` and `detail`. The old body `{"error": "..."}` is a subset of the new one, so a client that reads `error` keeps working.

## Error cases

- Failed rows (validation) and the OpenSearch failure in one request: rows keep their `failed` status in the 503 body.
- `ErrorLogService.record` failing: swallowed by the mapper, answer unchanged.
- Access denied (`requireStoreAccess`): unchanged, already thrown.

## Risks

Low. A script that parsed the 503 body as `CatalogBulkResult` still finds all members. Wrong order of merges: if EP-123 is not merged, the `info.version` and generated-type edits conflict; hence `depends_on EP-123`.

## Migration

None.

## Open questions for the team

1. `MobileOfflinePackageResource.unavailable` (line 148-157) is the last hand-built `ApiErrorResponse` and lacks `code`, `type`, `title`, `correlationId`. Fixing it needs the mapper to keep the `Retry-After` header (for example a header field on `ApiException`). Should this become its own change (EP-41 is merged; the iOS client reads the offline package)? Not decided here.
