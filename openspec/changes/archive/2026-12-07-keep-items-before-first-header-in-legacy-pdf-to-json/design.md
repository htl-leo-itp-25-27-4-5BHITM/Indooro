## Context

`parseExtractedText` has two branches. Without a header the whole text is one block with category/meter `?`. With headers, each block runs from a header start to the next one, so `normalized[0, firstHeader.start)` is skipped. `parseDetailedPages` instead walks line by line with a "current header" that is `null` at first and flags such items `BELEGPLAN_NO_HEADER`. The legacy endpoint maps items to `ProductJson(id, name, layoutCode)`.

## Goals / Non-Goals

Goals: the legacy conversion returns the same set of products (by layout code) as the detailed parser for any text; no silent loss. Non-goals: any change of the HTTP response, a warning channel on the legacy endpoint, retirement of the endpoint, changes to the detailed parser.

## Decisions

1. **Keep the lead items with category `?`, meter `?`.** This is exactly what the no-header branch does and what the detailed path does (its items have `headerCategory` null). Category and meter are not part of `ProductJson`, so the value is invisible to API clients and only matters for `ImportItem` consumers inside the backend (`importFromPdfAsJson`, `importProductsFromPdf`: both ignore or serialise it).
   - Alternative: fail the request with a German message naming the count of unattached lines (the queue idea's second option). Rejected: a new error on a 200 path is a contract change (new 4xx/422 code, oasdiff entry, R6), it would make previously working uploads fail, and the detailed path already proves keeping them is acceptable.
   - Alternative: report them as a field in the response. Rejected: changes the array response schema into an object or adds a header; contract change.
   - Alternative: retire the legacy endpoint in favour of the import session. Rejected for this change: the endpoint is specified (`pdf-catalog-import`, `shared-api`), has role and budget tests and an operations document; removal needs a team decision (open question 1).
2. **Implementation.** After the header scan, `int first = headers.get(0).start; if (first > 0) out.addAll(parseItemsInBlock(normalized.substring(0, first), "?", "?"));` before the header loop. `parseItemsInBlock` ignores lines without an item match, so a lead block of only noise or a header-less preamble adds nothing.
3. **Dedup.** `dedupByLayout` keeps the first item per layout code; the lead block comes first, so a layout code that appears above and below the first header keeps the lead occurrence, the same as document order in the detailed parser (`duplicateLayoutCodes` counts it there).

## Error cases and risks

- A document whose preamble contains item-like lines that are not products (for example a legend row) now yields extra items. The same lines are already returned when no header exists, and the detailed path flags them for review. Accepted; open question 2.
- Existing property tests (`PdfImportServicePropertyTest`) compare items for generated text that starts with a header; noise generators insert non-item text. Task 1.4 runs them to confirm.

## Migration

None. Behavioural change only for PDFs with item lines above the first header: they gain the missing products. A re-import of such a PDF into an existing catalogue may now propose more rows; the admin reviews the JSON before persisting (the endpoint persists nothing).

## Open questions for the team

1. Should `POST /api/convert/pdf-to-json` be retired in favour of the import session (EP-22), given `x-indooro-consumers: [none]`? Not decided here.
2. Should lead items be flagged for the admin (needs a response change, lane `contract`, R6)? Not decided here.
