# pdf-catalog-import Specification

## Purpose
Defines the planned PDF catalog ingestion capability, including text-layer input assumptions, JSON-first extraction, validation, all-or-nothing publication expectations, layout mapping fields, and import auditability.
## Requirements
### Requirement: PDF import is a planned catalog ingestion capability
The system SHALL treat supermarket PDF catalog import as a staged capability. Current code may convert supported text-layer PDFs to JSON-like product data through utility endpoints, but fully automated production ingestion into the active catalog remains planned unless a future change verifies validation, review, persistence, rollback, and audit behavior. Documentation of the current runtime SHALL NOT describe PDF import as fully automated production catalog ingestion until an implementation change has added and verified it. A change that implements production catalog import from PDFs without operator review SHALL refine the unanswered parser, review, validation, persistence, rollback and audit details in its proposal before coding. Both sentences are documentation and proposal rules, checked in review.

#### Scenario: Current PDF conversion is used
- **GIVEN** a supported text-layer PDF is uploaded to the current conversion utility
- **WHEN** the backend parses the PDF successfully
- **THEN** it can return extracted product-like JSON data without claiming the active catalog was updated

### Requirement: Digital text-layer PDFs are the first supported input
The planned PDF import pipeline SHALL first target digital PDFs with extractable text layers before relying on OCR-heavy image extraction.

#### Scenario: Text-layer PDF is provided
- **GIVEN** the PDF import/export capability is being evaluated
- **WHEN** a supported digital PDF with extractable text is imported
- **THEN** the pipeline can extract product text without OCR as the primary mechanism

#### Scenario: Scanned image PDF is provided
- **GIVEN** the PDF import/export capability is being evaluated
- **WHEN** a scanned image-only PDF is provided before OCR support is specified
- **THEN** the pipeline must reject it or mark it unsupported rather than silently producing low-confidence data

### Requirement: PDF import produces structured JSON before persistence
The planned PDF import pipeline SHALL produce a structured JSON representation of extracted products before writing product data to backend persistence or OpenSearch.

#### Scenario: PDF extraction succeeds
- **GIVEN** the PDF import/export capability is being evaluated
- **WHEN** product rows are extracted from a PDF
- **THEN** the pipeline writes or exposes structured JSON containing the extracted product fields and mapping information before import into the catalog index

#### Scenario: Extracted data requires review
- **GIVEN** the PDF import/export capability is being evaluated
- **WHEN** extraction confidence or mapping quality is insufficient
- **THEN** the JSON output can be reviewed or rejected before catalog persistence

### Requirement: Half imports are avoided
The planned PDF import pipeline SHALL avoid partial half-imports that leave product catalog data in an inconsistent state.

#### Scenario: Import fails during validation
- **GIVEN** the PDF import/export capability is being evaluated
- **WHEN** extracted products fail validation before persistence
- **THEN** no partially validated product set is published as the active catalog data

#### Scenario: Import fails during persistence
- **GIVEN** the PDF import/export capability is being evaluated
- **WHEN** persistence fails after extraction
- **THEN** the system must preserve enough status or logs to determine whether any catalog data was written and how to recover safely

### Requirement: Imported products preserve layout mapping fields
The planned PDF import pipeline SHALL preserve or derive the product fields needed by Indooro search and location mapping, including product name, price where available, category or category code where available, and layout code where available.

#### Scenario: PDF contains layout code
- **GIVEN** the PDF import/export capability is being evaluated
- **WHEN** a product row includes a layout/location code
- **THEN** the structured JSON output preserves that code for later layout mapping

#### Scenario: PDF lacks layout code
- **GIVEN** the PDF import/export capability is being evaluated
- **WHEN** a product row lacks layout/location information
- **THEN** the output marks the location as unresolved instead of inventing one

### Requirement: PDF imports are auditable
The planned PDF import pipeline SHALL record import actions, failures, and operator-relevant status in a way that can be audited or diagnosed.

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
The backend SHALL expose current PDF-to-JSON conversion as a utility behavior that returns extracted product rows before any catalog persistence step.

#### Scenario: PDF file is uploaded
- **GIVEN** a multipart PDF file is uploaded to `/api/convert/pdf-to-json`
- **WHEN** the file exists and parsing succeeds
- **THEN** the backend returns JSON containing extracted id, name, and layout code fields where available

#### Scenario: No file is uploaded
- **GIVEN** the conversion endpoint receives no usable file
- **WHEN** the request is processed
- **THEN** the backend returns a bad-request response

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

