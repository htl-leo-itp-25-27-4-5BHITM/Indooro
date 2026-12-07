## Why

`PdfImportService` (`backend/indooro_server/src/main/java/at/htl/service/PdfImportService.java`) already limits the input to 10 MiB (`MAX_PDF_BYTES`) and 50 pages (`MAX_PDF_PAGES`), and the upload filter `CatalogImportBodyLimitFilter` limits the request body to 8 MiB. Verified by reading the code, these limits do not bound the work a small file can cause:

- `Loader.loadPDF(pdfBytes)` is called with the default stream cache (main memory, unlimited). A 10 MiB file whose compressed streams inflate to several hundred MiB (a "decompression bomb") is held in the heap. The page count is checked only after the whole document was loaded (`parseDetailed`, `extractText`).
- `PDFTextStripper.getText` has no deadline. Deeply nested content streams, huge numbers of tiny glyphs, or a damaged cross-reference table that PDFBox reconstructs can keep the request thread busy for minutes. The text is also unbounded: 50 pages can produce millions of lines, all kept in `List<String> pages` and then in `ParseReport`.
- Both callers run on the request thread: `BelegplanImportService.create` (Belegplan import, EP-22) and `ImportResource.convertPdfToJson` (legacy `POST /api/convert/pdf-to-json`). Admin only, but one hostile or merely broken file can pin a worker and memory for a whole store team.

Source: independent review of EP-22 (PR 366, comment "Non-blocking review follow-ups: PDF stream-cache/timeout limit") and the section "Found, not fixed" of the same PR. The existing tests `PdfImportServiceBoundsTest` (a 600-page and an oversize case) cover only the page and byte limits.

## What Changes

- Load every PDF with a bounded stream cache: `MemoryUsageSetting.setupMixed(4 MiB, 256 MiB).streamCache` of PDFBox 3.0.1 (package `org.apache.pdfbox.io`, artifact `pdfbox-io`, API verified with `javap`): decoded stream data goes to a scratch file after 4 MiB of heap, and the scratch is capped at 256 MiB in total. Today the default is unlimited main memory.
- Check the page count right after load and before any text extraction (already so; kept) and add three more limits: total extracted text (`MAX_TEXT_CHARS`), text per page (`MAX_PAGE_CHARS`), and a wall-clock budget (`PARSE_BUDGET`, default 20 s).
- Enforce the budget in two places: a cooperative deadline check inside a `PDFTextStripper` subclass (`writeString`, per page), and a hard bound through a small dedicated executor (`Future.get(timeout)`), so a load that never reaches the stripper still returns to the caller.
- A new exception `PdfBudgetExceededException` (reason: `TIME`, `TEXT`, `MEMORY`, `BUSY`) is mapped to HTTP 422 with the code `PDF_TOO_COMPLEX` in the existing `CODE: text` message form (same family as `PDF_UNREADABLE`, produced by `ImportException.unprocessable`). The legacy `POST /api/convert/pdf-to-json` answers 422 with the same text. No new path, no new field; the legacy operation `convertPdfToJson` gains a documented `422` response.
- Limits are plain constants plus a package-private `PdfParseLimits` record and an injectable clock, so tests can use tiny values. No `application.properties` keys (design decision 6).
- Tests with generated PDFs only (no external file): a content stream of many glyphs, a many-page file, a compressed repetitive stream, and a damaged file.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `pdf-catalog-import`: ADDED requirements "PDF parsing uses a bounded stream cache", "PDF parsing has a time and text budget", "Budget violations answer 422 PDF_TOO_COMPLEX". (`openspec/specs/pdf-catalog-import/spec.md` has no requirement for parser limits; the limits of 10 MiB and 50 pages are today only code and the OpenAPI description. The same limits are restated in the first ADDED requirement so that they are covered by a spec.)

## Impact

- Backend files: `service/PdfImportService.java` (loader call, stripper subclass, budget), new `service/PdfBudgetExceededException.java`, new `service/PdfParseBudget.java` (deadline and counters, package-private), `admin/catalogimport/belegplan/BelegplanImportService.java` (one catch clause), `resource/ImportResource.java` (one catch clause), no `config/` change. Tests: new `service/PdfImportServiceBudgetTest.java`, additions to `admin/catalogimport/BelegplanImportServiceTest.java` and `resource/admin/BelegplanImportResourceTest.java`, new `resource/PdfBudgetResourceTest.java` (legacy endpoint with `@InjectMock PdfImportService`; `PdfBoundsResourceTest` stays untouched).
- API: no shape change. The new code `PDF_TOO_COMPLEX` is a message prefix (as `PDF_UNREADABLE`), status 422, already declared for `createBelegplanImportSession` (`ValidationFailed`). Two edits in `openspec/specs/shared-api/openapi.yaml`: the description of `createBelegplanImportSession` names the new code, and `convertPdfToJson` (path `/api/convert/pdf-to-json`, today only 200/400/401/403/500) gets `"422": { $ref: "#/components/responses/ValidationFailed" }` (additive, not breaking). Shared gates: the contract lane rule (one contract change at a time; the edit is a description line), `npm run contract:check`, `contract:types:check`, `contract:mobile:check`, `contract:parity` (0 unknown operations; it runs `OpenApiExportTest`, so it needs a Maven build), `contract:breaking:static` (an added response and a description are not breaking; expected no R-rule hit, a task checks it; `api/openapi/oasdiff-accepted-breaking.txt` is not touched), and the error model of EP-50 `unify-api-error-model` (merged-open-human-tasks): the response goes through `ApiWebApplicationExceptionMapper` / `ApiProblems` as every `ImportException`, so the body keeps `error` (message with the `PDF_TOO_COMPLEX:` prefix) and `status`. Nothing is added to `ApiErrorCode` (the enum is for status-derived codes; import codes live in the message prefix, as for EP-15 and EP-22). Whether `PDF_TOO_COMPLEX` should become a first-class `code` is an open question in design.md, not decided here.
- Migrations: none. Dependencies: none (PDFBox 3.0.1 stays; the temp-file cache is in the same artifact). Depends on EP-22 (merged).
- Shared files that can conflict: `openapi.yaml` (one description, one added response; `contract:types:check` fails until `admin-ui/src/api/generated/schema.d.ts` and the two `backend/indooro_server/src/main/resources/META-INF/resources/{admin,customer}/types/api.d.ts` are regenerated with `npm run contract:types`; `contract:mobile:check` is expected unchanged because both operations are admin-only, a task verifies it); `PdfImportService.java` is also touched by EP-99 `fix-pdf-export-long-product-ids` (merged) and could be touched by any later Belegplan change. EP-45 `add-offers-and-promotion-placements` (in progress) names none of these files; no overlap, only the shared `openapi.yaml`.
- Cloud class 1 (all tests run on Linux with `./mvnw -B test -Dtest=...` in `backend/indooro_server`).
- Not in this change: OCR or any image rendering (the parser never renders), a global request timeout for other endpoints, an async job queue for imports (a 422 after at most the budget is enough for 10 MiB / 50 pages), antivirus or content scanning, changes to `PdfExportService`, changes to the 10 MiB, 50 page and 8 MiB limits, and the admin-ui (it already shows the message of a 422).
