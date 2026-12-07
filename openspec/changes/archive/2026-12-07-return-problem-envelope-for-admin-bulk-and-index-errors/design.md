## Context

`ApiProblems` is the one builder of error bodies. `ApiWebApplicationExceptionMapper` handles every `WebApplicationException` (also `ApiException` with a `code`, `CatalogBulkWriteException` with the unwrapped bulk result). 5xx bodies carry the fixed text `ErrorLogService.SERVER_ERROR_MESSAGE` and a `correlationId` (`RequestIds.current()` or a random UUID); the detail is never sent. The mapper also calls `ErrorLogService.record(...)`.

Verified facts (2026-12-07, `cd1e8d92`):

- `AdminProductResource.bulkImport` is the only admin method that still builds a non-envelope answer by hand. `AdminProductBulkTest.transportFailureReturns503WithUnknownRowsAndIsNotCached` (line 174) and `keyLookupTransportFailureAnswers503AndWritesNothing` (line 345) assert status 503 and `saved`/`unknown`/`rows[0].status` only.
- `ProductResource` (`POST /api/products/bulk`, `CategoryResource`) throw `CatalogBulkWriteException`; the fixture `scripts/contract/fixtures/error-envelope/catalog-bulk.json` shows the body shape for `/api/admin/products/bulk` as path value, but is produced by the probe resource `ErrorPolicyProbeResource` (line 64), not by the admin resource.
- `CatalogBulkResult` members (`message`, `count`, `saved`, `failed`, `unknown`, `rows`) do not collide with `ApiErrorResponse` members, so `@JsonUnwrapped` is safe (already pinned by `ApiErrorShapeTest`).
- `AdminResource.reindexProducts` and `activateIndex` convert `IOException` to a 500 `WebApplicationException`; the mapper answers with `code` `INTERNAL_ERROR` and the generic text. The count-mismatch 500 is thrown inside `OpenSearchService` (line 1109-1113) and does not pass through these catch blocks.

## Goals / Non-goals

- Goals: one error shape on all admin bulk and index routes; the retry-friendly bulk members stay; the OpenAPI document says what the backend does; every changed answer has a test.
- Non-goals: UI use of `rows`; new error codes; a general sweep for other hand-built responses; changing success bodies or the idempotency rules.

## Decisions

**D1. Throw `CatalogBulkWriteException` in the admin resource, do not build `CatalogBulkError` by hand.** The mapper already owns logging, `correlationId`, content negotiation (`application/problem+json` when requested) and the unwrapped result. A hand-built body would duplicate that, as `errorResponse` does for the 4xx cases. Alternative: extend `errorResponse` with an optional result: more code in the resource, and the transport failure would not be logged. Rejected. Consequence: `ErrorLogService` now records one row per bulk transport failure (as the non-admin bulk route already does); the row contains the generic message and the exception is `null`.

**D2. The 503 stays out of the idempotency cache.** The `throw` happens before `idempotencyCache.put`, as the early `return` did. `transportFailureReturns503WithUnknownRowsAndIsNotCached` keeps passing and gains the envelope assertions.

**D3. Reindex and activate answer 503 `CATALOG_UNAVAILABLE`, same text as the siblings.** Alternatives: (a) keep 500 and only add the test: leaves the class inconsistent (the same OpenSearch outage is 503 on three operations and 500 on two) and gives ops a wrong severity; (b) new code such as `INDEX_OPERATION_FAILED`: codes are append-only and the admin UI maps codes to German text (`errorMessages.ts`, `errorMessages.test.ts` enumerates all codes), so a new code needs UI work for no gain. Chosen: the existing code. Cost: status 500 to 503 for the `IOException` case, visible to any script that checks for 500 on reindex; the only consumer named in the contract is `none`, and `docs/pilot-readiness/operations/SEARCH_REINDEX.md` is checked in task 1.4 for wording that says 500.

**D4. Contract effect.** `bulkImportAdminProducts` 503: schema `CatalogBulkResult` becomes `CatalogBulkError` (`allOf` of `ApiErrorResponse` and `CatalogBulkResult`): a response gains members and required members; clients that read `rows` keep working. `reindexProducts` and `activateProductIndex`: new response `503`. oasdiff classifies a new response and a widened response schema as non-breaking (info or warning). This is an expectation, not a measurement: task 3.4 runs `npm run contract:breaking` and `npm run contract:breaking:suggest`; if a finding appears, it is accepted under one new `# @accepted <date> PR #<n>: <reason>` block, never by editing an existing block (ledger rule R3 of EP-67).

**D5. One change.** Both rows share mechanism, files (resources plus `openapi.yaml`) and gates, and together stay far below 900 changed lines, so splitting would only add a second contract-lane slot.

## Data shapes

Admin bulk 503 (JSON, `application/problem+json` when requested):

```
{ "status": 503, "error": "Interner Serverfehler", "method": "POST", "path": "/api/admin/products/bulk",
  "timestamp": "...", "correlationId": "<uuid>", "type": "about:blank", "title": "Dienst nicht erreichbar",
  "detail": "Interner Serverfehler", "instance": "/api/admin/products/bulk", "code": "SERVICE_UNAVAILABLE",
  "message": "Transport failed; some writes may have persisted. Verify before retrying.",
  "count": 2, "saved": 0, "failed": 0, "unknown": 2, "rows": [ { "row": 1, "id": "101", "status": "unknown", "reason": "..." } ] }
```

Reindex or activate with OpenSearch down: status 503, `code` `CATALOG_UNAVAILABLE`. As for every 5xx, `ApiProblems.build` sends the generic text in `error` and `detail`, so "OpenSearch ist nicht erreichbar." is only the exception message in the log. The tests assert status, `code`, `correlationId` and that the exception text is absent.

## Error cases

- Transport failure with idempotency key: 503 envelope, nothing cached, retry with the same key writes again.
- Key lookup failure before any write (`keyLookupTransportFailureAnswers503AndWritesNothing`): same envelope, `saved` 0.
- `ErrorLogService.record` failing: the mapper swallows it, the answer is unchanged.
- Reindex copy finished but counts differ: unchanged 500 from `OpenSearchService`.

## Risks

- Low. A client that parses the 503 body of the admin route as `CatalogBulkResult` still finds all its members. A script that expects HTTP 500 from reindex or activate when OpenSearch is down will see 503.
- Parity: if the generated document differs from `openapi.yaml` after the edit, `contract:parity` fails; `parity-known-diffs.json` is not edited.

## Migration

None. No data, no Flyway, no configuration.

## Open questions for the team

1. Is 503 (not 500) the wanted answer for an unreachable OpenSearch on reindex and activate? Reviewed 2026-12-07, no team decision needed: EP-50 design.md already assigns "OpenSearch-down answers of `AdminResource`" to `CATALOG_UNAVAILABLE`, so this change finishes EP-50. No client reads the status: `admin-ui` `client.ts` treats every status >= 500 the same (generic text, plus the German text of the code `CATALOG_UNAVAILABLE`), `catalogImportRunner.ts` is only about the bulk route, the legacy admin pages and `scripts/`, `tools/`, `api-tests/` do not call reindex or activate, and `SEARCH_REINDEX.md` mentions 500 only for the count mismatch (which stays 500). `npm run contract:breaking:static` on the edited contract base reports 0 findings; a new response is not breaking in oasdiff. The change is reversible (revert the two catch blocks). The team may still object in the PR; the alternative is to keep 500 and only pin it.
2. Should a follow-up sweep for every remaining hand-built `Response.status(...).entity(...)` or `errorResponse`-free error in `backend/indooro_server/src/main` become a queue idea? This change fixes the two reported sites only; task 1.1 records the grep result so the idea can be written from facts.
