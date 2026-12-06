## 0. Preconditions

- [ ] 0.1 Branch `eng/fix-pdf-export-long-product-ids` from `eng/integration`. In `docs/engineering/backlog.yaml` no other change with `lane: catalog` is `in-progress` (one writing session at a time).
- [ ] 0.2 Record the start state: `grep -n "COL_ID\|COL_NAME\|COL_CODE" backend/indooro_server/src/main/java/at/htl/service/PdfExportService.java` shows 45, 85, 245 as method-local constants; `grep -n 'ITEM_LINE' -A1 backend/indooro_server/src/main/java/at/htl/service/PdfImportService.java` shows `(\\d{1,9})` as the id group; `grep -n "9_999_999" backend/indooro_server/src/test/java/at/htl/service/PdfImportServicePropertyTest.java` finds the limited generator.
- [ ] 0.3 `grep -rn "pdfbox" backend/indooro_server/pom.xml` and `ls ~/.m2/repository/org/apache/pdfbox/pdfbox` name the PDFBox version in use (3.0.1 at planning time); the expected extraction strings of group 1 are verified against that version (task 1.1 runs red first).
- [ ] 0.4 `grep -rn "COL_NAME\|COL_CODE" backend admin-ui scripts` finds only `PdfExportService.java` (no consumer of absolute coordinates).

## 1. Tests first

- [ ] 1.1 Create `backend/indooro_server/src/test/java/at/htl/service/PdfExportServiceIdColumnTest.java` (JUnit 5, no Quarkus, `new PdfExportService()`): (a) `ids of 7, 8, 9 and 10 digits` as a `@ParameterizedTest` over `9999999`, `10000000`, `123456789`, `2147483647`: `generatePdf(List.of(new Product(id, "Milch", null, "310/1/1/1")))` then `extractText` contains the line `B1-P1 <id> Milch 310/1/1/1` (compare line by line after `strip()`); (b) the reported counterexample `Product(10000000, "a", null, "1/1/1/1")` extracts `B1-P1 10000000 a 1/1/1/1`; (c) geometry: `PdfExportService.COL_NAME - PdfExportService.COL_ID >= width("2147483647") + 5` where `width` is `new PDType1Font(Standard14Fonts.FontName.HELVETICA).getStringWidth(s) / 1000 * 9`, with the measured numbers in the assertion message. Run `cd backend/indooro_server && mvn -B test -Dtest=PdfExportServiceIdColumnTest -Dquarkus.http.test-port=0`: fails (constants not accessible, then 8- and 10-digit lines wrong).
- [ ] 1.2 Extend `PdfImportServiceBoundsTest`: `parseExtractedText("B1-P1 2147483647 Milch 1/1/1/1")` returns one item with id `2147483647`; `"B1-P1 9999999999 Milch 1/1/1/1"` returns one item with `id() == null` and name `Milch`; `"B1-P1 12345678901 Milch 1/1/1/1"` returns an empty list; the existing `longDigitLineIsRejectedFastWithoutMatches` stays unchanged. Run `mvn -B test -Dtest=PdfImportServiceBoundsTest -Dquarkus.http.test-port=0`: the first two new tests fail.
- [ ] 1.3 In `PdfImportServicePropertyTest`: add two `@Example` methods `exportedEightDigitIdIsImported` (counterexample `10000000`, `a`, `1/1/1/1`) and `exportedLargestIdIsImported` (`2147483647`) that assert layout code, name and id of the imported item. Change `exportableProducts()` to `Arbitraries.integers().between(1, Integer.MAX_VALUE)` and delete the comment about the 7-digit limit. Extend `exportedProductsAreImportedWithTheSameLayoutCodes` to also compare `Map<layoutCode, id>` and `Map<layoutCode, name>` of products and imported items. Run `mvn -B test -Dtest=PdfImportServicePropertyTest -Dquarkus.http.test-port=0`: the examples and the property fail with the shrunk counterexample.

## 2. Fix

- [ ] 2.1 `PdfExportService`: turn `COL_POS`, `COL_ID`, `COL_NAME`, `COL_CODE` into package-private `static final float` fields (0, 45, 105, 265) with a comment naming the widest id (`2147483647`, 50.04 pt at Helvetica 9 pt) and the gap; remove the method-local constants. No other drawing code changes.
- [ ] 2.2 `PdfImportService.ITEM_LINE`: id group `(\\d{1,9})` becomes `(\\d{1,10})`; update the comment above the pattern ("ids up to ten digits = Integer.MAX_VALUE"). The `catch (Exception e) { id = null; }` stays.
- [ ] 2.3 Run `mvn -B test -Dtest='PdfExportServiceIdColumnTest,PdfExportServiceBoundsTest,PdfImportServiceBoundsTest,PdfImportServicePropertyTest' -Dquarkus.http.test-port=0`: all green. If a test of group 1 fails on the text of a line, read the extracted text from the assertion message and adjust only the expected whitespace, not the gap rule.

## 3. Documentation

- [ ] 3.1 `grep -rn "pdf-to-json\|api/export/pdf" backend/indooro_server/README.md docs --include=*.md | head`: if a document names the column layout or the 7-digit limit, correct it in the same commit; otherwise note "no doc names the layout" in the PR.

## 4. Verification

- [ ] 4.1 `cd backend/indooro_server && /tmp/claude-0/heavy.sh mvn -B verify -Dquarkus.http.test-port=0 > /tmp/claude-0/ep99-verify.log 2>&1`; read only the tail: BUILD SUCCESS, no test of the `Pdf*` classes skipped, counts recorded in the PR (needs Docker for dev services; if Docker is not available run the four classes of 2.3 and list the full run as `(Lokal: Docker)`).
- [ ] 4.2 `npx -y @fission-ai/openspec@1.3.1 validate fix-pdf-export-long-product-ids --strict` and `npx -y @fission-ai/openspec@1.3.1 validate --all --strict` pass.
- [ ] 4.3 Run `mvn -B test -Dtest=PdfImportServicePropertyTest -Dquarkus.http.test-port=0` three times in a row (jqwik picks a new random seed each run; the database file `.jqwik-database` is not committed) and record that all three are green. A failing run: keep its seed from the output and name it in the PR.
- [ ] 4.4 PR description (guide section 7) names the PR #398 counterexample, the measured widths, and "Found, not fixed": null, zero and negative ids are still lost on re-import (design open question 1).
