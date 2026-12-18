## 0. Preconditions

- [x] 0.1 Confirm `evaluate-beacon-plans-by-simulation` (EP-17) is merged into `eng/integration`: `ls tools/sim-lab/plan_eval/schema/indooro-plan-evaluation-1.schema.json` exists. If not, stop (status `ready-after-deps`); do not invent the format.
- [x] 0.2 Record the starting state: `cd admin-ui && npm ci --no-audit --no-fund && npm test && npm run lint && npm run typecheck`; note the result in the PR description.
- [x] 0.3 Read the merged schema and one valid sample. Map the real member names of `results[]`, `hotspots[]`, `robustness[]`, `comparison`, `plans[].positions[]` and the coverage-only marker to `PlanReviewModel` of design D2. Change this change's design text and the adapter, not the schema. If the report carries no per-cell hot spots, say so in the PR and show the list of segments only.
- [x] 0.4 Check `LayoutEditor.tsx` and `LayoutEditor.css` against other open editor changes (EP-12, EP-13, EP-23, EP-24, EP-54): `gh pr list --state open --search "head:eng/"`. Rebase on whichever merged first. Check that `CoveragePanel.tsx`, `ReachabilityPanel.tsx` and `planImport.ts` still export what design D5 and D6 follow.
- [x] 0.5 Create branch `eng/add-beacon-plan-review-ui` from `eng/integration`.

## 1. Fixture and tests first

- [x] 1.1 Write `admin-ui/src/editor/fixtures/plan-report-sample.json` (valid report of the real format (`coverage.perPlan`, `remainingFieldChecks` and `limits` as in EP-17 D9, plus the unknown member `fixtureNote`), two plans, strategy `trilateration`, grid 40 by 60 matching `fixtures/store-layout.json`, at least 3 hot cells with shares 0.30, 0.60, 0.90, one top-ten cell with share 0.20 (listed, not drawn), one cell with `n` 12, critical beacons, remaining field checks, limits, label fields). Add `plan-report-coverage-only.json`. Copy one valid sample of EP-17 as `plan-report-ep17-sample.json` if its directory offers one.
- [x] 1.2 Write `admin-ui/src/editor/planReport.test.ts` (flat file; the glob is `src/editor/*.test.ts`): valid sample; refusals (not JSON, over 5 MB, `origin` measured, `advisory` false, wrong label, schema `/2`, missing member with JSON path in the message, NaN or share 1.2, non-integer cell, 9 plans, 501 positions, 11 hot cells); `n` below 10 dropped with warning; unknown members ignored; text cut at 500 characters; `matchDraft` for matched, moved, missing, extra, grid differs, tolerance 0.01 m. Expected to fail until section 2.
- [x] 1.3 Write `admin-ui/src/editor/planReportView.test.ts`: German texts for headline ("schlechtester Fall: pessimistic"), coverage-only text, match line, comparison line with "nicht unterscheidbar", layer steps (0.30, 0.60, 0.90) and hatch only on the top step, share 0.20 not drawn, cells outside the grid skipped, forbidden-word scan over every view string for the sample report. Expected to fail until section 3.

## 2. Pure adapter

- [x] 2.1 `admin-ui/src/editor/planReport.ts`: constants (`PLAN_REPORT_SCHEMA`, `PLAN_REPORT_LABEL`, `PLAN_REPORT_MAX_BYTES`, limits), types of design D2, `parsePlanReport`, `matchDraft` (design D3, D4). Reuse `PLAN_MAX_ROWS` from `planImport.ts`. No DOM access.
- [x] 2.2 `cd admin-ui && node --import tsx --test src/editor/planReport.test.ts` is green.

## 3. View helpers, hook, panel, layer

- [x] 3.1 `admin-ui/src/editor/planReportView.ts` (pure): summary rows, headline text, match line, comparison line, list rows, legend, layer cell geometry with steps and hatch flag. Make `planReportView.test.ts` green: `node --import tsx --test src/editor/planReportView.test.ts`.
- [x] 3.2 `admin-ui/src/editor/usePlanReview.ts` (design D7): state, error handling that keeps the previous report, memoised `matchDraft` on the elements including the drag preview, highlight timer cleaned up on unmount.
- [x] 3.3 `admin-ui/src/editor/PlanReviewPanel.tsx`: panel (design D5) with the file input pattern of `PlanImportBlock` (input reset in `finally`, `file.size` check before `file.text()`), tables with `th scope` and caption, `details` blocks, `role="status"` and `role="alert"`; `PlanReviewLayer` (design D6) in the same file.
- [x] 3.4 Styles in `admin-ui/src/editor/LayoutEditor.css` with the existing `--ind-*` and `--le-*` tokens; hatching plus text; check dark mode as done for the coverage panel.

## 4. Editor integration

- [x] 4.1 In `admin-ui/src/editor/LayoutEditor.tsx`: import; call `usePlanReview(document, coverageElements)`; mount `<PlanReviewPanel>` after `<CoveragePanel>` only when `mode === "store"`; mount `<PlanReviewLayer>` after `<ReachabilityLayer>`; pass `selectElement` for beacon selection. No other edit.
- [x] 4.2 Check that loading, toggling and removing a report leave `isDirty(editor)` false and the undo stack empty (covered by 5.1).

## 5. Browser tests

- [x] 5.1 `admin-ui/tests/browser/editor-plan-review.spec.ts` (pattern of `editor-plan-import.spec.ts` for routes and fixtures): load the fixture report; label text first; headline and nominal rows; match line "passt zum Entwurf" after importing the matching plan with `PlanImportBlock`; move a beacon and see "weicht ab"; toggle the layer and count the drawn cells; select a critical beacon from the list; unlabelled file refused; wrong version refused; draft not dirty; axe check as in `editor-accessibility.spec.ts`; legacy mode has no panel.
- [x] 5.2 `cd admin-ui && npm run test:browser`. Update visual baselines only through the documented workflow if screenshots change.

## 6. Verification

- [x] 6.1 `cd admin-ui && npm test && npm run lint && npm run typecheck && npm run build && npm run test:browser`.
- [x] 6.2 `npx -y @fission-ai/openspec@1.3.1 validate add-beacon-plan-review-ui --strict` and `npx -y @fission-ai/openspec@1.3.1 validate --all --strict`.
- [ ] 6.3 (Mensch) Store contact or operator looks at a real EP-17 report for the demo layout in the editor: is the label unmistakable, are the weak zones understandable, which wording is unclear? Note the answers for the open questions in design.md.
- [x] 6.4 Tick completed checkboxes, write the status note (open questions answered, member name mapping of 0.3) and push on branch `eng/add-beacon-plan-review-ui`.

- [ ] 6.5 (Mensch: Baselines prüfen) The visual screenshot `layout-editor` (admin-ui/tests/browser/visual/screens.spec.ts) renders the editor's left panel, which now contains the new section "Plan-Prüfung (simuliert)"; check the diff and regenerate the baselines through the documented workflow (D-10: not regenerated in the cloud).

## Status note (EP-53, cloud)

Member name mapping of 0.3 (merged EP-17 schema and `schema/samples/valid-full.json`): `plans[].positions[] {minor,x,y,mount}`; `results[] {plan,strategy,headline{aisleCorrect,ci95,world,wrongAisle,label},nominal{aisleCorrect,wrongAisle},perWorld[]}`; `hotspots[] {plan,strategy,hotspotCells,topCells[]{x,y,aisle,n,wrongAisleShare},topAisles[]{aisle,n,cells,wrongAisleShare}}`; `robustness[] {plan,strategy,criticalBeacons[],worstBeacon,minAisleCorrect,sampled}`; `comparison.rows[] {plan,strategy,reference,differenceToReference,differenceCi95,differenceNote}`; coverage-only = `results` empty (`mode: coverage-only`). The report holds top-ten hot cells only (no per-cell grid), as assumed. The EP-17 sample has no hot cells, so the hand-written `plan-report-sample.json` is the contract fixture for the layer.
