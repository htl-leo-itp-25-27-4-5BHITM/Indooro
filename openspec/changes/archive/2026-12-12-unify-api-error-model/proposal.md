## Why

The backend already answers most failures with one JSON envelope, `ErrorLogDtos.ApiErrorResponse` (`status`, `error`, `method`, `path`, `timestamp`, `correlationId` only for 5xx), produced by `ApiWebApplicationExceptionMapper` and `ApiThrowableExceptionMapper`. Verified by reading the code, three kinds of answer still deviate, and no client can decide by anything but HTTP status and a free text:

- `AdminProductResource.errorResponse(...)` (`backend/indooro_server/src/main/java/at/htl/resource/admin/AdminProductResource.java`) builds `Map.of("error", message)` itself: no `status`, `path`, `timestamp`.
- Bean Validation failures (`@Valid` on `RegionAdminResource`, `AdminRecipeTagResource`, `BeaconDtos`, `RecipeDtos`, `UpsellDtos` ...) are answered by the Quarkus default `{title, status, violations[{field,message}]}`, which the reviewed contract calls `ViolationReport` (`openspec/specs/shared-api/openapi.yaml`, `ValidationFailed` is `oneOf` of two schemas). There is no backend test for it (`grep -rn violations backend/indooro_server/src/test` is empty).
- `MobileRateLimitFilter` builds `ApiErrorResponse` by hand next to the mappers, so a fourth place has to be kept in line.
- Error text is the only machine-visible reason. Services throw German and English sentences (`LayoutResource`: "Layout could not be saved"; `ProductResource`: "Query parameter 'q' is required"; `RegionAdminService`: German). The admin UI (`admin-ui/src/api/client.ts`, `errorForStatus`) maps 401/403/404/5xx to fixed German texts by status, but for 400/409 it shows whatever the backend wrote, and it drops `correlationId`, so a support case for a 500 cannot be tied to the log line.

The planning idea asked for problem details. RFC 9457 (`application/problem+json`: `type`, `title`, `status`, `detail`, `instance`, extension members) is adopted as an additive superset of the existing envelope, because iOS (`APIError.http(status:message:)` reads `error` or `message`), the admin UI, `catalogImportRunner.ts` and the legacy admin/customer pages read `error` today.

## What Changes

- Extend `ApiErrorResponse` additively with the RFC 9457 members `type`, `title`, `detail`, `instance` and the extension members `code` (stable machine code) and `violations` (`[{field, message}]`). `error` and `path` stay as documented aliases of `detail` and `instance`.
- One factory (`ApiProblems`) builds every error body; the two mappers, `MobileRateLimitFilter`, `AdminProductResource.errorResponse` and a new `ConstraintViolation` mapper use it. A small `ApiErrorCode` set gives stable codes (status-derived defaults plus a few specific ones: `VALIDATION_FAILED`, `DUPLICATE`, `RATE_LIMITED`, `CATALOG_UNAVAILABLE`, `STORE_REQUIRED`).
- Media type: `application/problem+json` when the request `Accept` lists it, otherwise `application/json` with the same body. No client has to change to keep working.
- Bean Validation failures become `ApiErrorResponse` with `code=VALIDATION_FAILED` and `violations`; the schema `ViolationReport` is removed from the contract (the new body is a superset of it: `title`, `status`, `violations` are kept).
- Contract: update `openspec/specs/shared-api/openapi.yaml` (`ApiErrorResponse`, `ValidationFailed`, `RateLimited`), regenerate types and the iOS-filtered contract with the existing scripts.
- Tests: golden error bodies in `scripts/contract/fixtures/error-envelope/` validated against the schema with the existing ajv setup, and replayed by a backend `@QuarkusTest` against live mapper output.
- Admin UI: `ApiClientError` gains `code` and `correlationId`; a German message table keyed by `code` (`admin-ui/src/api/errorMessages.ts`); 5xx text shows the reference id.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `shared-api`: adds requirements for the problem-details envelope, error codes, violations, media type, contract tests and client mapping. The existing requirement "Mapped errors share one envelope" is MODIFIED (it still allows legacy routes to return only `{"error"}`). `establish-shared-api-contract` (not archived; its tasks are done) ADDS "All API errors use the shared error envelope", which lets Bean Validation "keep the Quarkus violation report"; this change supersedes that clause, but a delta cannot modify a requirement that is not in `openspec/specs/` yet, so archive `establish-shared-api-contract` first and then add the MODIFIED delta for that requirement (tasks 0.2 and 5.6). The new requirements are ADDED.

## Impact

- Backend: `at/htl/admin/dto/ErrorLogDtos.java` (record gets optional fields, 6-argument and 5-argument constructors kept), `at/htl/resource/admin/ApiWebApplicationExceptionMapper.java`, `ApiThrowableExceptionMapper.java`, `AdminProductResource.java`, `at/htl/config/MobileRateLimitFilter.java`, new `at/htl/resource/admin/ApiProblems.java`, `ApiErrorCode.java`, `ApiViolationExceptionMapper.java`. Existing tests that assert `error`, `status`, `correlationId` keep passing.
- Contract (lane `contract`, one change at a time): `openspec/specs/shared-api/openapi.yaml`, generated `admin-ui/src/api/generated/schema.d.ts`, `.../admin/types/api.d.ts`, `.../customer/types/api.d.ts`, `api/openapi/indooro-mobile.yaml`, new fixtures under `scripts/contract/fixtures/error-envelope/`.
- Admin UI: `admin-ui/src/api/client.ts`, `client.test.ts`, new `errorMessages.ts` and test, `catalogImportRunner.ts` (`errorText` reads `detail`/`error`).
- API: additive only. No path, status code or existing field changes. No migration, no dependency, no Flyway.
- Shared files that can conflict: `openapi.yaml` and the generated types (all other contract-touching changes; EP-67 `add-contract-compatibility-check` should land before this one; any ledger entry this change adds to `api/openapi/oasdiff-accepted-breaking.txt` then goes into a new `# @accepted` block), `AdminProductResource.java` (catalog lane: `add-catalog-stable-product-key`, `add-belegplan-pdf-catalog-import`), `client.ts` (admin-ui lane).
- Dependencies by EP id: none. Soft: EP-67 (breaking-change check; this change is additive so it passes either way).
- Cloud class 1 (backend `mvn -B test`, `npm run contract:check`, admin-ui `npm test`; all on Linux).
- Not in this change: Swift `APIError` and iOS error texts (swift lane; the existing `error` field keeps iOS working, a follow-up can read `code`); HTTP 401/403 produced by Quarkus path permission policies before JAX-RS (they have no body today, documented as such in the contract); a versioned `/api/v2`; removal of `error`/`path`; rewriting the roughly 80 `WebApplicationException` throw sites (only the codes listed above are introduced; the rest get status-derived codes); localisation of backend texts; the legacy static admin and customer pages.
