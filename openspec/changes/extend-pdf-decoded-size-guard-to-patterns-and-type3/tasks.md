## 0. Preconditions

- [ ] 0.1 Starting state: `cd backend/indooro_server && ./mvnw -B test -Dtest='PdfImportServiceBudgetTest,PdfImportServiceBoundsTest,PdfImportServiceDetailedTest'` is green on `eng/integration` (EP-108 merged). Branch `eng/extend-pdf-decoded-size-guard-to-patterns-and-type3`.
- [ ] 0.2 Re-check the probe of `proposal.md` (about 60 lines, scratch only, not committed): a 150 MiB inflated Type 3 glyph procedure and a 150 MiB `/FontFile2` end in `OutOfMemoryError` with `java -Xmx64m` and a plain `PDFTextStripper`; a 150 MiB tiling pattern and a 150 MiB image do not. If a pattern or image does fail on the then-current PDFBox, add it to group 2 with the same counters before going on.
- [ ] 0.3 (Mensch: Team-Entscheid) answer the open questions of `design.md`. None blocks implementation; defaults stay as written.

## 1. Tests first

- [x] 1.1 `backend/indooro_server/src/test/java/at/htl/service/PdfBombFixtures.java`: add `type3GlyphBomb(int inflatedMegabytes, String unit)` (Type 3 font with `/CharProcs`, `/Encoding` differences, one glyph shown by the page content; NO `/Widths` entry for that code, otherwise PDFBox never reads the procedure and the test is green without the guard), `type3GlyphWithWidths(int inflatedMegabytes)` (same with `/Widths`, pin: parses), `fontFileBomb(int inflatedMegabytes)` (TrueType font with `/FontDescriptor` and `/FontFile2` stream), `type0FontFileBomb(int inflatedMegabytes)` (Type 0 with `/DescendantFonts`), `fontInFormBomb(int inflatedMegabytes)` (font in the resources of a form XObject), `fontChain(int depth)` (forms nested in forms, a font in the innermost), `sharedFontManyPages(int pages, int fontMegabytes)`, `distinctFontsOnPages(int pages, int fontMegabytes)`, `patternBomb(int inflatedMegabytes)`, `imageBomb(int inflatedMegabytes)`. Build raw COS objects like the existing helpers `formXObjectBomb`, `selfReferencingForm` and `repeated` do, with hand-deflated streams (PDFBox would buffer the decoded data otherwise). No external file.
- [x] 1.2 `backend/indooro_server/src/test/java/at/htl/service/PdfImportServiceBudgetTest.java`: one test per scenario of `specs/pdf-catalog-import/spec.md`: `type3GlyphProcedureBombIsRejectedAsMemory` (also through `importFromPdf`; run with a modest heap or assert via the guard so the test JVM is safe), `fontFileBombIsRejectedAsMemory`, `type0DescendantFontBombIsRejectedAsMemory`, `fontInsideFormBombIsRejectedAsMemory`, `formCycleWithFontIsRejectedAsMemory`, `fontChainOver16IsRejectedAsMemory`, `sharedFontOnFiftyPagesIsCountedOnce` (assert total below 128 MiB by parsing without exception with a 3 MiB program), `distinctFontsSumOverTheTotalCap` (6 pages, 6 distinct 25 MiB programs = 150 MiB), `patternAndImageStreamsAreNotDecoded`, `type3ProcedureWithWidthsIsNotDecoded`. Each asserts `PdfBudgetExceededException` with reason `MEMORY` or no exception, and that no `OutOfMemoryError` occurs. The tests fail before group 2.
- [x] 1.3 Verify red: `cd backend/indooro_server && ./mvnw -B test -Dtest=PdfImportServiceBudgetTest` fails exactly on the new bomb tests (the bomb tests may end in `OutOfMemoryError` in the test JVM: run them first with a modest `-DargLine=-Xmx256m` to keep the failure fast; do not commit that flag).

## 2. Implementation

- [x] 2.1 `service/PdfDecodedSizeGuard.java`: add `Set<COSBase> fontsSeen` (identity, document-wide, created in `check`); extend `countResources(PDResources, int depth)` to call `countFonts(resources.getCOSObject().getDictionaryObject(COSName.FONT), depth)` when it is a `COSDictionary`; add `countFonts` (decision 2 and 3 of `design.md`: Type 3 `/CharProcs` only, Type 0 `/DescendantFonts[0]`, `/FontDescriptor` with `/FontFile`, `/FontFile2`, `/FontFile3`) and `countFontProgram`; reuse `onPath`, `visited`, `MAX_DEPTH`, `countStream`. Update the class Javadoc (forms, glyph procedures, font programs; patterns and images are not read by the stripper). Do not call `PDResources.getFont`.
- [x] 2.2 `service/PdfImportService.java`: no change (the stripper never runs glyph procedures; no `showType3Glyph` override). Confirm with `git diff --stat` at the end.
- [x] 2.3 Run `./mvnw -B test -Dtest='PdfImportServiceBudgetTest,PdfImportServiceBoundsTest,PdfImportServiceDetailedTest,PdfImportServicePropertyTest'`: all green. Fix the guard, not the thresholds.

## 3. Regression and docs

- [x] 3.1 Real files still parse: run `./mvnw -B test -Dtest='BelegplanImportServiceTest,BelegplanImportResourceTest,PdfBoundsResourceTest,PdfBudgetResourceTest'` (class names as on `eng/integration`; drop a name that does not exist) and, if present, a test that parses `backend/indooro_server/Demo_Belegplan.pdf` or `Belegplan_ocr.pdf` (existing repo files, not new data): it must not be rejected.
- [x] 3.2 `docs/pilot-readiness/operations/CATALOG_REIMPORT.md`: add one sentence to the paragraph "PDF zu aufwendig" that embedded fonts and Type 3 glyph procedures count toward the same decoded limits. If a scenario matrix or test inventory is required, run the generator named in EP-108 task 2.5 (`python3 scripts/ci/...`; use the exact command from that task) and commit its output.

## 4. Final verification

- [x] 4.1 `cd backend/indooro_server && ./mvnw -B verify` (one heavy build): green, including JaCoCo gates.
- [x] 4.2 `npx -y @fission-ai/openspec@1.3.1 validate extend-pdf-decoded-size-guard-to-patterns-and-type3 --strict` and `validate --all --strict`: pass.
- [x] 4.3 No `openapi.yaml`, `application.properties` or `pom.xml` diff: `git diff --stat origin/eng/integration` shows only the files named in `proposal.md`.
