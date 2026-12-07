## Context

Verified state (worktree of `eng/integration`, 2026-12-07):

- `admin-ui/src/editor/underlay.ts`: `prepareUnderlay(file)` accepts `image/png` and `image/jpeg` only, at most 10 MB in, down-scales to a long side of at most 4000 px on a canvas, re-encodes (`canvas.toBlob`, quality 0.88), rejects a result above 10 MB and returns `{contentType, imageBase64}`. `UnderlayPanel.tsx` `upload()` calls it and then `api.put(path, prepared)` with `path = /api/stores/{id}/layout/underlay`. The stored underlay has `scaleMPerPx: null` until the calibration dialog runs (EP-19).
- Server: `LayoutUnderlayService` allows PNG and JPEG only (415 otherwise), 10 MB (413), magic-byte check, side 1 to 8000 px. The server never sees a PDF on this path and must not start to.
- Server-side PDF code is `PdfImportService` (PDFBox text layer for the catalogue, EP-22), bounded by EP-108. It extracts text; it does not render. Nothing in this change calls or changes it.
- The browser has no PDF library. Runtime dependencies of `admin-ui/package.json` are `qrcode-generator`, `react`, `react-dom`; every version is exact (no `^`), and `package-lock.json` records integrity hashes. No file in the repository records third-party licences centrally (only per-asset notes such as `backend/.../images/recipes/ATTRIBUTIONS.md`).
- Bundle gate (D-14, `docs/engineering/CLOUD-ROUTINE.md` 3d; `admin-ui/scripts/bundle-gate.mjs`, `check-bundle-budget.mjs`, `bundle-budget.json`): `initialJS` 300000 raw / 100000 gzip (never raised), `totalJS` 805000 / 275000, `css`, and `chunkJS` 120000 raw / 25000 gzip for the largest non-initial, non-worker chunk. `check-bundle-budget.mjs` counts every `.js` and `.css` file found under `dist/`; the manifest decides what is initial. `scripts/chunk-groups.mjs` splits the editor into named groups (`editor-base`, `editor-import`, `editor-analysis`); EP-112 (in progress) reshapes `editor-import`.
- CSP of the backend (`application.properties`): `default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data:; connect-src 'self'`, plus `X-Content-Type-Options: nosniff`. No `worker-src` (falls back to `script-src`), no `wasm-unsafe-eval`, no `blob:`. A script or worker must therefore come from the same origin with a JavaScript MIME type.
- `pdfjs-dist` facts checked on 2026-12-07 with `npm view` and by unpacking the registry tarball of 6.5.438 (these are file sizes, not a build of ours): licence `Apache-2.0`, `LICENSE` file present, no `NOTICE`. `build/pdf.min.mjs` 474284 bytes raw, 135980 gzip (`gzip -9`); `build/pdf.worker.min.mjs` 1271915 raw, 378112 gzip. Together 1746199 raw, 514092 gzip. `types/src/display/api.d.ts` has no `isEvalSupported` option (the text of EP-13 task 7.2 names it; in 6.5.438 it does not exist), but has `enableXfa`, `useWasm`, `wasmUrl`, `stopAtErrors`, `maxImageSize`, `canvasMaxAreaInBytes`, `verbosity`, and `GlobalWorkerOptions.workerSrc` / `workerPort`. The package has an optional dependency `@napi-rs/canvas` (Node rendering) and ships `wasm/`, `cmaps/`, `standard_fonts/`, `iccs/` folders that this change does not serve.

Consequence for the budget: the PDF.js main file alone is about 5.4 times the gzip limit of one lazy chunk (25000) and its worker is larger than the whole `totalJS` raw headroom. No chunking inside Rollup can make it fit, and the rules say these numbers are not raised by the routine. The design therefore keeps PDF.js out of the Rollup graph and measures it in its own explicit group (PD-3, PD-4).

## Goals / Non-Goals

**Goals**
- Operator picks a page of a PDF plan and gets it as underlay in one flow, without leaving the editor.
- PDF.js is fetched only when a PDF is chosen; initial load, `initialJS` and every existing budget are unchanged.
- Bounded, cancellable, deterministic rendering; hostile or broken PDFs end in a German error message, never a hang.
- Pinned, hash-verified, licence-documented third-party code.
- The server contract and server limits do not change.

**Non-Goals**
- Vector extraction (EP-13 section 7), OCR, text layer, annotations, forms, embedded JavaScript.
- Paper-scale presets that pre-fill calibration, password entry, several pages at once.
- Storing the PDF, any backend change, any new API field.
- Raising `initialJS`, `totalJS`, `css` or `chunkJS`.

## Decisions

### PD-1. Browser rendering, no server involvement, no duplication of EP-108

The PDF is read with `File.arrayBuffer()` in the browser, rendered there, and only the resulting PNG goes to the existing `PUT .../layout/underlay`. Alternatives: (a) server-side rendering with PDFBox `PDFRenderer` (needs a new endpoint, ships PDFs over the wire, puts decompression-bomb and time risks on the request thread that EP-108 just bounded, and needs heap for rasterising an A0 page); rejected. (b) Operator exports an image elsewhere (today's behaviour); that is the problem. The server keeps validating the image exactly as any upload, so a manipulated client gains nothing.

### PD-2. Library choice and version

PDF.js (`pdfjs-dist`), Apache-2.0 (the idea fixes this choice; PDFBox is Apache-2.0 too but server only). Exact pin in `devDependencies`: `"pdfjs-dist": "6.5.438"` (latest on 2026-12-07; the implementer re-checks `npm view pdfjs-dist version` and `npm audit` and may pick a newer exact version only if all hashes in `pdfjs-vendor.json` are regenerated by the tests of PD-3). It is a `devDependency` because the application code never imports it through Rollup (PD-3); only `vendor-pdfjs.mjs` reads it at build time. The lock file will also record the optional `@napi-rs/canvas` binaries of the platform; that is accepted, not shipped, and its licence is checked in the same notice task. Known history that the pin must stay clear of: CVE-2024-4367 (arbitrary JavaScript through font handling, fixed in 4.2.67); 6.5.438 is far above it, and scripting stays off anyway (PD-6).

### PD-3. Vendored lazy assets outside the Rollup graph

`admin-ui/scripts/vendor-pdfjs.mjs` runs after `vite build` (`"build": "npm run typecheck && vite build && node scripts/vendor-pdfjs.mjs"`). It reads `scripts/pdfjs-vendor.json`:

```
{ "package": "pdfjs-dist", "version": "6.5.438",
  "files": [ { "from": "build/pdf.min.mjs", "to": "pdf.min.js", "sha256": "<64 hex>" },
             { "from": "build/pdf.worker.min.mjs", "to": "pdf.worker.min.js", "sha256": "<64 hex>" } ],
  "license": { "from": "LICENSE", "to": "LICENSE", "sha256": "<64 hex>" } }
```

checks that `node_modules/pdfjs-dist/package.json` has exactly that version and Apache-2.0, checks the sha256 of each source file, and copies them byte for byte to `dist/vendor/pdfjs/6.5.438/`. Any mismatch exits 1 with the file and both hashes. The copies are renamed from `.mjs` to `.js` on purpose: the backend sends `X-Content-Type-Options: nosniff`, and a module or worker with a non-JavaScript MIME type is refused by the browser; `.js` is certain to be served as JavaScript by Quarkus' static handler and by `serve-candidate.mjs`, `.mjs` is not verified (open question OQ-4). `package-candidate.mjs` already copies `dist` recursively, so `admin/next/vendor/pdfjs/...` ships with the candidate (that folder is git-ignored; nothing is committed). `verify-candidate.mjs` is extended to compare the vendor folder.

Alternatives: (a) `import("pdfjs-dist")` through Vite: the main file becomes a chunk of 474284 bytes raw (136 KB gzip) and breaks `chunkJS` (120000 / 25000) and `totalJS` (805000), and the worker breaks `totalJS` as well; rejected, the numbers cannot be met. (b) Raise `chunkJS`/`totalJS`: forbidden by the rules without a team decision, and it would let every later change grow. (c) Load PDF.js from a CDN: violates CSP and the same-origin rule, adds a third-party runtime dependency; rejected. (d) Commit the minified files to git: 1.7 MB blobs in history, no link to the pinned version; rejected in favour of copy-from-lockfile with hash check. (e) Keep the `.mjs` name and rely on the file-name filter of the gate script: it would hide the files from every budget by accident; rejected, the files are measured in PD-4.

### PD-4. Bundle gate: `vendorLazy` group, existing numbers untouched

`bundle-gate.mjs` learns the prefix `vendor/`: files of `dist/vendor/**` are not part of `totalJS`, `chunkJS` or `routeJS`; they are summed into a new optional group `vendorLazy`, with limits in `bundle-budget.json`: raw 1925000, gzip 570000 (measured 1746199 / 514092 on the registry files, plus 10 percent, rounded up to the next 5000, the rule of D-14 for budgets set once). `check-bundle-budget.mjs` prints a `vendorLazy` row and fails above the limit. Guards: the group exists only when the folder exists; a manifest key or an initial or route set that contains a `vendor/` file is an error (a vendor file must never be loaded eagerly); `initialJS`, `totalJS`, `css`, `chunkJS` values in the JSON do not change in this change (a test compares them with the committed values of the base). The adapter code (`pdfjsLoader`, `pdfPage`, `renderPdfPage`, `PdfPagePicker`) is ordinary Rollup code in its own natural lazy chunk, reached through `import("./PdfPagePicker")` from `UnderlayPanel.tsx`; it is deliberately not added to any group of `chunk-groups.mjs`, so the `editor-import` chunk (19584 gzip at the measurement of EP-112's proposal, limit 25000) does not grow. Target for the adapter chunk: below 6000 gzip (estimate, to be measured; the PR states the number). Open: the numbers of `vendorLazy` and the very existence of this group are a gate change, hence TD-22.

### PD-5. Loader: own module Worker, same origin, no fake worker

`pdfjsLoader.ts` exports `loadPdfjs(): Promise<PdfjsApi>` (memoised promise; a failed load is not memoised) with a narrow local interface (`getDocument`, `GlobalWorkerOptions`, `version`) instead of importing the package types, so no type of the dev package leaks into the build and tests can inject a fake. The URL is `${import.meta.env.BASE_URL}vendor/pdfjs/${PDFJS_VERSION}/pdf.min.js` (version constant read from the manifest json at build time through `scripts/pdfjs-vendor.json` import in Vite, equal to `package.json`, enforced by a test), imported with `import(/* @vite-ignore */ url)`. The worker is created by us (`new Worker(workerUrl, { type: "module" })`) and passed as `GlobalWorkerOptions.workerPort`, never as a bare `workerSrc`: PDF.js falls back to running the worker code on the main thread ("fake worker") when a worker cannot start, which would run an untrusted parse on the UI thread and cannot be killed. If `new Worker` throws or posts an error, the load fails with a German message and nothing runs. Owning the `Worker` also gives `worker.terminate()` as the hard stop for timeout and cancel (same pattern as `floorplanWorker.ts` / `useFloorplanImport`). One worker per picker session, terminated when the picker closes. The renderer-worker option of the 6.x API (`rendererSrc`, file `pdf.renderer.min.mjs`) is not used: pages render on the main thread canvas, which is simpler and needs one file less (OQ-6 notes it as a later optimisation).

### PD-6. Document options (security and CSP)

`getDocument({ data, enableXfa: false, useWasm: false, stopAtErrors: true, maxImageSize: 25000000, verbosity: 0 })` and nothing else enabling features: no `enableScripting`, no sandbox file (`pdf.sandbox`, QuickJS) is ever requested, no `standardFontDataUrl`, `cmapUrl`, `wasmUrl`, `iccUrl`. Effects, stated as limits to the operator in the README: pages that rely on JPEG 2000 or JBIG2 images (the wasm decoders) and on CJK CMaps or non-embedded standard fonts may render without those parts; with `stopAtErrors` a page that fails to decode is an error instead of a silently incomplete plan. Reasoning: an underlay that silently misses walls is worse than an error (AD-10 "wrong shelves are worse than missing ones"). `useWasm:false` is required by the CSP (no `wasm-unsafe-eval`); the CSP is not loosened (OQ-5 asks whether the team wants JPX/JBIG2 support enough to change it). The exact option names are checked against `types/src/display/api.d.ts` of the pinned version in task 3.1; `isEvalSupported` does not exist in 6.5.438 and is not used. Network: all PDF bytes are passed as `data`; the library gets no URL, so it makes no request except for the two vendored files. A Playwright test asserts that no request leaves the origin and no CSP violation is logged.

### PD-7. Limits

| Limit | Value | Where |
|---|---|---|
| File size | 20 MiB (EP-13 uses the same figure for plans; server catalogue PDFs are 10 MiB, but those are text lists) | `pdfPage.ts` `MAX_PDF_BYTES`, checked before reading |
| Header | first 1024 bytes contain `%PDF-` | `pdfPage.ts` `looksLikePdf` (the file name and `File.type` are not trusted) |
| Pages | at most 50 (`MAX_PDF_PAGES`, the figure of `PdfImportService`); more is an error, no partial list | after `getDocument` resolved, `numPages` |
| Page choice | integer 1..numPages, default 1 | picker |
| Output long side | at most 4000 px, same as `prepareUnderlay`; scale = min(4000 / max(w,h) of the 72 dpi viewport, 4) so a tiny page is not blown up beyond 4 px per point | `pdfPage.ts` `renderScale` |
| Output pixels | at most 16,000,000 (4000 x 4000) | `renderScale` |
| Time | 30 s from "Seite laden" to encoded image; at expiry the worker is terminated | `renderPdfPage.ts` |
| Result size | PNG at most 10 MB (server limit); if larger, long side steps down 4000, 3000, 2000, 1500 and retries; still too large: error | `renderPdfPage.ts` ladder |
| Server | unchanged: 10 MB, PNG/JPEG magic bytes, side at most 8000 | `LayoutUnderlayService` |

The numbers are decisions of this design, not measurements. OQ-1 asks whether 20 MiB / 50 pages are right.

### PD-8. Rendering faithfulness

`page.getViewport({ scale })` already applies the page `/Rotate` and the crop box. The canvas is filled opaque white before rendering, because a PDF page has no background and a transparent PNG would show the editor grid through the plan. Annotations are not rendered (`annotationMode` off, `intent: "display"`); forms and layers are not interactive. PNG is the default output (line drawings stay crisp; JPEG would smear thin lines). The picker preview is the same render at a smaller scale (long side 600 px) so the operator sees what will be stored; confirmation then renders the full size.

### PD-9. Shared encoding with the raster path

`underlay.ts` gets one exported function `canvasToUnderlay(canvas, contentType, quality)` extracted from `prepareUnderlay` (the existing `toBlob` plus `FileReader` plus size check, same German messages). `prepareUnderlay` calls it, so existing behaviour and `underlay.test.ts` stay unchanged; the PDF path calls it with `image/png`. The hint and error texts change: the PNG/JPEG error text no longer says "PDF-Seiten bitte zuerst als Bild exportieren" for a PDF (a PDF is now accepted) but still rejects every other type, SVG included, now with "Nur PNG, JPEG oder PDF hochladen." (existing scenario "Wrong file type" stays true).

### PD-10. Relation to EP-13 section 7 (vector PDF)

If the team accepts EP-13 task 0.5, its `floorplanPdf.ts` should call `loadPdfjs()` of this change and use the same vendored files, vendor script and `vendorLazy` budget. Whichever change merges second adapts: if EP-13 section 7 lands first, this change reuses its dependency entry and only adds the render path; if this change lands first, EP-13 task 7.1 becomes "reuse `pdfjs-vendor.json`" and its `isEvalSupported` wording must be corrected for the pinned version. The decision TD-22 is meant to cover both. The two stay separate changes: different output (bitmap vs proposals), different risk.

### PD-11. Flow and states (German UI)

1. File input of the "Grundrissbild" region now has `accept="image/png,image/jpeg,application/pdf"` and the same `aria-label`. A PDF (by header, PD-7) opens the picker dialog (`<dialog>`, focus trapped, Escape cancels) after the lazy chunk and PDF.js are loaded; a status line `role="status"` says "PDF wird geladen ..." and then "Seite 1 von N".
2. Page number input (`type=number`, min 1, max N) and a preview canvas with a text alternative. Buttons "Abbrechen" and "Seite als Grundriss verwenden" (disabled while rendering).
3. Confirm renders, encodes, `api.put(path, prepared)`, `onChange(saved)`, closes. `scaleMPerPx` stays null, so the existing hint "Maßstab fehlt" shows and the operator calibrates as before.
4. Errors (all German, no stack text): not a PDF, too large, too many pages, password-protected ("Passwortgeschütztes PDF wird nicht unterstützt."), damaged or unsupported content, timeout ("Die Seite konnte nicht in 30 Sekunden gelesen werden."), result too large, worker unavailable. The panel's existing `error` state shows them; the underlay stays as before. A locked underlay (`underlay.locked`) disables the input exactly as today.

### PD-12. Licence and third-party notice

Apache-2.0 requires giving recipients a copy of the licence and keeping notices. `pdf.min.js` keeps the `@licstart` header comment of the upstream file untouched (bytes unchanged, PD-3). The `LICENSE` text is copied next to the files (`dist/vendor/pdfjs/<version>/LICENSE`). `admin-ui/THIRD-PARTY-NOTICES.md` (new, English) lists: package, exact version, licence, source URL (the npm package and the upstream repository), which files are served and from where, which files of the package are not served (wasm, cmaps, fonts, sandbox) and so no component licences of those apply, and the optional dependency not shipped. A unit test reads `package.json`, `pdfjs-vendor.json`, `node_modules/pdfjs-dist/package.json` (skipped with a visible message if the folder is missing) and the notice, and fails if version or licence differ. The npm lock file integrity hash is the pin; the sha256 values are the second pin on what is served. No team legal review is invented: whether Apache-2.0 attribution in the admin UI footer is wanted is OQ-3.

## Data shapes

- `PdfPageChoice { pageNumber: number; numPages: number }`.
- `RenderPlan { scale: number; widthPx: number; heightPx: number }` from `renderScale(pageWidthPt, pageHeightPt, maxSide = 4000)`: `scale = min(maxSide / max(w,h), 4)`, `widthPx = max(1, round(w*scale))`, same for height; rejects non-finite or non-positive sizes and `widthPx*heightPx > 16000000`.
- `PdfErrorCode`: `NOT_PDF | TOO_LARGE | TOO_MANY_PAGES | PASSWORD | DAMAGED | TIMEOUT | RESULT_TOO_LARGE | WORKER_UNAVAILABLE | CANCELLED`, each with one German message in `pdfPage.ts`.
- Result: `{ contentType: "image/png", imageBase64 }`, identical to the output of `prepareUnderlay`, plus the pixel size for the UI.

## Algorithm (render)

1. `file.size > MAX_PDF_BYTES` rejects; read bytes; header check.
2. `loadPdfjs()`, create worker, `getDocument({data: bytes.slice(), ...})` (a copy, because PDF.js transfers the buffer), race with the deadline.
3. `numPages > 50` rejects; pick the page; `getViewport({scale:1})`; `renderScale`; create canvas; fill white; `page.render({canvasContext, viewport})`.
4. `canvasToUnderlay(canvas, "image/png")`; size ladder if above 10 MB.
5. `finally`: `page.cleanup()`, `loadingTask.destroy()`, canvas width and height set to 0, worker terminated when the picker closes.

## Error cases and risks

- Hostile PDF (huge page, endless content stream): bounded by PD-7 (pixels, 30 s, worker terminate); memory spike of a 16 Mpx canvas (64 MB RGBA) is accepted. Rendering runs on the main thread canvas, so a content stream that takes long inside `render` can freeze the tab until the deadline fires: the deadline is checked by a watchdog in the worker-owning code only for parsing; for the main-thread render step the protection is the pixel cap and `stopAtErrors`. Risk R-1; the renderer worker (OQ-6) would remove it. The Playwright fixture set includes a dense-operators page to observe it (human review of the observed time, no invented number).
- Old or odd browsers without module workers or `OffscreenCanvas`: the load step reports `WORKER_UNAVAILABLE`; raster upload keeps working.
- MIME of `.js` under Quarkus is certain, but base path and caching of `/admin/next/vendor/...` behind the real ingress is not checked in the cloud: task 9.2 (Lokal).
- Pinned library ages: a future security fix needs a deliberate bump (version, three hashes, notice) which the tests make a single, reviewable diff.
- Rendering differs between PDF.js and the viewer the operator knows (fonts: no CMap or standard font data). Mitigation: preview before confirm, documented limits.
- Vendor folder is git-ignored with the candidate, so a missing `vendor-pdfjs` step shows only at build: `npm run build` and `check:bundle` both fail if the folder is absent after a build (guard in `check-bundle-budget.mjs` when `pdfjs-vendor.json` exists).

## Migration

None. No data, API or storage change. Rollback: remove the `application/pdf` entry from the input `accept` and the lazy picker; the vendored files are inert without the loader.

## Open Questions (for the team; not decided here)

- **TD-22 / OQ-0 (blocks the change):** Accept `pdfjs-dist` (Apache-2.0, 1.7 MB served only on demand, exact pin, hash-verified) as a build dependency, and accept the new explicit gate group `vendorLazy` (raw 1925000, gzip 570000) next to the unchanged D-14 numbers? Same dependency question as EP-13 task 0.5; one answer should cover both.
- OQ-1: Are 20 MiB and 50 pages the right file and page limits for the plans the pilot stores have? (Server catalogue PDFs use 10 MiB.)
- OQ-2: Output cap 4000 px is the existing raster cap. For an A0 plan that is about 1.2 px per point; is that enough for thin walls? Needs one real plan (Mensch task 9.1).
- OQ-3: Is a visible attribution (admin UI footer or about page) wanted in addition to the notice file and the copied LICENSE?
- OQ-4: Does Quarkus serve `.mjs` as JavaScript? Unverified; the design avoids the question by serving `.js` names. If the team prefers the original names, task 9.2 must prove it first.
- OQ-5: Should the CSP get `'wasm-unsafe-eval'` so JPEG 2000 and JBIG2 scans render? Changes a security header; not proposed here.
- OQ-6: Is main-thread page rendering acceptable, or should the renderer worker (`pdf.renderer.min.mjs`, about 36 KB gzip) be shipped to keep the UI thread free?
- OQ-7: Should the paper scale of CAD prints (for example 1:100) pre-fill the calibration distance? Deliberately left out: a wrong print scale would look plausible.
