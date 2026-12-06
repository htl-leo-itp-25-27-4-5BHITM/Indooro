## 0. Preconditions

- [ ] 0.1 Check the starting state: `cd backend/indooro_server && ./mvnw -B test -Dtest='PdfImportServiceBoundsTest,PdfBoundsResourceTest,LegacyWriteSecurityMatrixTest'` and `cd admin-ui && npm ci --no-audit --no-fund && npm test` pass.
- [x] 0.2 EP-15 `add-catalog-import-sessions` is merged into `eng/integration`. Verify the real names this change uses: `ls backend/indooro_server/src/main/java/at/htl/admin/catalogimport`, then read `CatalogImportPlanner`, `CatalogImportService`, the read port, the row input type, the resource and the `ImportSessionStore` interface; adapt the class names in tasks 2.x and 3.x. If EP-15 is not merged, stop and set the change back to `ready-after-deps`.
- [x] 0.3 `ls backend/indooro_server/src/main/resources/db/migration | sort -V | tail -3`: take the next free Flyway number (TD-7). Check `openspec/changes` and `git log` for changes to `openapi.yaml` and `CatalogImport.tsx` that are in flight (EP-21, EP-20) and rebase on them.
- [x] 0.4 Create branch `eng/add-belegplan-pdf-catalog-import` from `eng/integration`; commit small, push often.
- [ ] 0.5 (Mensch: Team-Entscheid) Answer the open questions of `design.md` (real PDFs as fixtures, price for new products, ALT/NEU document). None blocks the implementation.

## 1. Tests and fixtures first

- [x] 1.1 Create `backend/indooro_server/src/test/java/at/htl/service/BelegplanFixtures.java` (test helper) that builds PDFs: `synthetic(int products)` through `PdfExportService.generatePdf` with names `Testprodukt <n>` over categories 310 and 530, plus `fromText(String...)` that draws raw lines with PDFBox (for damaged lines, duplicate layout codes, items without header) and `imageOnly()` (one page with a rectangle, no text).
- [x] 1.2 Create `backend/indooro_server/src/test/resources/belegplan/README.md` ("synthetisch erzeugt, keine Marktdaten") and, from the helper, commit `damaged-lines.pdf` and `image-only.pdf` (each under 20 KB).
- [x] 1.3 Write failing tests `backend/indooro_server/src/test/java/at/htl/service/PdfImportServiceDetailedTest.java`: report counts, headers per page, no dedup, duplicate layout codes listed, unparsed candidate lines with page/line/text cut to 80 characters, at most 200 listed, items outside header, header mismatch, POS mismatch, image-only (no text), encrypted and garbage bytes, size and page limits, and that `parseExtractedText` still dedups (regression).
- [x] 1.4 Write failing tests in `backend/indooro_server/src/test/java/at/htl/admin/catalogimport/belegplan/`: `PriceListParserTest` (`;` and `,` delimiter, header line, decimal comma, bad lines, 10 000 line limit, 256 KiB limit), `BelegplanRowMapperTest` (price precedence list, store product, none; pre-rejection codes; rejected rows keep ids; line numbers), `BelegplanImportServiceTest` against EP-15's in-memory session store and a fake read port (round trip 40 products, replay with same hashes, scoped MISSING, blocked removal, unsupported input codes, no session on failure, audit entry without names).
- [x] 1.5 Write failing `BelegplanImportResourceTest` (`@QuarkusTest`, `@TestSecurity`, mocked `AdminAccessService` as in `PdfBoundsResourceTest`): 201, 200 replay, 401, 403, 400 oversized, 422 for each code, report endpoint 200/404.

## 2. Parser and mapping

- [x] 2.1 `service/PdfImportService.java`: add records `BelegplanItem`, `ParseReport`, `HeaderInfo`, `IgnoredLine`, `DuplicateLayout`, `BelegplanParseResult` and `parseDetailed(byte[])` per design decisions 2 and 3 (per-page text extraction, no `dedupByLayout`, candidate-line detection). Leave `parsePdf`, `importFromPdf`, `importFromPdfAsJson`, `importProductsFromPdf`, `parseExtractedText` unchanged. Make 1.3 green.
- [x] 2.2 Create package `at.htl.admin.catalogimport.belegplan` with `PriceListParser`, `BelegplanRowMapper` (design decision 4, pre-rejection codes of decision 3), `BelegplanImportService` (design decisions 1, 5, 6; uses EP-15's service to create the session, computes the SHA-256 of PDF and price list, sets `missingScope` and `removeMissingBlockedReason`). Make 1.4 green.
- [x] 2.3 EP-15 hooks (small commits, each with its own test in the EP-15 test classes): optional `preRejection` on the row input, applied first by `CatalogImportPlanner`; `missingScope` filter in the MISSING rule; refusal of apply with removal when `removeMissingBlockedReason` is set (409 `BELEGPLAN_UNPARSED_LINES`). Existing EP-15 tests stay green and unchanged.

## 3. Persistence and resource

- [x] 3.1 Flyway `V<next>__belegplan_import_reports.sql` (design decision 7), entity and repository; extend `CatalogImportSessionPostgresTest` (EP-15) or add `BelegplanReportPostgresTest` (skips locally when the database is unreachable, fails when `CI=true`) for migration, foreign key and cascade on session purge.
- [x] 3.2 `resource/admin/BelegplanImportResource.java`: the two endpoints, `@Operation` ids `createBelegplanImportSession` and `getBelegplanImportReport`, roles and `requireStoreAccess` as the session resource, multipart form fields `file` and `prices`, error body as EP-15 (`CODE: text`). Make 1.5 green.
- [x] 3.3 Audit entry through the same audit call as EP-15's session creation (counts, hash, pages; no names or prices); failure of the audit must not change the response (same pattern as EP-15). Test in 1.4/1.5.
- [x] 3.4 `openspec/specs/shared-api/openapi.yaml`: add the two operations and schemas (`BelegplanParseResponse`, `ParseReport`, ...); `npm run contract:types`, then `npm run contract:check` at the repo root. Only one contract change at a time: rebase on whoever holds `openapi.yaml`.
- [x] 3.5 `backend/indooro_server/src/test/java/at/htl/resource/ResourceAnnotationCoverageTest.java` and `LegacyWriteSecurityMatrixTest` (if it lists store routes) accept the new routes; fix only by adding the new routes.

## 4. Admin UI

- [ ] 4.1 `admin-ui/src/belegplanImport.ts`: typed client for the two endpoints (multipart upload with abort), pure helpers for report counters and the blocked-removal banner; unit tests `admin-ui/src/belegplanImport.test.ts` (flat in `src/`, matched by the `npm test` glob).
- [ ] 4.2 `admin-ui/src/BelegplanImportPanel.tsx` and the entry "Belegplan (PDF)" in `admin-ui/src/CatalogImport.tsx` (design decision 8); the returned session opens EP-15's session panel. German texts, keyboard operable, labels on file inputs.
- [ ] 4.3 Playwright `admin-ui/tests/browser/belegplan-import.spec.ts` with mocked API: upload, report with ignored lines, 422 `PDF_NO_TEXT_LAYER` message, blocked-removal banner, continue to preview; axe check as in `accessibility.spec.ts`.
- [ ] 4.4 `cd admin-ui && npm run lint && npm run typecheck && npm run build && npm test && npm run test:browser`.

## 5. Integration with services

- [x] 5.1 `BelegplanImportOpenSearchTest` (same skip/fail rule as EP-15's OpenSearch tests): import a synthetic Belegplan of 40 products twice (second run 0 writes), apply a scoped session, check that products of other categories are untouched, roll back and compare document hashes.

## 6. Documentation

- [ ] 6.1 German section "Belegplan-PDF importieren" in `docs/pilot-readiness/operations/CATALOG_REIMPORT.md` (created by EP-15; create it if missing): what the PDF must contain, price list format, how to read the report, why removal can be blocked, what to do with a scan.
- [ ] 6.2 Update `openspec/specs/pdf-catalog-import` only through this change's delta (archive is a human step). Add a note to `scripts/pilot-data/README.md` that Belegplan import exists and still needs prices.

## 7. Verification and hand-over

- [ ] 7.1 `cd backend/indooro_server && ./mvnw -B verify` (OpenSearch and Postgres reachable as in CI).
- [ ] 7.2 `cd admin-ui && npm test && npm run test:browser`, then at the repo root `npm run contract:check`.
- [ ] 7.3 `npx -y @fission-ai/openspec@1.3.1 validate add-belegplan-pdf-catalog-import --strict` and `validate --all --strict`.
- [ ] 7.4 (Mensch) First real retailer Belegplan through the route when provenance and permission are confirmed; record unparsed lines and rejected reasons in the PR.
- [ ] 7.5 Tick completed checkboxes; PR description with migration number used, EP-15 hook names, open decisions.
