## Why

The raster floor plan underlay is calibrated today by one measurement only: two image points and one real distance give `scaleMPerPx` (`admin-ui/src/editor/underlay.ts` `calibratedScale`, `UnderlayPanel.tsx` `calibrate`). The plan is then placed on the 1 m top-left grid by hand with three separate fields (X-Versatz, Y-Versatz, Drehung), and the rotation is applied around the image centre (`LayoutEditor.tsx`, `<image ... transform="rotate(deg cx cy)">`). Consequences, verified in the code:

- Placing the plan so that a known wall corner sits on grid point (0, 0) or a known door on (12, 53) needs trial and error, because offset and rotation interact through the centre pivot.
- The optional "Punktlinie horizontal ausrichten" only makes the two points horizontal; it says nothing about where on the grid they lie.
- There is no check of the result. A wrong distance, a wrong click or a skewed photo is invisible (audit `docs/engineering/audit/03-backend-and-digitalization.md` section 6, row "Define coordinate system + scale": "calibration not tied to layout"; line 152: calibration state not checked).
- Shelves traced over a badly placed plan carry the error into routing and beacon coverage (AD-4: 1 unit = 1 m, origin top-left, y down is the only scale definition).

`add-floorplan-vector-import` (EP-13) calibrates only vector plans before import and leaves the raster underlay panel unchanged ("the raster underlay stays unchanged"). It does not cover this. The queue idea named "drop if EP-13 covers it": it does not, so the change is narrowed and kept.

## What Changes

- New calibration mode "Mit Referenzpunkten ausrichten" in the underlay dialog: the operator gives two reference points, each as image point (pixels) plus its known grid coordinate (m, top-left origin). A pure function computes scale, rotation and offset in one step (similarity transform: uniform scale, rotation, translation; no mirroring, no shear) and writes them into the existing fields `scaleMPerPx`, `rotationDeg`, `offsetXM`, `offsetYM` through the existing `PUT /api/stores/{id}/layout/underlay`.
- Optional third check point: its predicted grid position is compared with the entered one and the deviation in metres is shown; above a warning threshold the dialog warns but still allows saving.
- The existing distance-only calibration stays unchanged and remains the default.
- Pure, tested module `admin-ui/src/editor/underlayAlignment.ts` including the inverse mapping (grid to pixel) used for the check and for a marker preview of the reference points on the canvas.
- No scale or calibration field in the layout JSON (EP-02, AD-4). No backend, database or API contract change.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `editor-floorplan-underlay`: calibration by two reference points with known grid coordinates, residual check, results stored only in the existing underlay fields.

## Impact

- Admin UI: new `admin-ui/src/editor/underlayAlignment.ts` and `underlayAlignment.test.ts` (flat in `src/editor/`, because `npm test` globs `src/editor/*.test.ts`); edits in `admin-ui/src/editor/UnderlayPanel.tsx` (dialog mode and fields); small additive export in `admin-ui/src/editor/underlay.ts` only if a shared type is needed; extension of `admin-ui/tests/browser/editor-underlay.spec.ts`.
- Backend, Flyway, OpenAPI, generated types: none. `LayoutUnderlayService.save` already validates and audits all four fields.
- Dependencies by EP id: none hard. Soft EP-13 (same panel family; EP-13 does not edit `UnderlayPanel.tsx` per its proposal, only `LayoutEditor.tsx` for the import entry).
- Shared files that can conflict: `LayoutEditor.tsx` is not edited by this change (preview markers are drawn inside `UnderlayPanel.tsx` only). `UnderlayPanel.tsx` is touched by no other planned change.
- Cloud class: 1 (unit and Playwright tests on Linux).
- Not in the change: persisting the reference points (only the derived fields are stored; see design open question 1), mirrored plans, perspective or affine correction of photos, automatic corner detection, vector plans (EP-13), any change of the mobile or public responses, readiness findings for uncalibrated underlays.
