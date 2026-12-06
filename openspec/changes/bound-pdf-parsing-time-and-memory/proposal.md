## Why

`PdfImportService` (`backend/indooro_server/src/main/java/at/htl/service/PdfImportService.java`) already limits the input to 10 MiB (`MAX_PDF_BYTES`) and 50 pages (`MAX_PDF_PAGES`), and the upload filter `CatalogImportBodyLimitFilter` limits the request body to 8 MiB. Verified by reading the code, these limits do not bound the work a small file can cause:

- `Loader.loadPDF(pdfBytes)` is called with the default stream cache (main memory, unlimited). A 10 MiB file whose compressed streams inflate to several hundred MiB (a "decompression bomb") is held in the heap. The page count is checked only after the whole document was loaded (`parseDetailed`, `extractText`).
- `PDFTextStripper.getText` has no deadline. Deeply nested content streams, huge numbers of tiny glyphs, or a damaged cross-reference table that PDFBox reconstructs can keep the request thread busy for minutes. The text is also unbounded: 50 pages can produce millions of lines, all kept in `List<String> pages` and then in `ParseReport`.
- Both callers run on the request thread: `BelegplanImportService.create` (Belegplan import, EP-22) and `ImportResource.convertPdfToJson` (legacy `POST /api/import/pdf-to-json`). Admin only, but one hostile or merely broken file can pin a worker and memory for a whole store team.

Source: independent review of EP-22 (PR 366, comment "Non-blocking review follow-ups: PDF stream-cache/timeout limit") and the section "Found, not fixed" of the same PR. The existing tests `PdfImportServiceBoundsTest` (a 600-page and an oversize case) cover only the page and byte limits.

## What Changes

- Load every PDF with a bounded stream cache: the temp-file backed cache of PDFBox (decoded stream data goes to a scratch file, the heap only holds a small window) instead of unlimited main memory, plus a cap on the scratch size.
- Check the page count right after load and before any text extraction (already so; kept) and add three more limits: total extracted text (`MAX_TEXT_CHARS`), text per page (`MAX_PAGE_CHARS`), and a wall-clock budget (`PARSE_BUDGET`, default 20 s).
- Enforce the budget in two places: a cooperative deadline check inside a `PDFTextStripper` subclass (`writeString`, per page), and a hard bound through a small dedicated executor (`Future.get(timeout)`), so a load that never reaches the stripper still returns to the caller.
- A new exception `PdfBudgetExceededException` (reason: `TIME`, `TEXT`, `MEMORY`) is mapped to HTTP 422 with the code `PDF_TOO_COMPLEX` in the existing `CODE: text` message form (same family as `PDF_UNREADABLE`). The legacy `pdf-to-json` endpoint answers 422 with the same text. No new path, no new field, no new status.
- Limits are plain constants with optional overrides by `indooro.pdf.*` config keys read through the `at/htl/config` pattern already used for other limits (default values are the contract; the keys exist so tests can use tiny values).
- Tests with generated PDFs only (no external file): a content stream of many glyphs, a many-page file, a compressed repetitive stream, and a damaged file.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `pdf-catalog-import`: ADDED requirements "PDF parsing uses a bounded stream cache", "PDF parsing has a time and text budget", "Budget violations answer 422 PDF_TOO_COMPLEX". (`openspec/specs/pdf-catalog-import/spec.md` has no requirement for parser limits; the limits of 10 MiB and 50 pages are today only code and the OpenAPI description. The same limits are restated in the first ADDED requirement so that they are covered by a spec.)

## Impact

- Backend files: `service/PdfImportService.java` (loader call, stripper subclass, budget), new `service/PdfBudgetExceededException.java`, new `service/PdfParseBudget.java` (deadline and counters, package-private), `admin/catalogimport/belegplan/BelegplanImportService.java` (one catch clause), `resource/ImportResource.java` (one catch clause), optionally `config/` for the override keys. Tests: new `service/PdfImportServiceBudgetTest.java`, additions to `admin/catalogimport/BelegplanImportServiceTest.java` and `resource/admin/BelegplanImportResourceTest.java`.
- API: no shape change. The new code `PDF_TOO_COMPLEX` is a message prefix (as `PDF_UNREADABLE`), status 422, already declared for the operation. Only the description text of `createBelegplanImportSession` in `openspec/specs/shared-api/openapi.yaml` names the new code. Shared gates: the contract lane rule (one contract change at a time; the edit is a description line), `npm run contract:check`, `contract:types:check`, `contract:mobile:check`, `contract:parity` (the operation stays known, 0 unknown), `contract:breaking:static` (description-only change, no R-rule hit; `api/openapi/oasdiff-accepted-breaking.txt` is not touched), and the error model of EP-50 `unify-api-error-model` (merged-open-human-tasks): the response goes through `ApiWebApplicationExceptionMapper` / `ApiProblems` as every `ImportException`, so the body keeps `error` (message with the `PDF_TOO_COMPLEX:` prefix) and `status`. Nothing is added to `ApiErrorCode` (the enum is for status-derived codes; import codes live in the message prefix, as for EP-15 and EP-22). Whether `PDF_TOO_COMPLEX` should become a first-class `code` is an open question in design.md, not decided here.
- Migrations: none. Dependencies: none (PDFBox 3.0.1 stays; the temp-file cache is in the same artifact). Depends on EP-22 (merged).
- Shared files that can conflict: `openapi.yaml` (description line only; the generated types carry the description, so `admin-ui/src/api/generated/schema.d.ts` and the two `api.d.ts` change by that line when regenerated); `PdfImportService.java` is also touched by EP-99 `fix-pdf-export-long-product-ids` (merged) and could be touched by any later Belegplan change. EP-45 `add-offers-and-promotion-placements` (in progress) names none of these files; no overlap, only the shared `openapi.yaml`.
- Cloud class 1 (all tests run on Linux with `./mvnw -B test -Dtest=...`).
- Not in this change: OCR or any image rendering (the parser never renders), a global request timeout for other endpoints, an async job queue for imports (a 422 after at most the budget is enough for 10 MiB / 50 pages), antivirus or content scanning, changes to `PdfExportService`, changes to the 10 MiB, 50 page and 8 MiB limits, and the admin-ui (it already shows the message of a 422).
