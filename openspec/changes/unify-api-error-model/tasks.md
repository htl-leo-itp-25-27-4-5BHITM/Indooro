## 0. Preconditions

- [x] 0.1 Contract lane is free: no other change in `docs/engineering/backlog.yaml` with `lane: contract` has `status: in-progress`; otherwise wait.
- [x] 0.2 Check that `establish-shared-api-contract` is merged or its tasks 3.x are on the base branch: `grep -n "ViolationReport\|ApiErrorResponse" openspec/specs/shared-api/openapi.yaml` shows both; adapt names here if it changed them. If `establish-shared-api-contract` is archived, `openspec/specs/shared-api/spec.md` now holds "All API errors use the shared error envelope" with the clause "Bean Validation failures MAY keep the Quarkus violation report"; add a MODIFIED delta for it in this change (copy the full text, replace the clause by "Bean Validation failures SHALL use `ApiErrorResponse` with `code` `VALIDATION_FAILED` and `violations`"), see 5.6. If it is not archived, this change is archived after it.
- [x] 0.3 Record the start state in the PR description: `cd backend/indooro_server && ./mvnw -B test -Dtest='ErrorPolicyResourceTest,ApiThrowableUniqueViolationTest,MobileRateLimitFilterTest,MobileRateLimitResourceTest,AdminProductResourceTest,AdminProductBulkTest'`, `npm ci --no-audit --no-fund && npm run contract:check` at the repo root, `cd admin-ui && npm ci --no-audit --no-fund && npm test`. All pass.
- [x] 0.4 Branch `eng/unify-api-error-model` from `eng/integration`.

## 1. Fixtures and failing tests first

- [x] 1.1 Create `scripts/contract/fixtures/error-envelope/{bad-request,not-found,conflict-duplicate,validation-failed,rate-limited,server-error,catalog-bulk}.json` with the shape of design decision 1 (placeholder values for `timestamp`, `path`, `instance`, `correlationId`).
- [x] 1.2 Create `scripts/contract/error-envelope.test.mjs` (node:test, ajv as in `api-tests/httpyac/support/contract.mjs`) validating every fixture against `ApiErrorResponse` (`catalog-bulk` against `CatalogBulkError`) and checking that the `code` enumeration in the contract equals the set of codes used. Run `npm run contract:test`; expected to fail until section 4.
- [x] 1.3 In `ErrorLogDtos`-adjacent test `ApiErrorShapeTest` (plain JUnit, Jackson) assert that `CatalogBulkError` serialises without duplicate member names (unwrapped `ApiErrorResponse` plus `CatalogBulkResult`: `message`, `count`, `saved`, `failed`, `unknown`, `rows`).
- [x] 1.4 Add `ApiErrorEnvelopeContractTest` (`@QuarkusTest`, mock `ErrorLogService` like `ErrorPolicyResourceTest`) that loads the fixtures from `../../scripts/contract/fixtures/error-envelope/` (system property `contract.fixtures.dir` overrides) and compares live bodies per design decision 6. Add probe endpoints for validation and rate limit to `ErrorPolicyProbeResource` (test sources). Expected to fail until section 2.

## 2. Backend

- [x] 2.1 Write `ApiViolationExceptionMapperTest` first (empty region name, 150 violating items, `Accept: application/problem+json`) and run it to see the framework default fail it. Then add `at/htl/resource/admin/ApiViolationExceptionMapper.java` (`ExceptionMapper<jakarta.validation.ValidationException>`, `@Priority(Priorities.USER)`); if the framework mapper still wins in Quarkus 3.6.0, register it as `@ServerExceptionMapper` instead and record that in the PR.
- [x] 2.2 Add `at/htl/resource/admin/ApiErrorCode.java` (enum, design decision 3), `ApiException.java` (extends `WebApplicationException`) and `ApiProblems.java` (factory, title table, violation cap, media type selection from `HttpHeaders.getAcceptableMediaTypes`). Unit tests `ApiProblemsTest`: titles per status, code defaults, cap at 100, sort order, `about:blank`.
- [x] 2.3 Extend `ErrorLogDtos.ApiErrorResponse` with `type`, `title`, `detail`, `instance`, `code`, `violations` and add `Violation`; keep the 5-argument and 6-argument constructors (they fill `detail`, `instance`, `type`, `title` defaults so existing call sites and tests compile).
- [x] 2.4 Switch `ApiWebApplicationExceptionMapper` and `ApiThrowableExceptionMapper` to `ApiProblems`; `ApiException` supplies its code; unique violation uses `DUPLICATE`; keep `CatalogBulkError`. Run `ErrorPolicyResourceTest` and `ApiThrowableUniqueViolationTest` unchanged.
- [x] 2.5 Switch `MobileRateLimitFilter` to `ApiProblems` (`RATE_LIMITED`, keep `Retry-After`); `MobileRateLimitFilterTest` and `MobileRateLimitResourceTest` unchanged.
- [x] 2.6 Replace `AdminProductResource.errorResponse` by `ApiProblems` (needs `UriInfo` and `Request` context; add `@Context` fields or pass method and path from the existing request parameters); `STORE_REQUIRED` for `CatalogStoreResolver.MISSING_STORE`, `CONFLICT` for the idempotency conflict. `AdminProductResourceTest`, `AdminProductBulkTest`, `AdminProductStoreScopeTest` stay green; add one assertion each for `code`.
- [x] 2.7 Throw `ApiException` with `CATALOG_UNAVAILABLE` at `RecipeService` (line with "Produktkatalog nicht erreichbar."), `UpsellSuggestionService` ("Produktkatalog ist nicht erreichbar.") and the OpenSearch-down answers in `AdminResource`; find them with `grep -rn "nicht erreichbar" backend/indooro_server/src/main/java`. Status codes unchanged.
- [x] 2.8 `cd backend/indooro_server && ./mvnw -B test`; the contract test of 1.4 is green.

## 3. Contract

- [x] 3.1 Edit `openspec/specs/shared-api/openapi.yaml`: extend `ApiErrorResponse` (new optional members, `code` enum, `Violation` schema), remove `ViolationReport`, simplify `ValidationFailed`, add `RateLimited` response (header `Retry-After`) and reference it with `"429"` from the four upsell POST operations; mark `error` and `path` as retained aliases in their descriptions.
- [x] 3.2 `npm run contract:types && npm run contract:mobile` at the repo root; commit the regenerated `admin-ui/src/api/generated/schema.d.ts`, both `.../resources/admin/types/api.d.ts` and `.../customer/types/api.d.ts`, and `api/openapi/indooro-mobile.yaml`.
- [x] 3.3 `npm run contract:check` (lint, freshness, parity; the parity step needs the generated OpenAPI of the backend build) and `npm run contract:test` (section 1.2 test now green).

## 4. Admin UI

- [x] 4.1 Tests first in `admin-ui/src/api/client.test.ts`: known code gives German text; 5xx with `correlationId` shows the reference; unknown code and old body keep current behaviour; `violations` still produce field errors.
- [x] 4.2 Add `admin-ui/src/api/errorMessages.ts` (code to German text for `VALIDATION_FAILED`, `DUPLICATE`, `CATALOG_UNAVAILABLE`, `STORE_REQUIRED`, `RATE_LIMITED`) and `errorMessages.test.ts` (every code of the generated `ApiErrorResponse["code"]` type either has an entry or is listed as "status default" in the test).
- [x] 4.3 Extend `ApiClientError` (`code`, `correlationId`) and `errorForStatus` in `admin-ui/src/api/client.ts`; update `catalogImportRunner.ts` `errorText` to read `detail` first, then `error`; adjust `catalogImportRunner.test.ts`.
- [x] 4.4 `cd admin-ui && npm run lint && npm run typecheck && npm test && npm run build`.

## 5. Final verification

- [x] 5.1 `cd backend/indooro_server && ./mvnw -B verify`.
- [x] 5.2 Root: `npm run contract:check && npm run contract:test`; `cd admin-ui && npm test`.
- [x] 5.3 `npx -y @fission-ai/openspec@1.3.1 validate unify-api-error-model --strict`.
- [x] 5.4 Manual proof in the PR description (local backend, `(Lokal: Docker)` only if the stack is started): `curl -s -H 'Accept: application/problem+json' -i localhost:8080/api/mobile/recipes/00000000-0000-0000-0000-000000000000` shows `application/problem+json`, `code` `NOT_FOUND` and the old `error`. — lokal ausgeführt 2026-12-07: `curl -s -H 'Accept: application/problem+json' -i localhost:8080/api/mobile/recipes/00000000-0000-0000-0000-000000000000` gegen lokales Backend (`stack.sh backend`): 404, `Content-Type: application/problem+json`, `code` `NOT_FOUND`, `error` "Rezept nicht gefunden."
- [x] 5.5 Update `docs/engineering/backlog.yaml` status for EP-50 and `openspec/specs/shared-api` only through the normal archive step; do not edit `openspec/specs/` in this PR except `openapi.yaml`. — erledigt durch Merge (Abschluss 2026-12-07)
- [ ] 5.6 (Mensch: offen beim Abschluss) Archive order: `establish-shared-api-contract` before this change; `openspec validate --all --strict` must pass with both deltas (a MODIFIED header must match the archived requirement text).
