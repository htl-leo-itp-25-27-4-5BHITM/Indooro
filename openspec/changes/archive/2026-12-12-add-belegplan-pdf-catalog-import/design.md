## Context

Verified state:

- `PdfImportService` (`backend/indooro_server/src/main/java/at/htl/service/PdfImportService.java`): PDFBox `PDFTextStripper` with `setSortByPosition(true)`, limits `MAX_PDF_BYTES` 10 MB and `MAX_PDF_PAGES` 50 (`PdfInputException`, answered 400), `HEADER_ANYWHERE` = `BELEGPLAN:\s*KATEGORIE\s+(\d{1,9})\s*-\s*METER\s+(\d{1,9})`, `ITEM_LINE` = `(B(\d{1,3})-P(\d{1,3}))\s+(\d{1,9})\s+(.{1,200}?)\s+((\d{1,9})/(\d{1,3})/(\d{1,3})/(\d{1,3}))\s*$`, `dedupByLayout` keeps the first item per layout code, `isGarbageName` drops header words. Record `ImportItem(id, category, meter, pos, level, position, name, layoutCode)`.
- `PdfExportService.generatePdf(List<Product>)` writes exactly the text format the parser reads (one A4-landscape page per category and meter, header, `B<level>` shelf labels, item list). `PdfImportServiceBoundsTest.exportThenImportRoundTripReturnsItems` proves the round trip: layout code `1/1/2/3` becomes level 2, position 3. So layout code part 3 is the level (`fach`) and part 4 the position (`reihe`).
- `ImportResource` (`/api/convert/pdf-to-json`): `@RolesAllowed("admin")`, `adminAccessService.requireAdmin()`, multipart field `file`, returns `ProductJson(id, name, layoutCode)`; `PdfBoundsResourceTest` and `LegacyWriteSecurityMatrixTest` cover it. The body limit is `quarkus.http.limits.max-body-size=14M` (`application.properties`).
- EP-15 (`openspec/changes/add-catalog-import-sessions`, not merged at planning time) defines: sessions under `/api/stores/{storeId}/catalog/import-sessions`, rows `{line, id?, name, price, layoutCode, regalLabel?}`, reason codes (`ID_INVALID`, `ID_DUPLICATE_IN_FILE`, `ID_AMBIGUOUS`, `NAME_EMPTY`, `NAME_TOO_LONG`, `PRICE_MISSING`, `PRICE_INVALID`, `LAYOUT_CODE_FORMAT`, `FACH_OUT_OF_RANGE`, `REIHE_OUT_OF_RANGE`, `SHELF_NOT_FOUND`, `SHELF_LABEL_MISMATCH`), diff classes NEW/CHANGED/UNCHANGED/MISSING/REJECTED, `options jsonb` on the session, a read port for the store's own products, 10 000 rows per session, roles `admin`, `region-manager`, `store-manager` plus `requireStoreAccess`, audit category `PRODUCT_CATALOG`. Names below that come from EP-15 must be checked against the merged code (task 0.2).
- `assets/Demo_Belegplan.pdf` (checked in, team demo) has a different layout: a two-column "ALT / NEU" list of layout codes (relocation plan), no `BELEGPLAN: KATEGORIE` header and no item lines. The current parser returns an empty list for it.
- Decision AD-12 (`ARCHITECTURE-DECISIONS.md`): catalogue re-import is a session with preview. AD-10: human in the loop. `CLOUD-ROUTINE.md` section 0: no real retailer data in the repository, no invented real documents.

## Goals / Non-Goals

**Goals:**
- A Belegplan PDF becomes an EP-15 session whose preview shows every product, every problem and every ignored line before anything is written.
- Nothing is lost silently: ignored lines, duplicate layout codes and inconsistent items are counted and listed.
- No invented data: no price, id or shelf is guessed; unsupported PDFs are rejected with a reason.
- A partial Belegplan never removes products outside its categories and meters.

**Non-Goals:**
- OCR, table detection for other layouts, the ALT/NEU document, prices from the PDF, interactive price entry, changes to `/api/convert/pdf-to-json`, changes to the diff, apply or rollback logic of EP-15 beyond the two small hooks below.

## Decisions

### 1. Route: PDF into an EP-15 session on the server

Alternatives: (a) a client-side PDF parser (pdf.js) that creates a normal session from the browser; (b) extend `/api/convert/pdf-to-json` to persist; (c) a server endpoint that parses and creates the session. Chosen: (c). The parser, its limits and its tests already live in the backend (PDFBox), the session service is a backend service, and the client stays free of a second parser. (b) would mix a utility route with persistence and break `LegacyWriteSecurityMatrixTest`/contract expectations.

`POST /api/stores/{storeId}/catalog/import-sessions/belegplan`, `multipart/form-data`: `file` (PDF, required, at most 10 MB, 50 pages), `prices` (CSV, optional, at most 256 KiB, at most 10 000 lines). Roles and scope as EP-15. Result 201 with `{ session: <EP-15 session>, report: <ParseReport> }`; an identical PDF (SHA-256) and price list while an OPEN session exists answers 200 with that session (same rule as EP-15's `rows_sha256`).

### 2. Parser result with report

`PdfImportService.parseDetailed(byte[] pdf)` returns `BelegplanParseResult(List<BelegplanItem> items, ParseReport report)`. It extracts text per page (so page numbers are known), reuses `HEADER_ANYWHERE` and `ITEM_LINE`, and does not call `dedupByLayout`. `parseExtractedText`/`importFromPdf` stay as they are (existing tests unchanged).

```
BelegplanItem { int page, int line, String pos, int level, int position, Integer id, String name, String layoutCode,
                String headerCategory, String headerMeter }   // header values null when outside any header
ParseReport  { int pages, int textLines, int itemLines, List<HeaderInfo> headers /* category, meter, page, itemCount */,
               int unparsedItemLines, List<IgnoredLine> ignored /* page, line, text (max 80 chars), at most 200 */,
               int itemsOutsideHeader, List<DuplicateLayout> duplicateLayoutCodes, int inconsistentItems }
```

An item candidate is a trimmed line that starts with `B\d{1,3}-P\d{1,3}\b`. If it does not match `ITEM_LINE` it counts in `unparsedItemLines` and is listed in `ignored`. Other non-matching lines (titles, "ERSTELLT:", shelf labels) are noise and only counted in `textLines`.

### 3. Consistency checks (parser level, pre-rejection)

For every item with a header: the layout code's first two parts must equal header category and meter as integers (`BELEGPLAN_HEADER_MISMATCH`); layout code part 3 must equal `level` and part 4 `position` of the POS marker (`BELEGPLAN_POS_MISMATCH`); an item outside any header is `BELEGPLAN_NO_HEADER`. Each failing item is still turned into a row but with a pre-rejection `{code, text}` (German text names the line and both values). Reason: the row's `id` must count as "seen" in EP-15's MISSING rule (a rejected row never causes a removal), so the item cannot simply be dropped. A matching header is not required by shelf matching in EP-15, which checks layout code against the ACTIVE layout; these two checks catch text-extraction damage that still yields a valid-looking code.

Alternative considered: make these checks warnings. Rejected: a wrong shelf is the exact failure that makes navigation lead to the wrong place.

### 4. Mapping to EP-15 rows and prices

Row: `line` = running item number in PDF order, `id`, `name` (as parsed, NFC, trimmed), `layoutCode`, no `regalLabel` (the PDF has none), `price`:
1. price list entry for the id (`id;preis` or `id,preis`; header line optional; decimal comma accepted; invalid number lines are reported in `report.priceListIssues` and ignored);
2. else the price of the store's own product with that id (read through EP-15's read port, one read per session);
3. else null, so EP-15 validation REJECTS the row with `PRICE_MISSING`. No default price. Consequence: a new product from a Belegplan needs a price list; known products keep their price and get their shelf updated. The text of `PRICE_MISSING` in this session type names the price list option.

An item without `id` cannot occur (`ITEM_LINE` requires an id), so EP-15's name+layout fallback is not used here.

### 5. Hooks in EP-15 code (small, tested there)

- Row-level pre-rejection: `SessionRowInput` gets an optional `preRejection {code, text}`. The planner turns such a row into REJECTED with that reason before any other check (id duplicate check still applies). Public EP-15 JSON create body is unchanged; the field is internal.
- Session options `missingScope` (list of `"category/meter"`) and `removeMissingBlockedReason` (code or null) stored in `options jsonb`. MISSING is computed only for own products whose layout code starts with `category/meter/` of an entry in `missingScope` (absent scope = whole store, EP-15 behaviour). Apply with `removeMissing=true` and a non-null `removeMissingBlockedReason` answers 409 `BELEGPLAN_UNPARSED_LINES: ...`.
- For Belegplan sessions `missingScope` = the distinct (category, meter) pairs of the headers found, and the blocked reason is set when `unparsedItemLines > 0` or `itemsOutsideHeader > 0`.

Alternative: copy the planner for Belegplan. Rejected: two diff implementations drift.

### 6. Unsupported input

Checks in this order, each a 4xx with `CODE: German text` as in EP-15: not a PDF or `Loader.loadPDF` fails or PDF is encrypted (422 `PDF_UNREADABLE`); size or page limit (400, existing `PdfInputException` texts); all pages without extractable text (422 `PDF_NO_TEXT_LAYER`: "Das PDF enthält keinen Text (vermutlich ein Scan). OCR wird nicht unterstützt."); text but no item line (422 `BELEGPLAN_NO_ITEMS`, report attached, so the operator sees the headers and ignored lines); more than 10 000 items (422 `TOO_MANY_ROWS`, EP-15 limit). No session is created in these cases.

### 7. Persistence of the report

Table `belegplan_import_reports(session_id uuid primary key references catalog_import_sessions(id) on delete cascade, source_sha256 text, prices_sha256 text null, report jsonb, created_at timestamptz)`. Purged with the session (cascade; EP-15 retention). `GET /api/stores/{storeId}/catalog/import-sessions/{sessionId}/belegplan-report` returns it (404 for sessions of other origin). The PDF itself is not stored; only its hash and the report (names of products are not stored here, only counts and at most 200 ignored lines of 80 characters).

### 8. Admin UI

`CatalogImport.tsx` gets a second entry "Belegplan (PDF)" next to the CSV import. `BelegplanImportPanel.tsx`: file inputs (PDF, optional price list), upload with progress and abort, then the report: headers table (Kategorie, Meter, Seite, Artikel), counters (erkannt, ignoriert, uneinheitlich, ohne Kopfzeile), a collapsible list of ignored lines, the price-list issues, and a banner when removal is blocked. "Weiter zur Vorschau" opens the existing EP-15 session panel for the returned session. All texts German; no new design primitives. The provenance of the data is the file name and SHA-256 stored in the session, shown in the panel.

### 9. Fixtures and provenance

Tests build PDFs with `PdfExportService` from synthetic products (names like "Testprodukt 17"), plus two small checked-in synthetic fixtures under `backend/indooro_server/src/test/resources/belegplan/` produced by a test helper and then committed: `damaged-lines.pdf` (one line cut, one POS mismatch, one duplicate layout code) and `image-only.pdf` (a PDF page with a drawn rectangle and no text). No file from `backend/indooro_server/*.pdf` or `assets/` is used. README next to them states "synthetisch erzeugt".

## Risks / Trade-offs

- The parser is a regex on PDFBox text order. A retailer PDF with another layout yields `BELEGPLAN_NO_ITEMS` or many unparsed lines. That is the intended failure mode; the first real file is a `(Mensch)` step and may need a parser change in a follow-up change.
- Text extraction can reorder tokens within a line. The consistency checks catch part of it; they do not prove correctness. The preview remains the safety net.
- Rows without a price list for new products are all rejected; operators of a pilot may want a default price. Not decided here (Open Questions).
- Hooks touch EP-15 code; if EP-15 changes names or file layout before merge, tasks 0.2 and 3.x must adapt. The behaviour in the spec does not change.
- Provisional: 256 KiB price list, 200 listed ignored lines, 80 characters per listed line.

## Migration Plan

Additive table, additive endpoints, additive UI tab. Rollback: redeploy the previous image; the table stays unused. No data migration. `/api/convert/pdf-to-json` is untouched.

## Test Strategy

- Default Linux suite (no database): `PdfImportServiceDetailedTest` (report fields, no dedup, header and POS mismatch, outside header, unparsed candidate, image-only and encrypted PDFs, limits), `PriceListParserTest`, `BelegplanRowMapperTest` (price precedence, pre-rejection, scope), `BelegplanImportServiceTest` with the EP-15 in-memory session store (create, replay, scoped MISSING, blocked removal), `BelegplanImportResourceTest` (multipart, roles, 401/403/400/422/201/200). Round trip: export synthetic products with `PdfExportService`, import through the new route, expect all NEW or UNCHANGED.
- With services (EP-15's Postgres and OpenSearch CI containers): migration applies; apply a Belegplan session and roll it back (hash equality), scoped removal leaves other categories untouched.
- Admin UI: unit tests for the client and report helpers, Playwright with mocked API for upload, report, blocked removal banner, continue to preview.
- `(Mensch)`: first real retailer PDF (provenance and permission first).

## Definition of Done

- A synthetic Belegplan with 40 products imported twice through the route: first run 40 NEW (or CHANGED for existing), second run 0 NEW and 0 CHANGED.
- A PDF with one damaged item line reports `unparsedItemLines = 1`, and apply with `removeMissing=true` answers 409; without removal the apply works.
- An image-only PDF answers 422 `PDF_NO_TEXT_LAYER` and creates no session.
- A Belegplan covering category 310 meter 2 never lists products of other categories as MISSING.
- `npx -y @fission-ai/openspec@1.3.1 validate add-belegplan-pdf-catalog-import --strict` green.

## Open Questions

- (Mensch: Team-Entscheid) May the team use the real Belegplan PDFs in the repository (`Belegplan_ocr.pdf`, `mein_plan.pdf`) as fixtures, and who may confirm their provenance? Until then only synthetic fixtures are used.
- (Mensch: Team-Entscheid) New products without a price: keep REJECTED `PRICE_MISSING` (proposed), allow price 0, or add an interactive price column to the review step?
- (Mensch: Team-Entscheid) Is the "ALT / NEU" relocation list (`assets/Demo_Belegplan.pdf`) a document the retailer really sends? If yes, it needs its own change (relocation of layout codes, interacts with EP-44).
- Does the retailer's real Belegplan use the same line format as `PdfExportService` output? Unknown until a real file is checked.
- Should a header-less item be allowed when the layout code is valid? Proposed: pre-rejected.
