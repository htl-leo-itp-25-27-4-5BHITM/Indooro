## ADDED Requirements

### Requirement: PDF parsing uses a bounded stream cache
The backend SHALL parse every uploaded PDF (Belegplan import and `POST /api/import/pdf-to-json`) with a PDFBox stream cache that keeps decoded stream data out of the unbounded heap and caps its total size. It SHALL keep rejecting files over 10 MiB and documents over 50 pages before any text extraction.

#### Scenario: Decoded page content over the cap is rejected before extraction
- **GIVEN** generated PDFs below 2 MiB on disk whose deflate-compressed page content stream (or a form XObject reachable from the page) inflates to 200 MiB of repeated `q Q ` or of repeated text operators without font
- **WHEN** each is parsed with `parseDetailed` or `importFromPdf` and the default limits (32 MiB decoded per page, 128 MiB per document)
- **THEN** a `PdfBudgetExceededException` with reason `MEMORY` is thrown, without decoding the stream into the heap
- **AND** a decoded total over the document cap across several pages, and a 2 MiB stream of unbalanced `q` (graphics-state stack over 256), are `MEMORY` too

#### Scenario: Self-referencing or deeply chained forms are rejected
- **GIVEN** a generated PDF whose form XObject references itself in its resources with 5 MiB of `/F Do ` content, and another with 16 distinct nested forms of 3 MiB each
- **WHEN** each is parsed with the default limits
- **THEN** a `PdfBudgetExceededException` with reason `MEMORY` is thrown (cycle, or decoded total over the page cap)

#### Scenario: Large legitimate stream below the cap is parsed
- **GIVEN** a generated PDF whose page content stream inflates to 20 MiB of zero bytes
- **WHEN** it is parsed with the default limits
- **THEN** the parse ends without exception and without text, and no temporary scratch file of the parse is left in `java.io.tmpdir`

#### Scenario: Millions of tiny text operators hit the text cap early
- **GIVEN** a generated PDF with 2 MiB of repeated `BT /F1 1 Tf (A) Tj ET ` and a page cap of 5000 characters
- **WHEN** it is parsed
- **THEN** a `PdfBudgetExceededException` with reason `TEXT` is thrown (characters are counted per glyph, not when the page text is written)

#### Scenario: Scratch cap overflow maps to MEMORY
- **GIVEN** an `IOException` whose cause chain contains "Maximum allowed scratch file memory exceeded."
- **WHEN** the service classifies it
- **THEN** it is treated as a memory budget violation (`PdfBudgetExceededException` with reason `MEMORY`)

#### Scenario: Page limit is checked before extraction
- **GIVEN** a generated PDF with 51 pages
- **WHEN** it is parsed
- **THEN** a `PdfInputException` is thrown (the existing 600-page case of `PdfImportServiceBoundsTest` stays green)

### Requirement: PDF parsing has a time and text budget
The backend SHALL stop parsing a PDF when the wall-clock budget (default 20 s), the text per page (default 200000 characters) or the total text (default 2000000 characters) is exceeded, and SHALL return to the caller within the budget plus 2 s even if PDFBox does not react to cancellation.

#### Scenario: Text volume over the cap
- **GIVEN** a generated PDF whose first page contains more than the per-page character cap
- **WHEN** it is parsed with limits of 1000 characters per page
- **THEN** a `PdfBudgetExceededException` with reason `TEXT` is thrown

#### Scenario: Time budget exceeded (cooperative)
- **GIVEN** a generated PDF of 5 pages with text and a clock that advances by the whole budget on every reading
- **WHEN** it is parsed
- **THEN** a `PdfBudgetExceededException` with reason `TIME` is thrown, independent of the machine speed

#### Scenario: Hard time bound when the parser does not return
- **GIVEN** a parse body that blocks and a budget of 50 ms with a grace of 50 ms
- **WHEN** it is run through the bounded executor
- **THEN** a `PdfBudgetExceededException` with reason `TIME` is thrown after the grace and the blocked task was cancelled

#### Scenario: Body that ignores the interrupt
- **GIVEN** a pool of one thread without queue and a body that swallows interrupts
- **WHEN** it times out and a second call follows while the first body is still running
- **THEN** the first call throws `TIME` and the second `BUSY`

#### Scenario: Parser pool exhausted
- **GIVEN** a pool of one thread without queue whose thread is blocked
- **WHEN** a second parse is started
- **THEN** a `PdfBudgetExceededException` with reason `BUSY` is thrown immediately

#### Scenario: Damaged file returns within the budget
- **GIVEN** 10 MiB of bytes starting with `%PDF-1.7` followed by random data
- **WHEN** it is parsed with the default limits
- **THEN** the call ends within 30 s (loose upper bound, `assertTimeoutPreemptively`) with `PdfUnreadableException` or `PdfBudgetExceededException`, never with another exception

#### Scenario: Normal Belegplan is unaffected
- **GIVEN** the synthetic fixture with 600 products from `BelegplanFixtures`
- **WHEN** it is parsed with the default limits
- **THEN** the items and the report match the assertions of `PdfImportServiceDetailedTest` (that test stays unchanged and green)

#### Scenario: A budget violation is not reported as unreadable
- **GIVEN** a generated PDF that exceeds the text cap
- **WHEN** it is parsed with `parseDetailed`
- **THEN** the exception is `PdfBudgetExceededException`, not `PdfUnreadableException`

### Requirement: Budget violations answer 422 PDF_TOO_COMPLEX
The API SHALL answer a PDF that violates the memory, text or time budget with HTTP 422 and the message prefix `PDF_TOO_COMPLEX:` on `POST /api/stores/{storeId}/catalog/import-sessions/belegplan`, and with HTTP 422 on `POST /api/convert/pdf-to-json`. The message SHALL NOT name which limit was hit, and no import session SHALL be created.

#### Scenario: Belegplan import of an over-budget PDF
- **GIVEN** a parser that throws `PdfBudgetExceededException`
- **WHEN** `BelegplanImportService.create` is called
- **THEN** an `ImportException` with status 422 and code `PDF_TOO_COMPLEX` is thrown and no import session exists in the store
- **AND** the HTTP layer answers 422 with `error` starting with `PDF_TOO_COMPLEX:`

#### Scenario: Legacy conversion endpoint
- **GIVEN** an admin and a parser that throws `PdfBudgetExceededException`
- **WHEN** the admin posts a PDF to `/api/convert/pdf-to-json`
- **THEN** the response is 422

#### Scenario: Existing codes keep their status
- **GIVEN** an encrypted PDF, and a 51-page PDF
- **WHEN** each is uploaded to the Belegplan endpoint
- **THEN** the first answers 422 `PDF_UNREADABLE:`, the second 400
