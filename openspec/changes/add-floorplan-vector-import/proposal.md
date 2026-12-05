## Why

Drawing the layout is the largest manual effort of store onboarding: a 3 to 4 hour survey for two people plus manual drawing, 120 shelves in the synthetic market (audit `docs/engineering/audit/03-backend-and-digitalization.md` section 6.1, hotspot 1). Evidence of what exists today:

- The only plan support is the raster underlay: PNG/JPEG up to 10 MB, two-point scale calibration, stored per store in `layout_underlays` (`admin-ui/src/editor/underlay.ts` `prepareUnderlay`, `calibratedScale`, `UnderlayPanel.tsx`, `LayoutUnderlayService`, migration V15). The error text says to export PDF pages as images first. There is no SVG, PDF or DXF handling and no tracing help; shelves are drawn one by one with 1 m snapping.
- A plan the operator already has (architect drawing, fire-escape plan, CAD export) therefore cannot be used except as a picture.
- AD-10 decides: deterministic, vector first, human in the loop, no AI; import never writes an active layout. Wrong shelves are worse than missing ones.

## What Changes

- Admin editor "Grundriss importieren": reads an SVG file in the browser (own hardened tokenizer, no DOM parser, no network, no entity resolution) and extracts rectangles and closed polylines from a documented subset. Optional second stage after a team decision: vector PDF via a lazy-loaded pdf.js chunk. DXF is not supported (see design).
- Scale: from the drawing's declared absolute unit (mm, cm, m, in) when present and confirmed by the operator, otherwise by two reference points with a known real distance (mandatory for unitless SVG and for PDF). The resulting plan size in metres is shown and must be confirmed.
- Deterministic classification into proposals (shelf, wall, counter, cooler, freezer, checkout, entrance, ignore) by layer-name rules, then size rules; every proposal states the rule that produced it.
- Grid snapping of edges (default 1 m, selectable 0.5 m / 0.25 m / off), reported displacement per shape.
- Review panel: accept, reject, change kind, bulk by layer or kind, live preview drawn from parsed geometry (never the original file); accepted proposals are added to the editor document as one undoable step.
- "Regal entlang Linie wiederholen" tool for raster plans and for manual work (deterministic module repetition along a line).
- Server guard: `LayoutSaveRequest` gets an optional `importSource` (kind, file name, SHA-256, counts). A save with `importSource` is always a DRAFT, `activate=true` is answered with 400, and the audit entry records the source. The editor disables publishing until the import has been saved as a draft.
- Fixtures generated from existing layouts (round trip) and Playwright tests.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `editor-floorplan-underlay`: vector plan import, calibration, classification, snapping, review, limits and security rules, repeat-along-line tool.
- `store-layout-management`: imports never produce or touch an ACTIVE version.

## Impact

- Admin UI: new flat files in `admin-ui/src/editor/` (`floorplanXml.ts`, `floorplanSvg.ts`, `floorplanScale.ts`, `floorplanClassify.ts`, `floorplanRepeat.ts`, `floorplanImport.ts`, `floorplanWorker.ts`, `FloorplanImportPanel.tsx`; tests next to them because `npm test` only globs `src/editor/*.test.ts`), edits in `LayoutEditor.tsx` (panel entry, publish guard), fixture script `admin-ui/scripts/generate-plan-fixtures.mjs`, fixtures `admin-ui/src/editor/fixtures/plans/`, `admin-ui/tests/browser/editor-floorplan-import.spec.ts`.
- Backend: `admin/dto/LayoutDtos.java` (`LayoutSaveRequest.importSource`), `admin/service/StoreLayoutAdminService.saveLayoutVersion` (guard, audit); contract `openspec/specs/shared-api/openapi.yaml`, generated types.
- New npm dependency only for the optional PDF stage (`pdfjs-dist`, Apache-2.0), decided by the team.
- Depends on: nothing hard. Soft: `define-spatial-store-model` (EP-02) for the rotation sign convention; `add-layout-reachability-validation` (EP-12) for a reachability check of the preview (shown only when it is merged).
- Cloud class: 1 (unit and Playwright tests on Linux). Real plans are tested locally when the team obtains one (Mensch).
- Relation to existing changes: extends the archived `add-editor-floorplan-underlay` (spec `editor-floorplan-underlay`); the raster underlay stays unchanged and SVG as underlay file stays rejected. Reuses the plan-import conventions of `planImport.ts` (limits, error lists). `prepare-pilot-store-operations` documents the survey that this import shortens; it is not modified.
- Shared files with other backlog changes: `LayoutEditor.tsx` (EP-12, EP-14), `LayoutDtos.java` and `StoreLayoutAdminService.java` (EP-12, EP-16), `openapi.yaml`.
- Out of scope: AI or line detection on raster images, DXF/DWG, multi-floor plans, curves and arcs, symbols and blocks (`<use>`), assigning categories, labels, beacons or products, automatic aisle objects.
