## Why

EP-108 (`bound-pdf-parsing-time-and-memory`) added `PdfDecodedSizeGuard`
(`backend/indooro_server/src/main/java/at/htl/service/PdfDecodedSizeGuard.java`). It counts the decoded bytes of the page
content streams and of the form XObjects reachable from the page resources, against 32 MiB per page and 128 MiB per
document (`PdfParseLimits.maxDecodedPageBytes`, `maxDecodedTotalBytes`). Its Javadoc and `countResources` (line 79:
`if (!(xo instanceof PDFormXObject form)) continue;`) follow nothing else. The EP-108 design (Risks) and PR #477 name
"tiling patterns, Type 3 glyph procedures, fonts" as not covered. The queue row for EP-118 also lists images.

I checked each of the four on 2026-12-07 with PDFBox 3.0.1 (the version in `backend/indooro_server/pom.xml`), a 64 MiB
heap (`java -Xmx64m`) and a PDF generated in the probe (a `FlateDecode` stream of about 150 KB on disk that inflates to 150 MiB of `q Q `),
run through a plain `PDFTextStripper.getText`, which is what `PdfImportService.extractPages` runs after the guard:

| Vector | Reachable by the text extraction? | Probe result |
|---|---|---|
| Type 3 glyph procedure (`/CharProcs`) used by a shown glyph | Yes: `PDFStreamEngine.processType3Stream` decodes the whole procedure into the heap | `OutOfMemoryError` |
| Embedded font program (`/FontFile2`, same for `/FontFile`, `/FontFile3`) of a font used by a shown glyph | Yes: the font is loaded when `Tf` selects it, and the program is decoded into a byte array | `OutOfMemoryError` |
| Tiling pattern (`/Pattern`, `/P1 scn`) | No: `PDFTextStripper` registers no colour operators, so `scn` is ignored and the pattern stream is never decoded | parsed, no error (the 150 MiB pattern is not read) |
| Image XObject | No: the stripper never draws or decodes images | parsed, no error (150 MiB image stream with `/I1 Do`, not decoded) |

So two of the four are a real, reachable heap bomb that the 10 MiB, 50 page and time limits do not stop (the size of the
file is tiny, the time is short), and two are not reachable with this code. This change covers the two reachable
vectors and does not add code for patterns and images. If the extraction ever draws (a rendering feature), the
patterns and images must be counted then; the design says so under Non-goals.

Source: EP-108 design.md "Risks" (remaining memory risk), PR #477 residual risk, queue row EP-118.

## What Changes

- `PdfDecodedSizeGuard` additionally counts, with the same filter-chain counting sink, the same counters and the same
  limits (no new number):
  - the content streams in `/CharProcs` of every Type 3 font in the resources of the page, of a reachable form and of a
    reachable Type 3 glyph procedure, and the forms and fonts in the `/Resources` of such a procedure;
  - the font program streams (`/FontFile`, `/FontFile2`, `/FontFile3`) of every font dictionary in the same resources,
    including the descendant font of a Type 0 font.
- The walk goes over the raw COS dictionaries. `PDResources.getFont(name)` is not called, because loading a `PDFont`
  already decodes the font program, which is the memory spike the guard is there to prevent.
- Font programs are counted once per document (a font reused on 50 pages is one program, and PDFBox caches the loaded
  font); glyph procedures are counted like forms (once per page). Both count against the existing page and total caps.
- Depth: the existing `MAX_DEPTH = 16` (the constant of EP-108, also `PdfImportService.MAX_FORM_NESTING`) and the
  existing `onPath` cycle check cover the new edges (form to font, font to glyph procedure, glyph procedure to form).
  `BudgetedStripper.showType3Glyph` repeats the cycle and depth check next to `showForm` as defence in depth.
- All violations throw the existing `PdfBudgetExceededException(MEMORY)` and answer the existing 422 `PDF_TOO_COMPLEX`.
  No new exception, code, field, constant or configuration key.
- Tests with PDFs generated in the test (hand-deflated, as `PdfBombFixtures` does): a glyph-procedure bomb, a font-file bomb,
  a Type 0 descendant font bomb, a bomb behind a form, a self-referencing procedure, a legitimate real-size font and
  Type 3 font that must still parse, plus pins for the two vectors that are not reachable.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `pdf-catalog-import`: ADDED requirement "The decoded-size guard covers Type 3 glyph procedures and embedded font
  programs". The EP-108 requirements (`bound-pdf-parsing-time-and-memory`) are not archived yet, so this change adds a
  separate requirement and does not modify theirs (see the design, decision 6).

## Impact

- Backend files: `service/PdfDecodedSizeGuard.java` (new walk over fonts and glyph procedures, about 80 lines),
  `service/PdfImportService.java` (`BudgetedStripper`: one `showType3Glyph` override, about 15 lines). No change in
  `PdfParseLimits`, `PdfParseBudget`, `PdfBudgetExceededException`, the resources or the services that call the parser.
  Tests: additions to `service/PdfBombFixtures.java` and `service/PdfImportServiceBudgetTest.java` (both exist on
  `eng/integration`).
- API: none. 422 `PDF_TOO_COMPLEX` already exists (EP-108). No `openapi.yaml` change, no contract gate.
- Migrations and dependencies: none (PDFBox 3.0.1 stays). Depends on EP-108 (merged). EP-106/EP-110 etc. do not touch these files.
- Shared files that can conflict: `PdfImportService.java` and `PdfDecodedSizeGuard.java` (any other Belegplan change;
  none is in progress at planning time, checked in `docs/engineering/backlog.yaml`).
- Size: about 250 changed lines (code about 100, tests about 150). One session. Cloud class 1: all of it runs on Linux with
  `./mvnw -B test -Dtest=...` in `backend/indooro_server`.
- Not in this change: tiling patterns and images (not reachable, see table; no code), ToUnicode CMaps, ICC colour
  profiles and other streams that a font may carry (not probed; open question 2 of the design), rendering, any change
  of the 10 MiB, 50 page, 32 MiB or 128 MiB limits, the stream cache, the time budget, the text caps, and `PdfExportService`.
