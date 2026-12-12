## Context

`PdfImportService.extractPages` loads the document with the capped stream cache, checks encryption and page count, calls
`PdfDecodedSizeGuard.check(doc, limits, budget)` and then extracts text page by page with `BudgetedStripper`. The guard
(EP-108, 1a and 1b) walks, per page, the `/Contents` streams and `PDFormXObject`s found through
`PDResources.getXObjectNames()`, with a per-page `visited` set (identity), an `onPath` set (cycle = MEMORY), the depth cap
16 and the counters `page`/`total` against `maxDecodedPageBytes` (32 MiB) and `maxDecodedTotalBytes` (128 MiB). Counting
decodes the last filter into a `CountingSink` and holds intermediate stages in a `CappedBuffer` limited by the same
counters, so the guard itself never holds more than the cap.

PDFBox 3.0.1 reads some other streams completely into the heap while the stripper runs. I probed this on 2026-12-07
(tool: a throw-away Java class, `java -Xmx64m`, PDFBox 3.0.1 jars from `~/.m2`, 150 MiB inflated from about 150 KB):
a Type 3 glyph procedure whose shown code has no `/Widths` entry (width fallback `getWidthFromFont`; the stripper never runs the procedure) and an embedded `/FontFile2` of a shown font both end in `OutOfMemoryError`; a
tiling pattern selected with `scn` is parsed without any decoding, because `PDFTextStripper` registers only text, state and
`Do` operators. An image XObject drawn with `Do` is not decoded either (same probe, 150 MiB, parsed). See the table in `proposal.md`.

## Goals / Non-Goals

Goals: the two reachable vectors are bounded by the limits of EP-108 and fail as `PdfBudgetExceededException(MEMORY)`
before extraction; legitimate PDFs (real fonts of a few MiB, Type 3 fonts with small glyph procedures) still parse; tests
use generated PDFs only.

Non-goals: patterns and images (not reachable; counting them would reject nothing and cost code), new limits, new error
codes, rendering support, a proof that no other heap bomb exists.

## Decisions

1. **Reuse the counters and limits.** The new streams go through the existing private `countStream`, so they add to
   `page` and `total` and are bounded by 32 MiB per page and 128 MiB per document. Every number in this change is the
   EP-108 number (`PdfParseLimits.DEFAULT`); the depth is the existing `MAX_DEPTH` 16. Alternative: separate caps for
   fonts (for example 8 MiB per font). Rejected: it would be an invented number and the shared cap already bounds the heap.
2. **Walk the COS dictionaries, never `PDResources.getFont`.** `PDResources.getFont(name)` builds a `PDFont`, and the
   `PDTrueTypeFont`/`PDType1CFont`/`PDType0Font` constructors decode the font program (that is the vector). The guard
   reads `resources.getCOSObject().getDictionaryObject(COSName.FONT)` (a `COSDictionary`), then for each value that is a
   `COSDictionary`: `/Subtype`; for `Type3`: `/CharProcs` streams and the font's own `/Resources`; for `Type0`:
   `/DescendantFonts[0]`; then `/FontDescriptor` and its `/FontFile`, `/FontFile2`, `/FontFile3` if they are `COSStream`s.
   Anything of another type is ignored (a malformed file is not a bomb; the parser answers 422 `PDF_UNREADABLE`
   later as today). The XObject walk also reads raw COS (`/XObject` dictionary, `/Subtype /Form`): `getXObject` builds a `PDImageXObject` and a JPEG2000 image then fails without an image reader (found in review: `Belegplan_ocr.pdf` ended as `PdfUnreadable` since EP-108).
3. **Where fonts are reached from.** From the page resources and from `/Resources` of every counted form (already walked
   by the recursion). Not from the resources of a Type 3 font or of its glyph procedures: `PDFTextStripper` never executes a
   procedure, so nothing in them is reachable. `countResources(PDResources, depth)` is
   extended to also call a new `countFonts(COSDictionary fonts, int depth)`. The `depth` argument and the `depth >
   MAX_DEPTH` check stay as they are, so a form that contains a font and is its own ancestor hits `onPath`.
4. **Count once per document or once per page.** Font programs only: a new `Set<COSBase> fontsSeen` holding the
   program streams (`/FontFile*`; identity, document-wide, not cleared per page). It gates the program stream and nothing
   else; `/CharProcs` are always walked (per-page `visited`). A font used on all 50 pages is one program in `total`; PDFBox caches fonts of one
   document in its resource cache, so this matches the heap. Without it a real 3 MiB font used on 50 pages would count
   150 MiB and a legitimate Belegplan would be rejected. Glyph procedures: counted per page, like forms (`visited`
   is per page), because PDFBox decodes a procedure again at every use and a document-wide set would hide a repeat bomb across pages.
   Within one page the per-page `visited` set makes a procedure count once, as a form counts once.
   Bypass check (many distinct fonts, each under the page cap): every distinct program is added to `page` and `total`, so
   n programs of 30 MiB stop at the 32 MiB page cap on the page that holds the second one, and across pages at 128 MiB in
   total. Several font dictionaries that share one program stream count it once per page (stricter than PDFBox, never looser).
5. **Nesting and cycles.** Only forms nest (existing). A font adds no cycle edge, because the guard does not follow
   font resources. No `BudgetedStripper` override: `LegacyPDFStreamEngine.showGlyph` does not call `showType3Glyph`
   (checked with `javap` on PDFBox 3.0.1), so an override would be dead code. A PDFBox upgrade that starts executing
   procedures in the stripper is not detected by this change; open question 4.
6. **Spec delta kind.** The EP-108 requirements live in `openspec/changes/bound-pdf-parsing-time-and-memory/specs/...`
   (change not archived; `openspec/specs/pdf-catalog-import/spec.md` has no parser-limit requirement yet). A MODIFIED
   delta would need the full current text in `openspec/specs/`, which does not exist. So this change ADDS one
   requirement. After EP-108 is archived, both ADDED sets land side by side in the capability spec.
7. **Time.** The guard calls `budget.checkTime()` per written chunk (existing `add`), so a font program decode is
   cooperative like content streams. No new time logic.

## Data shapes

None. No new type. Private additions to `PdfDecodedSizeGuard`: `Set<COSBase> fontsSeen` (program streams), `countFonts(COSDictionary, int)`,
`countFontProgram(COSDictionary)`.

## Error cases

| Case | Result |
|---|---|
| glyph procedure or font program decodes beyond the remaining page or total allowance | 422 `PDF_TOO_COMPLEX` (MEMORY), no extraction |
| form, font and glyph procedure chain deeper than 16, or a stream on its own path | 422 `PDF_TOO_COMPLEX` (MEMORY) |
| `/FontFile2` etc. that is not a stream, a font without descriptor, a missing `/CharProcs` entry | ignored by the guard; parse behaves as before |
| a corrupt filter in a counted stream (`IOException` in `decode`) | as today for content streams: the `IOException` ends in `PdfUnreadableException` |
| a legitimate font of 3 MiB used on 50 pages | parsed; counted once |

## Risks

- A legitimate retailer PDF with very large embedded fonts: a CJK font can have 10-20 MiB. Counted once per document it
  stays under 128 MiB and under 32 MiB on its first page (it is counted on the page where it is first used). A document with
  five such fonts on one page would be rejected; the first real Belegplan (EP-22 task 7.4, human) confirms. Failure mode is a clear 422.
- `visited` is per page for procedures and `fontsSeen` is per document: the first page that uses a font carries its
  full size against the page cap. This is stricter for the first page than for later ones and cheaper than being wrong.
- The guard decodes font programs a second time (once counting, once in PDFBox). Time is bounded by the budget (checked in `add`) and
  the cap. For a normal 1 MiB font this is milliseconds.
- A counted-once font stays in PDFBox's per-document resource cache (soft references), so up to 128 MiB of distinct font programs can be live at once on a small heap. Same total cap as EP-108; if the real heap is below that, lower `maxDecodedTotalBytes` in a config change, not here.
- Not a proof: other streams that PDFBox may read fully (ToUnicode CMaps, ICC profiles, `/Metadata`) are not probed. See open question 2.
- Memory test at a small heap is not portable in a shared surefire JVM; tests assert the exception and the absence of
  `OutOfMemoryError` with the real bomb sizes the existing `PdfImportServiceBudgetTest` already uses (200 MiB inflated;
  the guard never holds more than the cap).

## Migration

None.

## Open questions for the team

1. Is "font program counted once per document, glyph procedure once per page" the right split, or should every use count
   the same? (Decision 4; stricter variant: per page for both, which rejects a legitimate 50-page document with a 3 MiB font.)
2. Should the same probe be run for ToUnicode CMaps, ICC profiles and `/Metadata` and the guard extended? Not done here
   because none was shown reachable in this change's probes, and each needs its own measurement.
3. If a later change adds rendering (page preview), who owns counting patterns and images then?
4. Resolved in review: the guard counts every `/CharProcs` stream, also when `/Widths` has the code, because it cannot know which codes are shown; a 200 MiB procedure with `/Widths` is rejected (the test pins 20 MiB parses, 200 MiB is rejected).
