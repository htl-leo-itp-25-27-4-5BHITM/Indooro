## Why

A Belegplan PDF written by `PdfExportService` and read back by `PdfImportService` loses a product whose id has eight or more digits. The id type is `Integer` (`Product.getId()`), so ids have up to ten digits (`2147483647`). Found by the export round-trip property of EP-68 (PR #398, "Found, not fixed"): shrunk counterexample id `10000000`, name `a`, layout code `1/1/1/1`, seed `80907520791222022`. The property `exportedProductsAreImportedWithTheSameLayoutCodes` in `backend/indooro_server/src/test/java/at/htl/service/PdfImportServicePropertyTest.java` is limited to ids up to `9_999_999` until this is fixed (comment in `exportableProducts()`).

Verified causes, two independent ones:

- **Export column too narrow.** `PdfExportService.drawProductList` draws the id at column offset `COL_ID = 45` and the name at `COL_NAME = 85`: 40 pt for the id, in Helvetica 9 pt. A scratch run with PDFBox 3.0.1 (the version of the backend) measured the string widths: `9999999` is 35.0 pt, `10000000` is 40.03 pt, `2147483647` is 50.04 pt. From 8 digits on, the id touches or runs into the name column. `PDFTextStripper` (with `setSortByPosition(true)`, as in `PdfImportService.extractText`) then returns `B1-P1 10000000a 1/1/1/1` for the 8-digit case (no separator between id and name) and `B1-P1 21474836a47 1/1/1/1` for the 10-digit case (the name is spliced into the id).
- **Import pattern too narrow.** `PdfImportService.ITEM_LINE` accepts an id of `\d{1,9}`. A correctly rendered ten-digit id (`B1-P1 2147483647 Milch 1/1/1/1`) does not match, so the item is dropped even when the export layout is right. `Integer.parseInt` after the match already has a `catch` that sets `id = null`, so the code expects ids that do not fit, but the pattern never lets one through.

Consequence for the product: an admin who exports the catalogue and re-imports the PDF (`/api/export/pdf`, `/api/convert/pdf-to-json`) silently loses every product with a long id. The import has no report of dropped lines (EP-22 adds one for the new Belegplan route, but its fixtures come from `PdfExportService` and would inherit the defect).

## What Changes

- `PdfExportService`: the id column gets enough width for the longest `Integer` (ten digits, 50.04 pt at 9 pt) plus a gap. `COL_NAME` moves from 85 to 101 and `COL_CODE` from 245 to 261 (relative to the list start). The three column offsets become package-private constants so that a test can check them against the font metrics instead of repeating magic numbers.
- `PdfImportService.ITEM_LINE`: the id group becomes `\d{1,10}`. An id of ten digits that is larger than `Integer.MAX_VALUE` keeps the existing behaviour of the `catch` (item kept, `id` null). The bounded quantifier stays, so the rule "number groups are length limited" of the existing regex (and `PdfImportServiceBoundsTest.longDigitLineIsRejectedFastWithoutMatches`) holds.
- Tests: a unit test for the column geometry (widest id fits with a gap), unit tests for the 8-, 9- and 10-digit round trip including the id value, and the property `exportedProductsAreImportedWithTheSameLayoutCodes` lifted from 7 digits to `1..Integer.MAX_VALUE` and extended to compare the imported ids too.
- Spec: two new requirements in `pdf-catalog-import` (export keeps ids readable up to `Integer.MAX_VALUE`; the import accepts ids up to ten digits).

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `pdf-catalog-import`: ADDED requirements for the id column of the exported Belegplan and for the id width accepted by the import.

## Impact

- Files: `backend/indooro_server/src/main/java/at/htl/service/PdfExportService.java` (column constants), `backend/indooro_server/src/main/java/at/htl/service/PdfImportService.java` (one regex), tests `backend/indooro_server/src/test/java/at/htl/service/PdfExportServiceIdColumnTest.java` (new), `PdfImportServiceBoundsTest.java` and `PdfImportServicePropertyTest.java` (extended).
- API: none. `POST /api/export/pdf` and `POST /api/convert/pdf-to-json` keep paths, roles and JSON. The PDF layout changes slightly (two columns 16 pt further right; the name column keeps its 160 pt and the widest importable code still ends on the page); `openspec/specs/shared-api/openapi.yaml` is untouched.
- No Flyway migration, no dependency, no configuration, no admin-ui change.
- Dependencies by EP id: none hard. Soft EP-22 (`add-belegplan-pdf-catalog-import`, status `blocked`): it adds `parseDetailed` to `PdfImportService` and says the existing methods and `ITEM_LINE` stay as they are; this change edits only the id quantifier of `ITEM_LINE`. One interaction: EP-22 design says an item without id cannot occur because `ITEM_LINE` requires an id; after this change a ten-digit id above `Integer.MAX_VALUE` matches and yields `id` null, so EP-22 must treat a null id as possible when it implements (state this in its PR; no change to its folder here). If EP-22 merges first, it reuses the pattern and gets the fix by merging; if this change merges first, EP-22 builds its fixtures on a correct export. EP-68 (`add-backend-property-tests`, merged) owns the property file this change edits.
- Shared files that can conflict: `PdfImportService.java` (EP-22), `PdfImportServicePropertyTest.java` (only this change, EP-68 is merged).
- Cloud class 1 (everything runs on Linux with `mvn -B test -Dtest=...`; no Docker needed).
- Not in this change: ids that are null, zero or negative (the export prints `""` for null and `-5` for negative, and the import pattern needs digits; see open questions), longer names or codes overflowing their columns (names are truncated to 30 characters in the list, the code column width is unchanged), OCR, the visual shelf drawing, the Belegplan session import of EP-22, and the document id model of EP-21.
