## ADDED Requirements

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
