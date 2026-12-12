# pdf-catalog-import Specification

## Purpose
Defines PDF catalog ingestion: the admin-only legacy conversion utility (`POST /api/convert/pdf-to-json`, `PdfImportService`) and the Belegplan import into a reviewable catalogue import session (`BelegplanImportService` in `backend/indooro_server/src/main/java/at/htl/admin/catalogimport/belegplan/`), including text-layer input, parse reports, validation, parsing limits, layout mapping fields and audit. Production ingestion without operator review stays out of scope.
## Requirements
### Requirement: PDF import is a planned catalog ingestion capability
The system SHALL treat supermarket PDF catalog import as a staged capability. Current code may convert supported text-layer PDFs to JSON-like product data through utility endpoints, and a Belegplan PDF MAY be turned into a reviewable catalogue import session (`POST /api/stores/{storeId}/catalog/import-sessions/belegplan`) that writes nothing until the operator applies it. Fully automated production ingestion into the active catalog without that review remains planned unless a future change verifies validation, review, persistence, rollback, and audit behavior. Documentation of the current runtime SHALL NOT describe PDF import as fully automated production catalog ingestion until an implementation change has added and verified it. A change that implements production catalog import from PDFs without operator review SHALL refine the unanswered parser, review, validation, persistence, rollback and audit details in its proposal before coding. Both sentences are documentation and proposal rules, checked in review.

#### Scenario: Current PDF conversion is used
- **GIVEN** a supported text-layer PDF is uploaded to the current conversion utility
- **WHEN** the backend parses the PDF successfully
- **THEN** it can return extracted product-like JSON data without claiming the active catalog was updated

#### Scenario: Belegplan session is created
- **GIVEN** a store with an ACTIVE layout and a supported Belegplan PDF
- **WHEN** the PDF is uploaded to the Belegplan session route
- **THEN** an import session in status OPEN with a diff and a parse report is returned and no product document was written or removed

### Requirement: Digital text-layer PDFs are the first supported input
The PDF import pipeline (the Belegplan import session and the legacy conversion utility) SHALL first target digital PDFs with extractable text layers before relying on OCR-heavy image extraction.

#### Scenario: Text-layer PDF is provided
- **GIVEN** the PDF import/export capability is being evaluated
- **WHEN** a supported digital PDF with extractable text is imported
- **THEN** the pipeline can extract product text without OCR as the primary mechanism

#### Scenario: Scanned image PDF is provided
- **GIVEN** the PDF import/export capability is being evaluated
- **WHEN** a scanned image-only PDF is provided before OCR support is specified
- **THEN** the pipeline must reject it or mark it unsupported rather than silently producing low-confidence data

### Requirement: PDF import produces structured JSON before persistence
The PDF import pipeline (the Belegplan import session and the legacy conversion utility) SHALL produce a structured JSON representation of extracted products before writing product data to backend persistence or OpenSearch.

#### Scenario: PDF extraction succeeds
- **GIVEN** the PDF import/export capability is being evaluated
- **WHEN** product rows are extracted from a PDF
- **THEN** the pipeline writes or exposes structured JSON containing the extracted product fields and mapping information before import into the catalog index

#### Scenario: Extracted data requires review
- **GIVEN** the PDF import/export capability is being evaluated
- **WHEN** extraction confidence or mapping quality is insufficient
- **THEN** the JSON output can be reviewed or rejected before catalog persistence

### Requirement: Half imports are avoided
The PDF import pipeline (the Belegplan import session and the legacy conversion utility) SHALL avoid partial half-imports that leave product catalog data in an inconsistent state.

#### Scenario: Import fails during validation
- **GIVEN** the PDF import/export capability is being evaluated
- **WHEN** extracted products fail validation before persistence
- **THEN** no partially validated product set is published as the active catalog data

#### Scenario: Import fails during persistence
- **GIVEN** the PDF import/export capability is being evaluated
- **WHEN** persistence fails after extraction
- **THEN** the system must preserve enough status or logs to determine whether any catalog data was written and how to recover safely

### Requirement: Imported products preserve layout mapping fields
The PDF import pipeline (the Belegplan import session and the legacy conversion utility) SHALL preserve or derive the product fields needed by Indooro search and location mapping, including product name, price where available, category or category code where available, and layout code where available.

#### Scenario: PDF contains layout code
- **GIVEN** the PDF import/export capability is being evaluated
- **WHEN** a product row includes a layout/location code
- **THEN** the structured JSON output preserves that code for later layout mapping

#### Scenario: PDF lacks layout code
- **GIVEN** the PDF import/export capability is being evaluated
- **WHEN** a product row lacks layout/location information
- **THEN** the output marks the location as unresolved instead of inventing one

### Requirement: PDF imports are auditable
The PDF import pipeline (the Belegplan import session and the legacy conversion utility) SHALL record import actions, failures, and operator-relevant status in a way that can be audited or diagnosed.

#### Scenario: Import completes
- **GIVEN** the PDF import/export capability is being evaluated
- **WHEN** a PDF import completes successfully
- **THEN** the system records enough metadata to identify source, time, result count, and operator or automation context where available

#### Scenario: Import fails
- **GIVEN** the PDF import/export capability is being evaluated
- **WHEN** a PDF import fails
- **THEN** the system records enough error detail for an operator or developer to diagnose the failure without exposing sensitive data through public routes

### Requirement: Email/PDF delivery assumptions remain explicit
The system SHALL treat product data delivered by email/PDF or similar periodic documents as an ingestion source assumption, not as a guaranteed real-time inventory feed.

#### Scenario: Product changes between PDFs
- **GIVEN** the PDF import/export capability is being evaluated
- **WHEN** products change before the next delivered document is imported
- **THEN** the system does not promise real-time inventory correctness from the PDF pipeline alone

#### Scenario: Future real-time integration is requested
- **GIVEN** the PDF import/export capability is being evaluated
- **WHEN** a future change proposes live ERP/POS integration
- **THEN** it must be specified as a separate integration capability rather than a small extension of PDF import

### Requirement: PDF conversion endpoint returns JSON before persistence
The backend SHALL expose current PDF-to-JSON conversion as an admin-only utility behavior that returns extracted product rows before any catalog persistence step, and SHALL reject request bodies larger than 10 MB.

#### Scenario: PDF file is uploaded
- **GIVEN** an admin uploads a multipart PDF file to `/api/convert/pdf-to-json`
- **WHEN** the file exists and parsing succeeds
- **THEN** the backend returns JSON containing extracted id, name, and layout code fields where available

#### Scenario: No file is uploaded
- **GIVEN** the conversion endpoint receives no usable file from an admin
- **WHEN** the request is processed
- **THEN** the backend returns a bad-request response

#### Scenario: Anonymous upload
- **GIVEN** no authenticated session
- **WHEN** a client uploads a PDF to `/api/convert/pdf-to-json`
- **THEN** the backend responds with HTTP 401 without parsing the file

#### Scenario: Oversized upload
- **GIVEN** an admin uploads a 25 MB file
- **WHEN** the request is received
- **THEN** the backend responds with HTTP 413

### Requirement: Text-layer extraction is the current parser path
The current PDF conversion utility SHALL rely on extractable text from PDFBox-style parsing and SHALL NOT silently promise OCR for scanned/image-only PDFs.

#### Scenario: Text is extractable
- **GIVEN** the PDF contains a text layer matching the expected belegplan patterns
- **WHEN** the conversion utility parses it
- **THEN** rows can be extracted into structured items

#### Scenario: PDF is scanned image only
- **GIVEN** a scanned image PDF lacks extractable text
- **WHEN** the current conversion utility processes it
- **THEN** it returns no reliable extracted products or an error instead of fabricating data

### Requirement: Belegplan PDF export is separate from import
The backend SHALL keep PDF export from product JSON separate from PDF import/conversion so agents do not confuse generated belegplan PDFs with source ingestion documents.

#### Scenario: Export endpoint is called
- **GIVEN** a client supplies product JSON to `/api/export/pdf`
- **WHEN** PDF generation succeeds
- **THEN** the backend returns a generated PDF document

#### Scenario: Import pipeline is discussed
- **GIVEN** the export endpoint exists
- **WHEN** a future change discusses production ingestion from delivered PDFs
- **THEN** it must not treat export behavior as proof that external PDF import is production-ready

### Requirement: Exported Belegplan keeps product ids readable up to the largest Integer

The Belegplan PDF written by the export SHALL draw the product id in a column that is wide enough for every positive `Integer` value (up to ten digits, `2147483647`) and leaves a visible gap to the article name, so that text extraction returns the id, the article name and the layout code of each product as separate words in the order of the list columns. A product SHALL NOT be lost or altered by a PDF export followed by a PDF import because of the number of digits of its id.

#### Scenario: Ten-digit id is exported next to its name

- **GIVEN** a product with id `2147483647`, name `Milch` and layout code `310/1/1/1`
- **WHEN** the backend generates the Belegplan PDF and extracts its text
- **THEN** the text contains the line `B1-P1 2147483647 Milch 310/1/1/1` (single spaces, no characters of the name inside the id)

#### Scenario: Eight-digit id does not touch the name

- **GIVEN** a product with id `10000000`, name `a` and layout code `1/1/1/1`
- **WHEN** the backend generates the Belegplan PDF and extracts its text
- **THEN** the text contains the line `B1-P1 10000000 a 1/1/1/1`

#### Scenario: Widest importable layout code stays on the page

- **GIVEN** the code column of the exported list on the A4 landscape page
- **WHEN** the width of the string `999999999/999/50/50` in Courier 9 pt is added to the left edge of the code column
- **THEN** the sum is not larger than the page width

#### Scenario: Column geometry keeps a gap for the widest id

- **GIVEN** the id column and the name column of the exported list
- **WHEN** the width of the string `2147483647` in Helvetica 9 pt is compared with the distance between the two columns
- **THEN** the distance is at least that width plus 5 pt

### Requirement: PDF import accepts product ids of up to ten digits

The PDF import SHALL recognise a Belegplan item line whose product id has one to ten digits. An id that does not fit into an `Integer` SHALL NOT drop the item: the item is returned with a null id. An id of more than ten digits SHALL still not match, and the line parser SHALL still finish in bounded time for very long digit sequences.

#### Scenario: Largest Integer id is imported

- **GIVEN** the text line `B1-P1 2147483647 Milch 1/1/1/1`
- **WHEN** the importer parses the extracted text
- **THEN** it returns one item with id `2147483647`, name `Milch` and layout code `1/1/1/1`

#### Scenario: Ten-digit id above Integer.MAX_VALUE keeps the item

- **GIVEN** the text line `B1-P1 9999999999 Milch 1/1/1/1`
- **WHEN** the importer parses the extracted text
- **THEN** it returns one item with a null id, name `Milch` and layout code `1/1/1/1`

#### Scenario: Eleven-digit id is not an item line

- **GIVEN** the text line `B1-P1 12345678901 Milch 1/1/1/1`
- **WHEN** the importer parses the extracted text
- **THEN** it returns no item for that line

#### Scenario: Export and import round trip over the whole id range

- **GIVEN** any list of products with unique layout codes, positive `Integer` ids up to `2147483647`, names of at most 27 characters and layout codes inside the export limits
- **WHEN** the backend exports them to a PDF and imports that PDF
- **THEN** the imported items have the same layout codes, the same names and the same ids as the products

### Requirement: Legacy conversion keeps item lines above the first header
The legacy conversion (`POST /api/convert/pdf-to-json`, `PdfImportService.parseExtractedText`) SHALL parse item lines that stand above the first `BELEGPLAN: KATEGORIE n - METER m` header with category `?` and meter `?`, the same values it uses for text without any header, and SHALL NOT drop them silently. It SHALL return the same set of layout codes as the detailed parser for the same text (the legacy conversion still keeps one product per layout code). The response shape SHALL NOT change.

#### Scenario: Items above the first header are kept
- **GIVEN** the extracted text `B1-P1 11 Milch 1/2/1/1` followed by `BELEGPLAN: KATEGORIE 1 - METER 2` and `B1-P2 12 Brot 1/2/1/2`
- **WHEN** the legacy conversion parses it
- **THEN** it returns two products, `11 Milch 1/2/1/1` first and `12 Brot 1/2/1/2` second

#### Scenario: Legacy and detailed parser agree
- **GIVEN** the same text
- **WHEN** both `parseExtractedText` and `parseDetailedPages` parse it
- **THEN** both return the layout codes `1/2/1/1` and `1/2/1/2`

#### Scenario: A layout code above and below the first header
- **GIVEN** the code `1/2/1/1` appears above the first header (name `A`) and below it (name `B`)
- **WHEN** the legacy conversion parses the text
- **THEN** it returns one product for that code, with name `A` (first in document order)

#### Scenario: Text without lead items is unchanged
- **GIVEN** text that starts with a header and has no item lines above it
- **WHEN** the legacy conversion parses it
- **THEN** the result equals the result before this change

### Requirement: Belegplan upload creates an import session with a parse report
`POST /api/stores/{storeId}/catalog/import-sessions/belegplan` SHALL accept a multipart request with a PDF `file` (at most 10 MB and 50 pages) and an optional `prices` CSV (at most 256 KiB), for the roles and store scope of the catalogue import sessions (HTTP 401 without login, 403 outside the scope). It SHALL parse the PDF, map every recognised item line to one import row, create a catalogue import session whose rows are validated and classified by the same planner as CSV rows, and return the session and a parse report. The PDF itself SHALL NOT be stored; only its SHA-256 and the report.

#### Scenario: Synthetic Belegplan round trip
- **GIVEN** a PDF generated by `PdfExportService` from 40 synthetic products that exist in the store with the same names and layout codes
- **WHEN** it is uploaded to the Belegplan session route
- **THEN** the session summary shows 40 UNCHANGED, 0 NEW, 0 CHANGED and the report shows the same number of recognised item lines

#### Scenario: Same file again while the session is open
- **GIVEN** an OPEN session created from a PDF and price list
- **WHEN** the identical PDF and price list are uploaded again
- **THEN** the response is HTTP 200 with the existing session and no second session exists

#### Scenario: Manager of another store
- **WHEN** a store manager without scope for the store uploads a Belegplan
- **THEN** the response is HTTP 403 and nothing is stored

#### Scenario: Oversized file
- **WHEN** the PDF is larger than 10 MB or has more than 50 pages
- **THEN** the response is HTTP 400 with the existing limit text and no session exists

### Requirement: Parse report accounts for every line it did not turn into a product
The parse report SHALL contain the number of pages, recognised item lines, the headers found (category, meter, page, item count), the number of unparsed item lines (trimmed lines that start with `B<digits>-P<digits>` but do not match the item pattern) with at most 200 of them listed (page, line, text cut to 80 characters), the number of items outside any header, the duplicate layout codes and the number of inconsistent items. The parser used for the session SHALL NOT drop items with an already seen layout code.

#### Scenario: Damaged item line
- **GIVEN** a Belegplan text where the line `B2-P1 17 Testprodukt` has lost its layout code
- **WHEN** the PDF is processed
- **THEN** `unparsedItemLines` is 1 and the ignored list contains the page, line number and the text of that line

#### Scenario: Two products on one layout code
- **GIVEN** two item lines with layout code `310/2/1/2` and different ids
- **WHEN** the PDF is processed
- **THEN** both become rows, and `duplicateLayoutCodes` lists `310/2/1/2` with count 2

#### Scenario: Existing conversion endpoint unchanged
- **GIVEN** the same PDF with two products on one layout code
- **WHEN** it is posted to `/api/convert/pdf-to-json`
- **THEN** the response is as before this change (first item per layout code only)

### Requirement: Unsupported PDFs are rejected with a reason
The Belegplan route SHALL answer HTTP 422 with `PDF_UNREADABLE` when the file cannot be loaded or is encrypted, `PDF_NO_TEXT_LAYER` when no page has extractable text, `BELEGPLAN_NO_ITEMS` when text exists but no item line matches (the report SHALL be part of the response), and `TOO_MANY_ROWS` above 10 000 items. It SHALL NOT create a session and SHALL NOT perform OCR in any of these cases.

#### Scenario: Image-only PDF
- **GIVEN** a PDF page without any text
- **WHEN** it is uploaded
- **THEN** the response is HTTP 422 with `PDF_NO_TEXT_LAYER` and a German text that names scans and missing OCR support, and no session exists

#### Scenario: Different document type
- **GIVEN** a text-layer PDF that contains only a two-column list of layout codes and no item lines
- **WHEN** it is uploaded
- **THEN** the response is HTTP 422 with `BELEGPLAN_NO_ITEMS` and the report lists the lines that were seen

#### Scenario: Not a PDF
- **WHEN** a file with PDF content type but arbitrary bytes is uploaded
- **THEN** the response is HTTP 422 with `PDF_UNREADABLE`

### Requirement: Items are checked against their header and position marker
For every item that lies inside a `BELEGPLAN: KATEGORIE n - METER m` block the importer SHALL compare the first two parts of the layout code with `n` and `m` as integers and parts three and four with the level and position of the `B<level>-P<position>` marker. A difference SHALL turn the item into a REJECTED row with the code `BELEGPLAN_HEADER_MISMATCH` or `BELEGPLAN_POS_MISMATCH`; an item outside any header SHALL be REJECTED with `BELEGPLAN_NO_HEADER`. Each text SHALL name the line and both compared values. A rejected row SHALL keep its id so that the product is not classified MISSING.

#### Scenario: Wrong meter in the code
- **GIVEN** an item under the header `KATEGORIE 310 - METER 2` with layout code `310/3/1/2`
- **WHEN** the session is created
- **THEN** the row is REJECTED with `BELEGPLAN_HEADER_MISMATCH` and the text mentions `310/2` and `310/3`

#### Scenario: Position marker disagrees
- **GIVEN** an item `B2-P1 17 Testprodukt 310/2/1/1`
- **WHEN** the session is created
- **THEN** the row is REJECTED with `BELEGPLAN_POS_MISMATCH`

#### Scenario: Rejected product is not removed
- **GIVEN** a store product with id 17 and a Belegplan whose row for id 17 is REJECTED by a consistency check
- **WHEN** the session is created with removal of missing products
- **THEN** product 17 is not classified MISSING

### Requirement: Prices are never invented
The importer SHALL set the price of a row from the optional price list entry for the id, otherwise from the price of the store's existing product with that id, and otherwise leave it empty so that the catalogue validation rejects the row with `PRICE_MISSING`. It SHALL NOT use a default price. Price list lines that are not valid SHALL be listed in the report and ignored.

#### Scenario: Known product keeps its price
- **GIVEN** a store product 17 with price 1.99 and a Belegplan item with id 17 on a new shelf
- **WHEN** the session is created without a price list
- **THEN** the row is CHANGED with price 1.99 and the new layout code, and `before` shows the old layout code

#### Scenario: New product without price
- **GIVEN** a Belegplan item with an id that is not in the store and no price list entry
- **WHEN** the session is created
- **THEN** the row is REJECTED with `PRICE_MISSING`

#### Scenario: Price list wins
- **GIVEN** a price list line `17;2,49` and a store product 17 with price 1.99
- **WHEN** the session is created
- **THEN** the row for id 17 carries price 2.49 and is CHANGED

#### Scenario: Broken price list line
- **GIVEN** a price list line `17;abc`
- **WHEN** the session is created
- **THEN** the report lists the line under the price list issues and the price of product 17 is taken from the store product or the row is rejected as above

### Requirement: Missing products are limited to the covered shelves
For a session created from a Belegplan, products SHALL be classified MISSING only if their layout code starts with `category/meter/` of a header found in the PDF. When the report contains unparsed item lines or items outside any header, applying the session with removal of missing products SHALL be refused with HTTP 409 `BELEGPLAN_UNPARSED_LINES`; applying without removal SHALL remain possible.

#### Scenario: Partial Belegplan
- **GIVEN** a store with products in categories 310 and 530 and a Belegplan that contains only the block `KATEGORIE 310 - METER 2`
- **WHEN** the session is created
- **THEN** no product with a layout code outside `310/2/` is classified MISSING

#### Scenario: Removal blocked after parse problems
- **GIVEN** a Belegplan session with one unparsed item line
- **WHEN** apply is called with removal of missing products
- **THEN** the response is HTTP 409 with `BELEGPLAN_UNPARSED_LINES` and nothing is changed

#### Scenario: Apply without removal
- **GIVEN** the same session
- **WHEN** apply is called without removal and with the required confirmations
- **THEN** the response is HTTP 202 and only the NEW and CHANGED rows are written

### Requirement: Belegplan imports are auditable and traceable
Creating a Belegplan session SHALL write an audit entry in the category used for catalogue changes with the store, the PDF SHA-256, the page count and the counts per diff class, and SHALL NOT write product names or prices into the audit text. `GET /api/stores/{storeId}/catalog/import-sessions/{sessionId}/belegplan-report` SHALL return the stored report to authorised users and 404 for sessions that were not created from a Belegplan.

#### Scenario: Audit entry
- **WHEN** a Belegplan session is created
- **THEN** an audit entry exists with the file hash and the counts and without product names

#### Scenario: Report of a CSV session
- **GIVEN** a session created from CSV rows
- **WHEN** its Belegplan report is requested
- **THEN** the response is HTTP 404

#### Scenario: Report survives restart
- **GIVEN** a session created from a Belegplan
- **WHEN** the backend restarts and the report is requested
- **THEN** the same report is returned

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

### Requirement: The decoded-size guard covers Type 3 glyph procedures and embedded font programs
Before text extraction, the backend SHALL count the decoded bytes of every Type 3 glyph procedure (`/CharProcs`) and every
embedded font program stream (`/FontFile`, `/FontFile2`, `/FontFile3`, also of the descendant font of a Type 0 font) of a font in the page
resources or in the resources of a reachable form XObject, with the same counters and limits as for page content streams
(32 MiB decoded per page, 128 MiB per document). It SHALL count a font program once per document and a glyph procedure
once per page. It SHALL count by running the filter chain into a counting sink, without buffering the decoded bytes
beyond the allowance. A stream that exceeds a limit, a stream that is reachable from itself, or a nesting deeper than 16 levels
SHALL end the parse with `PdfBudgetExceededException` of reason `MEMORY` (HTTP 422 `PDF_TOO_COMPLEX`). The backend MUST NOT
construct a font object from a font dictionary to find these streams.

#### Scenario: Type 3 glyph procedure bomb is rejected
- **GIVEN** a generated PDF of at most 2 MiB whose Type 3 font (no `/Widths` entry for the shown code) has one glyph procedure that deflate-inflates to 200 MiB of `q Q `, and a page content stream that shows that glyph
- **WHEN** it is parsed with `parseDetailed` and the default limits
- **THEN** a `PdfBudgetExceededException` with reason `MEMORY` is thrown, without `OutOfMemoryError`
- **AND** `importFromPdf` (legacy path) rejects it the same way

#### Scenario: Embedded font program bomb is rejected
- **GIVEN** a generated PDF of at most 2 MiB whose TrueType font has a `/FontFile2` stream that inflates to 200 MiB, and a page that shows a glyph of that font
- **WHEN** it is parsed with the default limits
- **THEN** a `PdfBudgetExceededException` with reason `MEMORY` is thrown, without `OutOfMemoryError`
- **AND** the same holds when the font is the descendant font of a Type 0 font, and when the font sits in the resources of a form XObject

#### Scenario: Cycle and nesting of forms with fonts are rejected
- **GIVEN** a generated PDF whose form XObject contains a font and is reachable from its own resources, and another PDF with a chain of 17 forms nested in forms with a font in the innermost one
- **WHEN** each is parsed with the default limits
- **THEN** a `PdfBudgetExceededException` with reason `MEMORY` is thrown (cycle, or depth over 16)

#### Scenario: Legitimate fonts below the caps are parsed
- **GIVEN** a generated PDF with 50 pages that all use one embedded font program of 3 MiB decoded and one Type 3 font whose glyph procedures are a few hundred bytes each
- **WHEN** it is parsed with the default limits
- **THEN** the parse ends without exception, and the font program was counted once (total decoded about 3 MiB plus the page contents, not 150 MiB)

#### Scenario: Total cap applies across fonts and pages
- **GIVEN** generated PDFs with six pages that each use their own embedded font program of 25 MiB decoded (150 MiB in total, each page under the 32 MiB cap)
- **WHEN** parsed with the default limits
- **THEN** a `PdfBudgetExceededException` with reason `MEMORY` is thrown

#### Scenario: Stream kinds the stripper does not read are not rejected
- **GIVEN** generated PDFs of at most 2 MiB whose page selects a tiling pattern (`scn`) or draws an image XObject, where the pattern or image stream inflates to 200 MiB
- **WHEN** they are parsed with the default limits
- **THEN** the parse ends without exception (the text stripper does not decode these streams, pinned by this test so that a PDFBox upgrade that changes it fails visibly)

#### Scenario: Every glyph procedure counts, also when the shown code has a width
- **GIVEN** a generated PDF whose Type 3 font has a `/Widths` entry for the shown code and a glyph procedure that inflates to 20 MiB, and another one whose procedure inflates to 200 MiB
- **WHEN** they are parsed with the default limits
- **THEN** the first parses and the second throws `PdfBudgetExceededException` with reason `MEMORY`; the guard does not try to predict which codes are shown, so the memory bound does not depend on PDFBox internals

#### Scenario: Images are never decoded by the guard
- **GIVEN** the sample PDFs of the repository (`Demo_Belegplan.pdf`, `Belegplan_ocr.pdf`, the latter with a JPEG2000 image)
- **WHEN** they are parsed with the default limits
- **THEN** both parse without exception; the guard reads XObject dictionaries as raw COS and only follows forms

### Requirement: Abandoned and rejected parses are visible to the operator
When the caller of a PDF parse stops waiting while the parse body is still running (time budget plus grace exceeded, or the waiting thread interrupted), the backend SHALL count the parse as abandoned, SHALL write one WARN log line, and SHALL keep it counted as running until the parse body returns, when it SHALL write one INFO log line. When the parse pool refuses a parse because it is saturated, the backend SHALL count the rejection and SHALL write one WARN log line when the pool turns saturated (not one per rejected request). The backend SHALL publish three meters without tags: counter `indooro.pdf.parse.abandoned`, counter `indooro.pdf.parse.rejected`, gauge `indooro.pdf.parse.abandoned.running`. A parse that was still queued when the caller stopped waiting SHALL NOT count as abandoned. Log lines and meters MUST NOT contain file names, user names or PDF content. The HTTP answers (`422 PDF_TOO_COMPLEX`) and all limits MUST stay unchanged.

#### Scenario: Timed-out parse that ignores the interrupt is counted until it ends
- **GIVEN** a parse service with one pool thread and a body that ignores interrupts until a latch is released
- **WHEN** the caller times out
- **THEN** `PdfBudgetExceededException` with reason `TIME` is thrown, `indooro.pdf.parse.abandoned` is 1 and `indooro.pdf.parse.abandoned.running` is 1
- **AND** after the latch is released and the body returns, the gauge is 0, the counter stays 1, and an INFO line for the end was logged

#### Scenario: Saturated pool counts a rejection and logs once per episode
- **GIVEN** the pool of the previous scenario is still occupied by the abandoned body
- **WHEN** three more parses are submitted
- **THEN** each throws `PdfBudgetExceededException` with reason `BUSY`, `indooro.pdf.parse.rejected` is 3, and exactly one WARN "pool saturated" line was logged
- **AND** after a parse was accepted again, the next saturation writes a new line

#### Scenario: Parse that finishes in time changes nothing
- **GIVEN** a body that returns before the budget
- **WHEN** it is run with `runBounded`
- **THEN** the result is returned, and both counters and the gauge are 0

#### Scenario: Queued parse that times out is not abandoned
- **GIVEN** one pool thread occupied by another body and a queue of one
- **WHEN** a second body waits in the queue and its caller times out
- **THEN** the second body never runs, `indooro.pdf.parse.abandoned` does not count it, and the gauge counts only the first body

#### Scenario: Service without a meter registry still works
- **GIVEN** a `PdfImportService` created with `new` and no registry
- **WHEN** a body is abandoned and ends
- **THEN** no exception is thrown and the log lines are written

