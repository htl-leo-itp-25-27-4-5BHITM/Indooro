## Context

Call chain today: `BelegplanImportResource.create` reads the upload into a `byte[]` (at most 8 MiB by `CatalogImportBodyLimitFilter`, 14M by `quarkus.http.limits.max-body-size`), calls `BelegplanImportService.create`, which calls `PdfImportService.parseDetailed(byte[])` on the request thread. `parseDetailed` checks size, calls `Loader.loadPDF(pdfBytes)` (default cache: unlimited main memory), checks encryption and page count, and runs `PDFTextStripper.getText` page by page. `PdfInputException` (size, pages) becomes 400, `PdfUnreadableException` becomes 422 `PDF_UNREADABLE`. The legacy `importFromPdf` / `extractText` path (used by `ImportResource` and `PdfImportRunner`) has its own copy of the load and the page check.

A hostile file within the limits: (a) many `FlateDecode` streams with a huge inflate ratio, (b) a content stream with millions of `Tj` operators, (c) a broken xref that triggers the brute-force parser over 10 MiB, (d) 50 pages that each produce megabytes of text. None is bounded today.

## Goals / Non-Goals

Goals: bounded heap per parse, bounded wall-clock per parse, deterministic 422 for violations, no change of API shape, tests with generated PDFs.
Non-goals: a sandbox or separate process, async import jobs, limiting concurrent parses (see open question 2), changing existing limits.

## Decisions

1. **Stream cache: temp-file only.** Load through `Loader.loadPDF(bytes, "", null, null, IOUtils.createTempFileOnlyStreamCache())` (PDFBox 3.0.x; task 0.2 verifies the exact signature with `javap` against the pinned jar). Decoded stream data is written to a scratch file in `java.io.tmpdir` and removed at `doc.close()` (try-with-resources already exists). Alternatives: `createMemoryOnlyStreamCache` (today's behaviour, unbounded heap) and a mixed cache with a main-memory cap (`MemoryUsageSetting.setupMixed(maxMain, maxStorage)` style; a cap on storage fails with an `IOException` when exceeded, which is useful). Preferred: mixed with a small main-memory part (4 MiB) and a storage cap of 256 MiB if the pinned PDFBox offers it, else temp-file only plus the text caps. The storage cap exceeded is `PdfBudgetExceededException(MEMORY)`. The tmpdir in the container must be writable; Quarkus already writes uploads there (`file.uploadedFile()`), so no new requirement.
2. **Text caps.** `PdfParseBudget` counts characters in `writeString` of a `PDFTextStripper` subclass. `MAX_PAGE_CHARS = 200_000`, `MAX_TEXT_CHARS = 2_000_000`. A real Belegplan page is a few KiB; the largest synthetic fixture in `BelegplanFixtures` (600 products) is below 100 KiB. Exceeding either throws `PdfBudgetExceededException(TEXT)` from inside the stripper (an `IOException` wrapper is avoided: the exception is a `RuntimeException` and `parseDetailed` already rethrows its own types).
3. **Time budget, two layers.** `PARSE_BUDGET = 20 s`. (a) Cooperative: the same stripper subclass checks `System.nanoTime() > deadline` in `writeString` and `startPage`; the loop in `parseDetailed` checks it between pages. This stops the extraction promptly. (b) Hard: `parseDetailed` runs the body on a shared `ExecutorService` (fixed pool, 2 daemon threads named `pdf-parse-N`, bounded queue of 4, `AbortPolicy`) and waits with `Future.get(PARSE_BUDGET + 2 s)`. On `TimeoutException` it cancels the future (interrupt) and throws `PdfBudgetExceededException(TIME)`. The abandoned task still ends at its next cooperative check or when PDFBox returns; the pool bound limits how many such tasks exist. A full queue throws `PdfBudgetExceededException(BUSY)`; to keep the status table small it is 422 `PDF_TOO_COMPLEX` too, with the text "Zu viele PDF-Importe gleichzeitig, bitte spaeter erneut versuchen" (see open question 2). Alternative considered: `CompletableFuture.orTimeout` without a dedicated pool (uses the common pool, would starve other work); Quarkus `@Timeout` of SmallRye Fault Tolerance (new dependency, and it cannot interrupt PDFBox either).
4. **One shared code path.** `extractText` (legacy) and `parseDetailed` both call a private `loadBounded(byte[])` and a private `extractPages(PDDocument, PdfParseBudget)`; the duplicated page-count check moves there. The legacy `importFromPdf` keeps its signature; it gains the same budget. `parseDetailed` keeps its contract (`PdfInputException` size/pages, `PdfUnreadableException`), plus `PdfBudgetExceededException`.
5. **Error mapping.** `PdfBudgetExceededException extends RuntimeException` carries `Reason {TIME, TEXT, MEMORY, BUSY}`. `BelegplanImportService.create` catches it next to `PdfUnreadableException` and throws `ImportException.unprocessable("PDF_TOO_COMPLEX", "Das PDF ist zu aufwendig zu verarbeiten (Zeit-, Text- oder Speichergrenze). Bitte ein kleineres oder einfacheres PDF verwenden.")`. `ImportResource.convertPdfToJson` maps it to `WebApplicationException(message, 422)`. The text does not name the reason to the client (no probing aid); the reason goes to the log (`Logger.warnf`, no file name, no content) and to the audit entry counts if the failure path already audits (it does not today: no change). Alternative: 413 or 408. Rejected: 422 is already declared for the operation and the admin UI already shows 422 messages (`ApiClientError.payload`); a new status would change the contract.
6. **Configuration.** Constants in `PdfImportService` (package-private, like `MAX_PDF_BYTES`), overridable in tests through a package-private `PdfParseLimits` record passed to a second constructor; production uses `PdfParseLimits.DEFAULT`. No `application.properties` keys (smaller surface, no config-doc drift test to update); a team that needs other values changes the constants. Open question 3 asks whether config keys are wanted.

## Data shapes

`PdfParseLimits(long maxBytes, int maxPages, int maxPageChars, int maxTotalChars, Duration budget, long maxScratchBytes)`; `PdfParseBudget` (deadline, counters, `checkTime()`, `addChars(n)`). No JSON shape changes. `ParseReport` is unchanged.

## Error cases

| Case | Result |
|---|---|
| inflate bomb, scratch cap exceeded | 422 `PDF_TOO_COMPLEX` (MEMORY), no heap growth beyond the cache window |
| page or total text over cap | 422 `PDF_TOO_COMPLEX` (TEXT) |
| extraction over 20 s | 422 `PDF_TOO_COMPLEX` (TIME) |
| both parse threads busy and queue full | 422 `PDF_TOO_COMPLEX` (BUSY) |
| more than 50 pages / over 10 MiB | unchanged: 400 |
| damaged or encrypted | unchanged: 422 `PDF_UNREADABLE` |
| `OutOfMemoryError` | not caught; the existing `ApiThrowableExceptionMapper` answers 500. The point of the change is that the caps make it unreachable for files within the byte limit. |

## Risks

- Cancelling a PDFBox call does not stop it; only cooperative checks do. A pathological `Loader.loadPDF` (xref reconstruction) can run past the budget in the background; the pool bound (2 threads, queue 4) caps the damage and the next request gets BUSY instead of piling up. Mitigation test: a damaged file with 10 MiB of garbage must return within the budget plus margin.
- Temp-file cache needs disk: 256 MiB scratch cap per parse times 2 threads. Document in `CATALOG_REIMPORT.md` operations section (one sentence).
- Limits too low for a real retailer Belegplan: the defaults are about 20x the largest synthetic fixture; the first real PDF (EP-22 task 7.4, human) confirms. Failure mode is a clear 422, not a crash.
- Timing tests are flaky under load (see EP-103). Tests use a fake clock (`LongSupplier nanoTime` in `PdfParseBudget`) for the cooperative path and a 1 ms budget for the executor path, asserting only "422 within 10 s".

## Migration

None. No data, no Flyway, no contract shape.

## Open questions for the team

1. Is 20 s / 200 kB per page / 2 MB total / 256 MiB scratch the right default for the largest real Belegplan the team expects?
2. Concurrency: is a pool of 2 parse threads with 422 BUSY acceptable, or should concurrent imports queue instead (longer waits, no error)? Import is an admin action and rare.
3. Should the limits be configurable through `indooro.pdf.*` keys in `application.properties` (needs `docs` config drift entry) or stay constants?
4. Should `PDF_TOO_COMPLEX` later become a first-class `ApiErrorCode` value of the EP-50 envelope (append-only enum, contract change) or stay a message prefix like the other import codes?
