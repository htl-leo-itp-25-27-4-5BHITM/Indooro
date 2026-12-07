## Why

`PdfImportService.parseExtractedText` (the parser behind `POST /api/convert/pdf-to-json`, via `parsePdf` -> `importFromPdf`) silently drops every item line that stands above the first `BELEGPLAN: KATEGORIE n - METER m` header. When at least one header exists, the text is cut into blocks that each start at a header (`normalized.substring(start, end)`, `PdfImportService.java:561-568`), so the text before the first header belongs to no block. The new detailed parser `parseDetailedPages` keeps the same lines and flags them `BELEGPLAN_NO_HEADER` (`:365-369`, counted as `itemsOutsideHeader`).

Reproduction (scratch javac against `~/.m2` jars on 2026-12-07): `new PdfImportService().parseExtractedText("B1-P1 11 Milch 1/2/1/1\nBELEGPLAN: KATEGORIE 1 - METER 2\nB1-P2 12 Brot 1/2/1/2\n")` returns one item (`id=12 Brot`); `parseDetailedPages(List.of(sameText)).items().size()` returns 2. A PDF whose first rows precede the header (page break, header on a later page, text order from `setSortByPosition`) yields a product list with products missing and no warning. The text without any header is already parsed completely (`headers.isEmpty()` branch), so the loss depends only on one header further down: that is inconsistent.

Verified that the endpoint is not dead and not legacy-by-design:

- `openspec/specs/pdf-catalog-import/spec.md:102-113` ("PDF conversion endpoint returns JSON before persistence") and `openspec/specs/shared-api/openapi.yaml:861` specify it; `bound-pdf-parsing-time-and-memory` (EP-108) and `docs/pilot-readiness/operations/CATALOG_REIMPORT.md:117` name it as a live path with a 422 contract.
- Callers of `parseExtractedText`: only `importFromPdf` (`:237`), used by `parsePdf` (`ImportResource.java:54`), `importFromPdfAsJson` and `importProductsFromPdf`; the rest are tests. `parseDetailedPages` serves only the catalog import session path (EP-22).
- `x-indooro-consumers: [none]` in the OpenAPI file: no repo client calls it today (admin-ui has only the generated type), but it is an admin API with a role check and security tests (`LegacyWriteSecurityMatrixTest`, `PdfBudgetResourceTest`, `PdfBoundsResourceTest`), so retiring it would be a contract removal and is out of scope (see design, alternatives).
- No spec or change says that lines above the first header are to be ignored. EP-22 specifies the opposite for the detailed path (items outside a header are kept and reported).

## What Changes

- `PdfImportService.parseExtractedText`: when headers exist and the text before the first header contains item lines, those lines are parsed as an extra leading block with category `?` and meter `?` (the same values the no-header branch uses), then deduplicated by layout code together with the other blocks. Order: lead block first, then header blocks, so `dedupByLayout` keeps the first occurrence in document order.
- The response of `POST /api/convert/pdf-to-json` does not change: `ProductJson` carries `id`, `name`, `layoutCode` only; category and meter never leave the service for this endpoint. No new field, no new status, no warning field.
- Tests first: unit tests in `PdfImportServiceDetailedTest` (the reproduction, equal item set with `parseDetailedPages`, dedup across lead block and header block, text without lead lines unchanged) and one resource-level assertion is not needed (the resource only maps the service result).
- Spec: one ADDED requirement in `pdf-catalog-import`.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `pdf-catalog-import`: ADDED requirement "Legacy conversion keeps item lines above the first header".

## Impact

- Files: `backend/indooro_server/src/main/java/at/htl/service/PdfImportService.java` (about 10 lines in `parseExtractedText`), `backend/indooro_server/src/test/java/at/htl/service/PdfImportServiceDetailedTest.java` (new tests).
- API: none. `api/openapi` and generated types stay byte-identical, so this is lane `catalog` only, not lane `contract`; no R6 versioning step. Verification includes `git diff --stat` on `api/` and `openspec/specs/shared-api/openapi.yaml` being empty.
- Migrations: none. Dependencies: none (depends on nothing; EP-22 and EP-108 are merged).
- Shared files that can conflict: `PdfImportService.java` is touched by catalog-lane changes only; lane `catalog` allows one writing session at a time.
- Cloud class 1 (pure JUnit, no Docker needed for the targeted tests).
- NOT in the change: reporting unparsed lines in the legacy response (would change the contract), retiring the endpoint, changing `parseDetailedPages`, changing `dedupByLayout`, a category for lead items in any output.
