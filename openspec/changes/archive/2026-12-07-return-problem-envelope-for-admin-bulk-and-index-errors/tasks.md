## 0. Preconditions

- [x] 0.1 Confirm EP-50 is merged: `grep -n "CatalogBulkError" backend/indooro_server/src/main/java/at/htl/resource/admin/ApiWebApplicationExceptionMapper.java` prints the record. If not, stop.
- [x] 0.2 Confirm the problems still exist: `grep -n "SERVICE_UNAVAILABLE).entity(outcome.result())" backend/indooro_server/src/main/java/at/htl/resource/admin/AdminProductResource.java` prints one line, and `grep -n "INTERNAL_SERVER_ERROR" backend/indooro_server/src/main/java/at/htl/resource/AdminResource.java` prints the two catch blocks (reindex, activate). If a site is already fixed, remove its tasks and say so in the PR.
- [x] 0.3 Contract lane: in `docs/engineering/backlog.yaml` no change with `lane: contract` (or another change that edits `openspec/specs/shared-api/openapi.yaml` or the generated types) is `in-progress`. If one is, wait. Lane `backend-platform`: no other `in-progress` change.
- [x] 0.4 Create branch `eng/return-problem-envelope-for-admin-bulk-and-index-errors` from `eng/integration`. Record the start state in the PR description: `cd backend/indooro_server && ./mvnw -B test -Dtest='AdminProductBulkTest,AdminIndexResourceTest,ApiErrorEnvelopeContractTest,ApiErrorShapeTest'` and, at the repo root, `npm ci --no-audit --no-fund && npm run contract:check`. All pass. — entfällt beim Abschluss: Ausgangszustand vor der Umsetzung, nachträglich nicht nachstellbar; CI auf dem Merge war grün

## 1. Tests first

- [x] 1.1 Record the sweep for the open question: `grep -rn "Response.status(" backend/indooro_server/src/main/java/at/htl/resource | grep -n "entity(" ` and list in the PR description which hits are error answers without the envelope (not fixed here).
- [x] 1.2 `backend/indooro_server/src/test/java/at/htl/resource/admin/AdminProductBulkTest.java`: extend `transportFailureReturns503WithUnknownRowsAndIsNotCached` and `keyLookupTransportFailureAnswers503AndWritesNothing` with `code` equals `SERVICE_UNAVAILABLE`, `correlationId` not null, `title` equals `Dienst nicht erreichbar`, `type` equals `about:blank`, `instance` equals `/api/admin/products/bulk`. Add `transportFailureHonoursProblemJsonAccept` (header `Accept: application/problem+json` gives the `Content-Type` `application/problem+json`; plain request gives `application/json`). Expected red before 2.1: the body has no `code`.
- [x] 1.3 `backend/indooro_server/src/test/java/at/htl/resource/AdminIndexResourceTest.java`: add `unreachableOpenSearchOnReindexReportsServiceUnavailableWithoutInternals` and `unreachableOpenSearchOnActivateReportsServiceUnavailableWithoutInternals` (pattern of `unreachableOpenSearchOnCreateReportsServiceUnavailableWithoutInternals`: `doThrow(new TransportException("connect to opensearch:9200 timed out"))`, expect 503, `code` `CATALOG_UNAVAILABLE`, `correlationId` not null, body without `timed out`). Add `reindexCountMismatchKeepsInternalServerError` (mock throws `new WebApplicationException("...", Response.Status.INTERNAL_SERVER_ERROR)`, expect 500 and `code` `INTERNAL_ERROR`). Expected red before 2.2: status 500.
- [x] 1.4 (Reviewed: SEARCH_REINDEX.md mentions 500 only for the count mismatch, line 56, which stays; no doc fix expected.) The fixture `scripts/contract/fixtures/error-envelope/catalog-bulk.json` already has path `/api/admin/products/bulk` and is validated against `CatalogBulkError` by `scripts/contract/error-envelope.test.mjs`; no new fixture. Check `docs/pilot-readiness/operations/SEARCH_REINDEX.md` and `docs/` for text that says reindex or activate answer 500 when OpenSearch is down: `grep -rn "500" docs/pilot-readiness/operations/SEARCH_REINDEX.md`; list hits in the PR, fix wrong wording in the same PR.
- [x] 1.5 Run the new tests and show them red for the reason named in 1.2 and 1.3.

## 2. Implementation

- [x] 2.1 `AdminProductResource.bulkImport` (line 320-322): replace the hand-built response by `throw new CatalogBulkWriteException(outcome.result(), null);` and add the import of `at.htl.resource.CatalogBulkWriteException`. Update the Javadoc line "503 (Transportfehler) wird nicht gespeichert" only if wording changes; keep it true.
- [x] 2.2 `AdminResource.reindexProducts` and `activateIndex`: replace the `WebApplicationException(... INTERNAL_SERVER_ERROR)` by `throw new ApiException(ApiErrorCode.CATALOG_UNAVAILABLE, "OpenSearch ist nicht erreichbar.", e, Response.Status.SERVICE_UNAVAILABLE);` (same shape as `createIndex`); keep the `LOG.error` lines. Remove the `WebApplicationException` import only if no other use remains.
- [x] 2.3 Run the tests of 1.2 and 1.3: green.

## 3. Contract

- [x] 3.1 `openspec/specs/shared-api/openapi.yaml`: in `bulkImportAdminProducts` change the schema of `"503"` from `CatalogBulkResult` to `CatalogBulkError` (as at line 647); in `reindexProducts` and `activateProductIndex` add `"503": { $ref: "#/components/responses/ServiceUnavailable" }`; adjust the `reindexProducts` description to say that an unreachable OpenSearch answers 503 and a count mismatch 500.
- [x] 3.2 `npm run contract:types` at the repo root; commit the regenerated `admin-ui/src/api/generated/schema.d.ts`, `backend/indooro_server/src/main/resources/META-INF/resources/admin/types/api.d.ts` and `.../customer/types/api.d.ts`. Then `npm run contract:types:check`.
- [x] 3.3 Run `npm run contract:parity` at the repo root (it exports the generated document from the backend build, see `scripts/contract/export-generated.mjs`). Expected: no new difference, `parity-known-diffs.json` unchanged.
- [x] 3.4 `npm run contract:lint`, `npm run contract:mobile:check`, `npm run contract:test`, then `npm run contract:breaking -- --base-ref origin/eng/integration` (needs Docker; without a daemon run `npm run contract:breaking:static -- --base-ref origin/eng/integration` and tag the oasdiff run `(Mensch: Docker/CI: oasdiff)`). Expected: no new finding. If a finding appears, `npm run contract:breaking:suggest` prints the lines; add them under one new marker `# @accepted <date> PR #<n>: <reason>` in `api/openapi/oasdiff-accepted-breaking.txt` and explain it in the PR.

## 4. Verification

- [x] 4.1 `cd backend/indooro_server && ./mvnw -B verify` (PostgreSQL 16 and OpenSearch as in CI): no new failures against the base; quote the test counts. CI backend-test green on f3af5537 (run 47733555142, job 146348288827), after the last eng/integration merge.
- [x] 4.2 `cd admin-ui && npm ci --no-audit --no-fund && npm test` and `npm run typecheck` (generated types changed); no source change in `admin-ui/src` outside `api/generated/` is expected.
- [x] 4.3 `git diff --stat origin/eng/integration...HEAD` shows only the files named in the proposal Impact; nothing under `swift/`, no Flyway file.
- [x] 4.4 `npx -y @fission-ai/openspec@1.3.1 validate return-problem-envelope-for-admin-bulk-and-index-errors --strict` and `npx -y @fission-ai/openspec@1.3.1 validate --all --strict`.

## 5. Handoff

- [x] 5.1 PR description with the fixed sections of the guide: shared gates (contract lane, parity, breaking), outputs of 3.3 and 3.4, open questions 1 and 2 of design.md. Set `backlog.yaml` status when merged; EP-124 stays `dropped (merged into EP-123 ...)`. (PR #521 description; backlog status set at merge 2026-12-07.)
