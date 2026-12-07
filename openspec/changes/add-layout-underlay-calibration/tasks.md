## 0. Preconditions

- [x] 0.1 Confirm the underlay code is as designed: `grep -n "rotate(" admin-ui/src/editor/LayoutEditor.tsx` shows the centre-pivot transform and `grep -n "calibratedScale" admin-ui/src/editor/UnderlayPanel.tsx` shows the existing dialog. If the transform changed, adapt design decision 1 first.
- [x] 0.2 Baseline: `cd admin-ui && npm ci --no-audit --no-fund && npm run typecheck && npm test`; note the result in the PR.
- [x] 0.3 Check whether `add-floorplan-vector-import` (EP-13) is merged or in progress and whether it edits `UnderlayPanel.tsx`; if yes, rebase and keep both changes.
- [x] 0.4 Create branch `eng/add-layout-underlay-calibration` from `eng/integration`.

## 1. Pure alignment module (tests first)

- [x] 1.1 Write `admin-ui/src/editor/underlayAlignment.test.ts` (flat file) with: the 0 degree and 90 degree scenarios of the spec; a round trip over 200 seeded random `(s, theta, offset, W, H)` where reference pairs are generated with `gridOf(p)` and the solver recovers the parameters within 1e-6; the third-point residual (0 and 1.2 m cases); every rejection case with its German message; rounding to 10/6/4 decimals; theta normalisation at +/-180.
- [x] 1.2 Implement `admin-ui/src/editor/underlayAlignment.ts` exporting `ReferencePair`, `alignFromReferences(pairs, size)`, `gridOfPixel(params, size, point)`, `pixelOfGrid(params, size, point)` per design decisions 1 to 3. Pure, no DOM.
- [x] 1.3 `cd admin-ui && npm test` until green.

## 2. Dialog

- [x] 2.1 Extend `admin-ui/src/editor/UnderlayPanel.tsx`: mode radio group (default "Entfernung"), grid X/Y inputs for points 1 and 2, optional check point 3, residual `role="status"` text and warning, single `save({scaleMPerPx, rotationDeg, offsetXM, offsetYM})` call, controls disabled when `underlay.locked`. German labels per spec.
- [x] 2.2 Marker preview of reference points in the dialog preview (existing `le-underlay-marker` class), keyboard operable inputs only (no pointer-only path).
- [x] 2.3 `cd admin-ui && npm run typecheck && npm run lint`.

## 3. Browser test

- [x] 3.1 Extend `admin-ui/tests/browser/editor-underlay.spec.ts` (same route mocks): reference mode with the 0 degree scenario, assert the PUT body contains the four fields and the `<image>` attributes `x`, `y`, `width` after save; too-close error; check-point warning; locked state; axe run on the open dialog as in `editor-accessibility.spec.ts`.
- [x] 3.2 `cd admin-ui && npm run test:browser -- editor-underlay` (needs Chromium: `npx playwright install --with-deps chromium`).

## 4. Documentation

- [x] 4.1 Add a short German section "Grundriss mit Referenzpunkten ausrichten" to `docs/pilot-readiness/operations/MARKT_EINRICHTEN.md` (verify the file exists first with `ls docs/pilot-readiness/operations/`; if it does not, put the text into `LAYOUT_CONVENTIONS.md`).

## 5. Final verification

- [x] 5.1 `cd admin-ui && npm run lint && npm run typecheck && npm test && npm run build && npm run check:bundle`.
- [x] 5.2 `npx -y @fission-ai/openspec@1.3.1 validate add-layout-underlay-calibration --strict` and `validate --all --strict` at the repository root.
- [x] 5.3 Confirm no backend, `openapi.yaml` or migration file changed: `git diff --stat origin/eng/integration...HEAD`.
- [ ] 5.4 (Mensch: test with a real store plan and two measured wall corners once the team has one.)
