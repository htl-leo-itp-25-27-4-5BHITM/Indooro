## Why

A store operator usually holds the floor plan as a PDF (architect drawing, fire-escape plan, CAD print). Today the editor only accepts PNG or JPEG, and the error text sends the operator to another program first: `admin-ui/src/editor/underlay.ts` `prepareUnderlay` throws "Nur PNG oder JPEG hochladen. PDF-Seiten bitte zuerst als Bild exportieren.", and `UnderlayPanel.tsx` repeats it as a hint (`PNG/JPEG bis 10 MB. PDF-Seiten zuerst als Bild exportieren.`). Audit `docs/engineering/audit/03-backend-and-digitalization.md` section 10 item 7 lists "PDF page to image in the browser (PDF.js)" under editor productivity, and section 6 (store onboarding) names "no tool to ingest a store plan (PDF/CAD/photo)" as a gap of step 2.

Overlap check (verified in the repository):

- EP-13 `add-floorplan-vector-import` (merged, human tasks open) imports SVG as vector proposals. Its optional section 7 (tasks 7.1 to 7.4, blocked on task 0.5) would read the path operators of a vector PDF and create shelf proposals. That is a different product: proposals instead of a picture. EP-88 does not read operators and does not create proposals; it draws one page into a bitmap and feeds the existing raster underlay (`PUT /api/stores/{id}/layout/underlay`). The idea is therefore not covered by EP-13 and is kept; the shared part (the PDF library, its loading and its budget) is defined here once and EP-13 section 7 should reuse it (see design PD-10).
- EP-19 `add-layout-underlay-calibration` (merged) calibrates a raster underlay from reference points. EP-88 produces the raster that EP-19 and the two-point dialog then calibrate. Unchanged.
- EP-108 `bound-pdf-parsing-time-and-memory` and EP-22 `add-belegplan-pdf-catalog-import` bound the server-side PDFBox text extraction (`PdfImportService`, catalogue "Belegplan"). That path never renders pages and is not touched. The browser path never uploads the PDF, so the server limits of EP-108 do not apply to it and nothing is duplicated; the server keeps validating the produced image exactly as for any uploaded PNG/JPEG (`LayoutUnderlayService`: 10 MB, magic bytes, side at most 8000 px).

## What Changes

- "Grundrissbild" panel of the store editor accepts a PDF file as well. The PDF is opened in the browser, the operator picks one page (default page 1), sees a preview and confirms. The page is rendered to a canvas (white background, long side at most 4000 px, same cap as `prepareUnderlay`), encoded as PNG and sent through the existing underlay route. Only the image leaves the browser; the scale stays unset (`scaleMPerPx` null) so the existing calibration dialog is still required.
- PDF.js (`pdfjs-dist`, Apache-2.0, exact version pinned, 6.5.438 at planning time) is a build-time `devDependency`. Two of its files (`pdf.min.mjs`, `pdf.worker.min.mjs`) are copied unchanged, hash-verified, to `dist/vendor/pdfjs/<version>/` after `vite build`. They are not part of the Rollup module graph, so `initialJS`, `totalJS` and the per-chunk limit of `check:bundle` do not move. The code that loads them is a small lazy chunk; the library is fetched only when the operator chooses a PDF.
- Bundle gate: a new explicit, optional group `vendorLazy` (own raw and gzip limit, measured plus 10 percent) makes the vendored files visible instead of hidden. `initialJS` stays at 300000 raw, nothing existing is raised (D-14).
- Licence handling: `admin-ui/THIRD-PARTY-NOTICES.md` (new), the Apache-2.0 text copied next to the served files, and a test that ties version, notice and manifest together.
- Bounds: file at most 20 MiB, at most 50 pages, pixel cap, 30 s deadline, own `Worker` that is terminated on cancel or timeout, scripting, XFA and WebAssembly off, damaged pages fail loudly.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `editor-floorplan-underlay`: ADDED requirements for PDF page as underlay source, bounded rendering, on-demand same-origin loading and the server limits of the result.
- `admin-ui-bundle-gate` (capability of the unarchived changes `split-admin-ui-bundle-by-route`, `split-editor-shared-contracts-chunk`, `lazy-load-store-only-editor-panels`): ADDED requirements for vendored lazy assets and their budget group.

## Impact

- Admin UI files: new flat files in `admin-ui/src/editor/` (`pdfPage.ts`, `pdfjsLoader.ts`, `renderPdfPage.ts`, `PdfPagePicker.tsx`, tests next to them because `npm test` only globs `src/editor/*.test.ts`), edits in `underlay.ts` (shared `canvasToUnderlay`, hint text) and `UnderlayPanel.tsx` (file input accepts `application/pdf`, lazy picker), new `admin-ui/scripts/vendor-pdfjs.mjs`, `admin-ui/scripts/pdfjs-vendor.json`, `admin-ui/scripts/generate-pdf-fixtures.mjs`, edits in `bundle-gate.mjs`, `check-bundle-budget.mjs`, `bundle-budget.json`, `package.json` (devDependency, `build` script), `package-lock.json`, `admin-ui/THIRD-PARTY-NOTICES.md`, `admin-ui/README.md`, `tests/browser/editor-underlay-pdf.spec.ts`, fixtures `admin-ui/tests/fixtures/pdf/`, one doc paragraph in `docs/pilot-readiness/operations/MARKT_EINRICHTEN.md`.
- Backend and API: none. No migration, no OpenAPI or generated-type change, no contract lane work. The CSP (`application.properties`, `script-src 'self'`) is not changed; the design is built to work with it (PD-6).
- Dependencies: one new npm package, `pdfjs-dist` (Apache-2.0), exact pin, `devDependencies`. Needs the team decision TD-22 before implementation (status `blocked-team`). Its optional dependency `@napi-rs/canvas` (Node only) appears in `package-lock.json` and is never shipped.
- Depends on: nothing hard. Soft: EP-13 (shared PDF.js decision and loader), EP-112 `lazy-load-store-only-editor-panels` (in progress, edits `UnderlayPanel.tsx` import and `chunk-groups.mjs`: implement after it is merged), EP-100 and EP-111 (merged, define the gate), EP-19 (merged, calibration of the result).
- Shared files that can conflict: `UnderlayPanel.tsx` and `chunk-groups.mjs` (EP-112; EP-85 `add-read-only-editor-mode-for-viewers` may touch `LayoutEditor.tsx` and disable the panel for viewers), `underlay.ts`, `bundle-gate.mjs` and `bundle-budget.json` (any later admin-ui change), `package.json`/`package-lock.json`, `generate-plan-fixtures.mjs` is not touched (EP-13 owns it).
- Cloud class: 1 (unit tests, build checks and Chromium Playwright on Linux). The packaged-by-Quarkus check and a real plan are `(Lokal: ...)` and `(Mensch: ...)` tasks.
- Not in the change: vector extraction from PDF (EP-13 section 7), OCR, text selection, multi-page or multi-floor import, password prompts, paper-scale presets (for example 1:100) that pre-fill calibration, PDF storage on the server, SVG as underlay, any server-side rendering (PDFBox), shipping PDF.js fonts, CMaps or WebAssembly decoders.
