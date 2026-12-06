## Context

Verified in the worktree (base `eng/integration` 72dded1a):

- `PdfExportService.drawProductList` (`backend/indooro_server/src/main/java/at/htl/service/PdfExportService.java`) writes one text line per product with `newLineAtOffset`: position `B<level>-P<position>` at `x + COL_POS` (0), id at `x + COL_ID` (45), name at `x + COL_NAME` (85), layout code at `x + COL_CODE` (245, Courier 9 pt). Font for the first three columns: Helvetica 9 pt. The list area is `(842 - 2*40 - 40) * 0.45 = 324.9` pt wide on the A4 landscape page; the list starts at x = 477, so `x + COL_CODE + code width` ends well inside the 842 pt page.
- The id is written with `String.valueOf(p.getId())`, `""` for `null`.
- `PdfImportService.importFromPdf` extracts with `PDFTextStripper` (`setSortByPosition(true)`, line separator `\n`) and `parseExtractedText` applies `ITEM_LINE = (B(\d{1,3})-P(\d{1,3}))\s+(\d{1,9})\s+(.{1,200}?)\s+((\d{1,9})/(\d{1,3})/(\d{1,3})/(\d{1,3}))\s*$` per line. The id is parsed with `Integer.parseInt`, a `catch (Exception)` sets `null`.
- Measured with PDFBox 3.0.1 (`PDType1Font(Standard14Fonts.FontName.HELVETICA).getStringWidth(id) / 1000 * 9`): `9999999` 35.03 pt, `10000000` 40.03 pt, `2147483647` 50.04 pt. Extraction of a page drawn as the export draws it: `9999999` gives `B1-P1 9999999 a 1/1/1/1`; `10000000` gives `B1-P1 10000000a 1/1/1/1`; `2147483647` gives `B1-P1 21474836a47 1/1/1/1` (the `a` is spliced in because the stripper orders glyphs by x position and the name starts inside the id).
- Existing tests that must stay green: `PdfExportServiceBoundsTest`, `PdfImportServiceBoundsTest` (`exportThenImportRoundTripReturnsItems`, `lineParserKeepsNamesWithSpaces`, `longDigitLineIsRejectedFastWithoutMatches`), `PdfImportServicePropertyTest` (note `arbitraryTextParsesQuicklyWithoutDuplicateLayoutCodes` has a time bound of 2 s per try).

## Goals / Non-Goals

Goals:

1. Every product with a positive `Integer` id, written by `PdfExportService.generatePdf` and read by `PdfImportService.importFromPdf`, comes back with the same layout code, name and id.
2. The fix cannot silently regress: the column geometry is checked against the font metrics, and the round-trip property covers the full positive Integer range.

Non-goals: new columns, a different PDF format, auto-sizing columns to the data, ids that are null, zero or negative, wider names or codes, changes to `/api/convert/pdf-to-json` output.

## Decisions

### D1. Fixed wider columns instead of dynamic widths

`COL_ID` stays 45. The id column needs `50.04 pt` for ten digits and a gap of at least one space (Helvetica space at 9 pt is 2.5 pt; use a gap of 8 pt so that the stripper always inserts a word break). `COL_NAME = 101` leaves 56 pt (5.96 pt gap, about two space widths; verified: the stripper returns single spaces). `COL_CODE = 261` keeps the 160 pt that the name column has today (85 to 245). Page check (A4 landscape 841.89 pt, list starts at x = 477, Courier 9 pt is 5.4 pt per character): the longest code the importer accepts is `999999999/999/50/50` (19 characters, 102.6 pt) and ends at 477 + 261 + 102.6 = 840.6 pt, inside the page (with 105/265 it would end at 844.6 pt, off the page). Ordinary codes (`310/12/3/4`, 10 characters) end at 792 pt, inside the 40 pt margin (801.9 pt). Codes longer than 11 characters already run past the margin and the list rule today (old layout: 19 characters end at 824.6 pt); that is unchanged in kind and not part of this change.

Alternatives:
- Compute widths per page from the data (`getStringWidth` of the longest id). More code, the layout would differ per page, and a fixed layout is easier to read on paper. Rejected.
- Reduce the id font size for long ids. Mixed fonts in one column look wrong and the stripper still splices when widths are tight. Rejected.
- Fix only the import (accept `10000000a`). Not possible without guessing where the id ends. Rejected.

### D2. Geometry constants are testable

Make `COL_POS`, `COL_ID`, `COL_NAME`, `COL_CODE` package-private `static final float` fields of `PdfExportService` (today they are method-local `final float`). A unit test asserts `width("2147483647", Helvetica, 9) + MIN_ID_GAP <= COL_NAME - COL_ID` with `MIN_ID_GAP = 5` pt. If somebody narrows the column again, the test fails with the measured numbers in its message. No behaviour of the public API changes.

### D3. Import pattern `\d{1,10}` for the id only

Ten digits are the maximum length of an `Integer` (`2147483647`). Only the id group changes; category, meter, level and position groups stay as they are (they are bounded by `PdfExportService` to 9 digits, 999, 50, 50). Ids between 2147483648 and 9999999999 match the pattern and fall into the existing `catch`, i.e. the item is kept with `id` null (as today for a hypothetical 9-digit overflow, which cannot happen). This keeps the importer lenient for PDFs from other sources. Alternative: reject such lines. That would drop an item that is otherwise complete, which the import tries to avoid.

Backtracking cost: one more digit in a bounded quantifier; `longDigitLineIsRejectedFastWithoutMatches` (100 000 digits) stays the guard.

### D4. Property test: full range plus id comparison

`exportableProducts()` changes `Arbitraries.integers().between(1, 9_999_999)` to `between(1, Integer.MAX_VALUE)`; the explanatory comment about the 7-digit limit is removed. jqwik generates edge cases (minimum and maximum of the range) with a fixed share, so `2147483647` and `1` are exercised. The assertion additionally maps imported items by layout code and compares ids and names (layout codes are unique per generated list, the generator uses `putIfAbsent` by layout code). Two `@Example` methods pin the reported counterexample (`10000000`, name `a`, code `1/1/1/1`) and the maximum id, so that the fix does not depend on a random seed (seed `80907520791222022` is named in the PR only as history).

### D5. No new requirement for ids that are not positive

The export of a product with `null`, `0` or negative id is not changed. Whether `PdfExportService` should reject them with `PdfInputException` (like an invalid layout code) or the import should accept `-?\d` is a product decision (see open questions).

## Data shapes

Unchanged: `PdfImportService.ImportItem(Integer id, String category, String meter, String pos, Integer level, Integer position, String name, String layoutCode)`; export input `List<Product>` as JSON.

## Error cases

- Id longer than ten digits in a PDF: the line does not match, the item is skipped as before.
- Id of ten digits above `Integer.MAX_VALUE`: item kept, `id` is `null` (existing `catch`).
- Name of 200 characters: unchanged (list truncates to 30 characters with `...`).

## Risks / Trade-offs

- The layout moves two columns by 16 pt. A consumer that parses the exported PDF by absolute coordinates would break; none exists in the repository (`grep -rn "COL_NAME\|COL_CODE" backend admin-ui scripts` finds only `PdfExportService`), and the importer uses text, not coordinates.
- Names of 30 uppercase wide characters (Helvetica `W` is 8.5 pt) can already run into the code column (160 pt available); the new layout does not change that margin.
- The PDF text order test depends on PDFBox 3.0.1 text stripping; pinned in `pom.xml` through the Quarkus BOM or a direct version (verify in task 0).

## Migration

None. Old PDFs with ids up to 7 digits import as before. Old PDFs that were exported with 8+ digit ids are already damaged (`10000000a`) and stay unreadable; re-export after the fix.

## Open questions for the team

1. Should the export reject products with `null`, zero or negative ids (clear error) or should the import accept a minus sign? Today such items are written and silently lost on re-import.
2. Is a report of skipped item lines wanted for the old `/api/convert/pdf-to-json` endpoint? EP-22 adds one for the new session route only.
