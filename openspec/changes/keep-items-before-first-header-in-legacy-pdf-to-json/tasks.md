## 0. Preconditions

- [ ] 0.1 Branch `eng/keep-items-before-first-header-in-legacy-pdf-to-json` from `eng/integration`. In `docs/engineering/backlog.yaml` no other change with `lane: catalog` is `in-progress`.
- [ ] 0.2 Record the start state: `grep -n "substring(start, end)" backend/indooro_server/src/main/java/at/htl/service/PdfImportService.java` shows the block loop in `parseExtractedText`; `grep -rn "parseExtractedText" backend --include=*.java | grep -v /test/` shows only `importFromPdf`; `git diff --stat origin/eng/integration -- api openspec/specs/shared-api` is empty.

## 1. Tests first

- [ ] 1.1 In `backend/indooro_server/src/test/java/at/htl/service/PdfImportServiceDetailedTest.java` add `legacyKeepsItemsAboveFirstHeader`: `service.parseExtractedText("B1-P1 11 Milch 1/2/1/1\nBELEGPLAN: KATEGORIE 1 - METER 2\nB1-P2 12 Brot 1/2/1/2\n")` returns two items in the order Milch, Brot, with layout codes `1/2/1/1` and `1/2/1/2`.
- [ ] 1.2 Same file: `legacyAndDetailedParserAgreeOnLayoutCodes` compares the layout codes (as ordered lists; the texts have no repeated code, because the detailed parser keeps repeated codes while the legacy one deduplicates) of `parseExtractedText(text)` and `parseDetailedPages(List.of(text)).items()` for the text of 1.1 and for a two-page text whose first page has only item lines and whose second page starts with the header.
- [ ] 1.3 Same file: `legacyDedupKeepsFirstOccurrenceAcrossLeadBlock` (code `1/2/1/1` named `A` above and `B` below the header returns one item named `A`) and `legacyTextStartingWithHeaderIsUnchanged` (header first, two items: two items, same order as before).
- [ ] 1.4 Run `cd backend/indooro_server && mvn -B -q test -Dtest=PdfImportServiceDetailedTest -Dquarkus.http.test-port=0`: 1.1 and 1.2 and 1.3 (dedup) fail, the unchanged-text test passes.

## 2. Fix

- [ ] 2.1 `PdfImportService.parseExtractedText`: before the header loop add the lead block (`normalized.substring(0, headers.get(0).start)` parsed with `"?"`, `"?"` when the index is greater than 0), as in design decision 2. No other change in the file.

## 3. Documentation

- [ ] 3.1 `grep -n "pdf-to-json" docs/pilot-readiness/operations/CATALOG_REIMPORT.md`: no text says that lines above the first header are ignored; if one does, correct it. Otherwise note "no doc names the behaviour" in the PR.

## 4. Verification

- [ ] 4.1 `cd backend/indooro_server && mvn -B -q test -Dtest='PdfImportServiceDetailedTest,PdfImportServiceBoundsTest,PdfImportServicePropertyTest,PdfBoundsResourceTest,PdfBudgetResourceTest' -Dquarkus.http.test-port=0`: all green (resource tests may need Docker; if not available, run the three service classes and list the rest as `(Lokal: Docker)`). Run `PdfImportServicePropertyTest` three times (new random seed per run).
- [ ] 4.2 `git diff --stat origin/eng/integration -- api openspec/specs/shared-api backend/indooro_server/src/main/resources/META-INF` is empty (no contract change, so no contract gate and no R6 step).
- [ ] 4.3 `npx -y @fission-ai/openspec@1.3.1 validate keep-items-before-first-header-in-legacy-pdf-to-json --strict` and `npx -y @fission-ai/openspec@1.3.1 validate --all --strict` pass.
