## ADDED Requirements

### Requirement: PDF parsing uses a bounded stream cache
The backend SHALL parse every uploaded PDF (Belegplan import and `POST /api/import/pdf-to-json`) with a PDFBox stream cache that keeps decoded stream data out of the unbounded heap and caps its total size. It SHALL keep rejecting files over 10 MiB and documents over 50 pages before any text extraction.

#### Scenario: Inflate bomb stays within the cache cap
- **GIVEN** a generated PDF below 10 MiB whose compressed streams inflate to more than the scratch cap
- **WHEN** it is parsed with `parseDetailed`
- **THEN** a `PdfBudgetExceededException` with reason `MEMORY` is thrown
- **AND** the used heap after the call is not more than 64 MiB above the heap before it

#### Scenario: Page limit is checked before extraction
- **GIVEN** a generated PDF with 51 pages
- **WHEN** it is parsed
- **THEN** a `PdfInputException` is thrown and no page text was extracted

### Requirement: PDF parsing has a time and text budget
The backend SHALL stop parsing a PDF when the wall-clock budget (default 20 s), the text per page (default 200000 characters) or the total text (default 2000000 characters) is exceeded, and SHALL return to the caller within the budget plus 2 s even if PDFBox does not react to cancellation.

#### Scenario: Text volume over the cap
- **GIVEN** a generated PDF whose first page contains more than the per-page character cap
- **WHEN** it is parsed with limits of 1000 characters per page
- **THEN** a `PdfBudgetExceededException` with reason `TEXT` is thrown

#### Scenario: Time budget exceeded
- **GIVEN** a parse budget of 1 ms and a generated PDF of 50 pages with dense text
- **WHEN** it is parsed
- **THEN** a `PdfBudgetExceededException` with reason `TIME` is thrown within 10 s

#### Scenario: Damaged file returns within the budget
- **GIVEN** 10 MiB of bytes starting with `%PDF-1.7` followed by random data
- **WHEN** it is parsed with the default limits
- **THEN** the call ends within the budget plus 2 s with `PdfUnreadableException` or `PdfBudgetExceededException`

#### Scenario: Normal Belegplan is unaffected
- **GIVEN** the synthetic fixture with 600 products from `BelegplanFixtures`
- **WHEN** it is parsed with the default limits
- **THEN** the result equals the result before this change (same items, same report)

### Requirement: Budget violations answer 422 PDF_TOO_COMPLEX
The API SHALL answer a PDF that violates the memory, text or time budget with HTTP 422 and the message prefix `PDF_TOO_COMPLEX:` on `POST /api/stores/{storeId}/catalog/import-sessions/belegplan`, and with HTTP 422 on `POST /api/import/pdf-to-json`. The message SHALL NOT name which limit was hit, and no import session SHALL be created.

#### Scenario: Belegplan import of an over-budget PDF
- **GIVEN** an authorised admin and a PDF that exceeds the text cap
- **WHEN** the admin uploads it to the Belegplan endpoint
- **THEN** the response is 422 and `error` starts with `PDF_TOO_COMPLEX:`
- **AND** no import session row exists for the store

#### Scenario: Legacy conversion endpoint
- **GIVEN** an admin and the same PDF
- **WHEN** the admin posts it to `/api/import/pdf-to-json`
- **THEN** the response is 422

#### Scenario: Existing codes keep their status
- **GIVEN** an encrypted PDF, and a 51-page PDF
- **WHEN** each is uploaded to the Belegplan endpoint
- **THEN** the first answers 422 `PDF_UNREADABLE:`, the second 400
