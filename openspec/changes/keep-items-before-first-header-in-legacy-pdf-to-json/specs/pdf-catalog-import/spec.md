## ADDED Requirements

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
