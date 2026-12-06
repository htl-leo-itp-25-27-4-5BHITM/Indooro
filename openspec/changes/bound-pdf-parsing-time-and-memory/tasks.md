## 0. Preconditions

- [ ] 0.1 Starting state: `cd backend/indooro_server && ./mvnw -B test -Dtest='PdfImportServiceBoundsTest,PdfImportServiceDetailedTest,PdfImportServicePropertyTest,BelegplanImportServiceTest,BelegplanImportResourceTest'` is green. Branch `eng/bound-pdf-parsing-time-and-memory` from `eng/integration`; check `git log -5 -- backend/indooro_server/src/main/java/at/htl/service/PdfImportService.java openspec/specs/shared-api/openapi.yaml` for concurrent edits (contract lane: one change at a time).
- [ ] 0.2 Verify the PDFBox 3.0.1 API with `javap` on the jar in `~/.m2/repository/org/apache/pdfbox/pdfbox/3.0.1/`: `Loader.loadPDF(byte[], String, InputStream, String, RandomAccessStreamCache.StreamCacheCreateFunction)`, `IOUtils.createTempFileOnlyStreamCache()`, and whether a cache with a storage cap (`MemoryUsageSetting.setupMixed`, `ScratchFile`) is available. Record the chosen call in a code comment. If no capped cache exists, use temp-file only and rely on the text caps and the time budget; adjust the MEMORY scenario to "decoded data is not kept in the heap" (assert heap delta).
- [ ] 0.3 (Mensch: Team-Entscheid) answer the open questions of `design.md`. None blocks implementation; defaults stay as written.

## 1. Tests first

- [ ] 1.1 Create `backend/indooro_server/src/test/java/at/htl/service/PdfBombFixtures.java` (test helper, no external file): `manyGlyphs(pages, charsPerPage)` through PDFBox `PDPageContentStream`; `inflateBomb(int megabytes)` writing a `FlateDecode` stream of zero bytes (about 1000:1) as a page content stream; `damaged(int bytes)` (header plus random bytes, fixed seed). Document in the class comment: synthetic, no market data.
- [ ] 1.2 Create `backend/indooro_server/src/test/java/at/htl/service/PdfImportServiceBudgetTest.java` with one test per scenario of `specs/pdf-catalog-import/spec.md` (MEMORY, 51 pages, TEXT with a 1000-character limit, TIME with 1 ms, damaged file within 12 s via `assertTimeoutPreemptively`, normal fixture unchanged). Use the package-private `PdfParseLimits` constructor. They fail first.
- [ ] 1.3 Extend `backend/indooro_server/src/test/java/at/htl/admin/catalogimport/BelegplanImportServiceTest.java`: a parser mock throwing `PdfBudgetExceededException` gives `ImportException` 422 with code `PDF_TOO_COMPLEX` and creates no session. Extend `backend/indooro_server/src/test/java/at/htl/resource/admin/BelegplanImportResourceTest.java`: 422 with `error` containing `PDF_TOO_COMPLEX:`. Add a legacy case for `ImportResource` (find the existing resource test with `grep -rl pdf-to-json backend/indooro_server/src/test`).

## 2. Implementation

- [ ] 2.1 Create `service/PdfBudgetExceededException.java` (reason enum) and `service/PdfParseLimits.java` (record with `DEFAULT`: 10 MiB, 50 pages, 200000, 2000000, 20 s, 256 MiB) and `service/PdfParseBudget.java` (deadline, `checkTime`, `addChars`, injectable clock).
- [ ] 2.2 `service/PdfImportService.java`: private `loadBounded(byte[])` with the cache from 0.2, private `extractPages(doc, budget)` with a `PDFTextStripper` subclass checking the budget in `writeString` and `startPage`; use both in `parseDetailed` and `extractText`; run the body on the bounded executor with `Future.get`; keep `MAX_PDF_BYTES` and `MAX_PDF_PAGES` (other classes and tests read them). Shut the executor down with `@PreDestroy`.
- [ ] 2.3 `admin/catalogimport/belegplan/BelegplanImportService.java`: catch `PdfBudgetExceededException`, `Logger.warnf("PDF budget exceeded: %s", reason)`, throw `ImportException.unprocessable("PDF_TOO_COMPLEX", ...)`. `resource/ImportResource.java`: catch it, `WebApplicationException(message, 422)`.
- [ ] 2.4 `openspec/specs/shared-api/openapi.yaml`: add `PDF_TOO_COMPLEX` to the list of 422 codes in the description of `createBelegplanImportSession` (description only). Then `npm run contract:types` and `npm run contract:check` at the repo root; commit the regenerated types.
- [ ] 2.5 `docs/pilot-readiness/operations/CATALOG_REIMPORT.md`: one paragraph "PDF zu aufwendig" (what 422 `PDF_TOO_COMPLEX` means, limits, scratch disk need). If a scenario matrix or test inventory is required for new test classes, run `python3 scripts/ci/check_test_inventory.py` and add rows to `docs/engineering/routine/SCENARIO-MATRIX.md` as the guide says.

## 3. Final verification

- [ ] 3.1 `cd backend/indooro_server && ./mvnw -B test -Dtest='PdfImportService*Test,PdfBounds*Test,Belegplan*Test,PdfBombFixtures*,ImportResource*Test,ResourceAnnotationCoverageTest,LegacyWriteSecurityMatrixTest'` all green; run `PdfImportServiceBudgetTest` three times in a row (timing).
- [ ] 3.2 Root: `npm run contract:check`, `npm run contract:parity` (0 unknown), `npm run contract:breaking:static` (no new finding), `python3 scripts/ci/check_test_inventory.py`.
- [ ] 3.3 `npx -y @fission-ai/openspec@1.3.1 validate --all --strict`.
- [ ] 3.4 PR body: list limits, the chosen cache call from 0.2, and the heap measurement of the MEMORY scenario.
