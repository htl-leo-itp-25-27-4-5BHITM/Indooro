## Why

EP-50 (`unify-api-error-model`, merged) made the problem-details envelope (`ApiErrorResponse` with `code` and `correlationId`) the body of every API error. `AdminProductAvailabilityResource` (`backend/indooro_server/src/main/java/at/htl/resource/admin/AdminProductAvailabilityResource.java`) was missed. Source: PR #521 (EP-123) writer and review. Verified 2026-12-07 on `origin/eng/integration` (`2f3583c9`).

1. **Transport failure (line 246).** `catch (IOException)` in `setAvailability` returns `Response.status(SERVICE_UNAVAILABLE).entity(CatalogBulkResult.fromRows(rows))`. The body has no `status`, `code`, `correlationId`, `type` or `title`, and `ErrorLogService` never records it. The sibling route `POST /api/products/bulk` throws `CatalogBulkWriteException`, which `ApiWebApplicationExceptionMapper` turns into `CatalogBulkError`. The contract (`openspec/specs/shared-api/openapi.yaml`, operation `setAdminProductAvailability`, 503 around line 1380) documents the bare `CatalogBulkResult`.
2. **Four 400 answers (line 94, 100, 104, 107, helper at line 272).** `error(status, message)` returns `Map.of("error", message)`: no `code`, no `status`, no `path`. The same contract operation lists `400` as `#/components/responses/BadRequest` (`ApiErrorResponse`), so the document already promises the envelope. The 400 for a missing store should carry `code` `STORE_REQUIRED` like `AdminProductResource.bulkImport` (line 278).

Both defects have one cause (a hand-built body in one resource) and one fix (hand the failure to the existing mappers). They are fixed together.

## What Changes

- `setAvailability`, `catch (IOException)`: build the `rows` as today, then `throw new CatalogBulkWriteException(CatalogBulkResult.fromRows(rows), exception)`. The mapper answers 503 `CatalogBulkError` (envelope members plus the unchanged `message`, `count`, `saved`, `failed`, `unknown`, `rows`) and records it. Row texts and the retry advice stay.
- The four `error(...)` calls throw `ApiException` instead: missing store `ApiErrorCode.STORE_REQUIRED`, the other three `ApiErrorCode.BAD_REQUEST`, status 400, same German texts. The private `error` helper and the `Map` import (if unused) are removed.
- Tests first in `AdminProductAvailabilityResourceTest`: the 503 tests (`openSearchDownAnswers503WithUnknownRows`, `lookupFailureAnswers503`) also assert `code`, `correlationId`, `title`; a new test for `Accept: application/problem+json`; `requestLimitsAndMissingStoreAreRefused` asserts `code` (`STORE_REQUIRED`, `BAD_REQUEST`) and `status`.
- Contract: the 503 of `setAdminProductAvailability` references `CatalogBulkError` (as `bulkImportAdminProducts` after EP-123). The 400 needs no edit. `info.version` is raised (rule R6). Generated types and the mobile yaml are regenerated.

## Capabilities

### Modified Capabilities

- `shared-api`: one ADDED requirement ("Product availability bulk answers its errors with the error envelope"). No MODIFIED requirement, so no collision with the unarchived `unify-api-error-model` or with EP-123 at archive time.

## Impact

- Files: `AdminProductAvailabilityResource.java` (about 20 lines), `AdminProductAvailabilityResourceTest.java`, `openspec/specs/shared-api/openapi.yaml` (one schema reference, `info.version`), `api/openapi/indooro-mobile.yaml`, generated types `admin-ui/src/api/generated/schema.d.ts`, `backend/indooro_server/src/main/resources/META-INF/resources/admin/types/api.d.ts` and `.../customer/types/api.d.ts`. About 80 to 200 changed lines.
- **Order: starts after PR #521 (EP-123) is merged**, `depends_on: [EP-123]`. EP-123 edits `openapi.yaml`, the three generated type files, `indooro-mobile.yaml` and sets `info.version` to `2026.12.07`; this change must start from that base and raise the version again (`2026.12.07.1` or a later date; `compat-rules.mjs` accepts `YYYY.MM.DD` and `YYYY.MM.DD.N`).
- **Contract gates.** `openspec/specs/shared-api/openapi.yaml` is edited, so: `info.version` bump (R6; a changed contract with the old version is a warning, an error in strict mode), `npm run contract:lint`, `npm run contract:parity` (generated Quarkus document against `openapi.yaml`), `npm run contract:breaking` (oasdiff, Docker; `contract:breaking:static` without it; the ledger `api/openapi/oasdiff-accepted-breaking.txt` only if a finding appears, as a new `# @accepted` block), `npm run contract:types:check`, `npm run contract:mobile:check`. **Contract lane rule:** only one change that edits `openapi.yaml`, `api/openapi/**` or the generated types may be `in-progress`, whatever the lane. Lane `backend-platform`: one writing change at a time.
- Possible file conflicts: `AdminProductAvailabilityResource.java` is also touched by EP-44 (merged); no open change edits it. `openapi.yaml` by every contract change (lane rule).
- Database, Flyway, dependencies, configuration: none. Admin UI: none (`productAvailability.ts` reads `rows`, which stay; the admin client treats any 503 alike). Cloud class 1.
- Sweep of `backend/indooro_server/src/main/java/at/htl/resource` for `Map.of("error"` and `Response.status(...).entity(`: besides the two defects above and the EP-123 site (`AdminProductResource.java:321`), no error body is hand-built. **Not in this change:** `MobileOfflinePackageResource.unavailable` (line 148-157) builds an `ApiErrorResponse` by hand without `code`, `type`, `title`, `correlationId`; it does so on purpose to keep `Retry-After`, and fixing it needs a mapper change (new queue idea, see design); `AdminProductResource` line 308 replays a stored idempotent answer (not a new error body); the `Response.created`, `noContent` and `ok` hits are success answers.
