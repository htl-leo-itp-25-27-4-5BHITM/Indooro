## Context

Verified state of this branch:

- Editor structure: `LayoutEditor.tsx` renders the canvas `svg.le-canvas` with one transform group; inside it `CoverageLayer` (`useCoverageOverlay`) and `ReachabilityLayer` (`useReachability`) draw derived, view-only overlays and are never written to the document. The left aside (`aria-label="Werkzeuge und Elemente"`) mounts `UnderlayPanel` (store mode), `CoveragePanel`, `ReachabilityPanel` and `PlanImportBlock` (store mode). Selection is `selectElement(state, id)` from `model.ts`.
- `planImport.ts` is the pattern for a file import: size limit (`PLAN_MAX_BYTES` 1 MB), German error texts, `file.text()` in a try/catch, the input reset in `finally`.
- `coverage.ts`: 1 unit = 1 m, cell (i, j) centre (i + 0.5, j + 0.5), grids indexed [y][x].
- Beacon elements: `type: "beacon"`, `beaconId`, `beaconMajor`, `beaconMinor`, `x`, `y` (see `planToElements`).
- EP-17 (`openspec/changes/evaluate-beacon-plans-by-simulation/design.md` D9, D10, D5, D6): report fields `schema`, `origin`, `label`, `labelEn`, `advisory`, `layout {file, sha256, gridSize, walkableCells, aisleCount}`, `plans[] {id, sha256, beaconCount, positions[], mountSummary}`, `coverage`, `suite`, `strategies[]`, `results[]`, `hotspots[]`, `robustness[]`, `comparison`, `audit`, `remainingFieldChecks[]`, `limits[]`, `evidence`. The per-cell hot-spot grid is a separate file per plan and strategy (`hotspots.<plan>.<strategy>.json`); the report holds the top-ten cells and aisle segments. EP-17 places `ruleCoverage` and `modelCoverage` (per world) under `coverage.perPlan`, not under `plans[]`; `results[]`, `hotspots[]` and `robustness[]` are per plan and strategy; the top-ten list is not thresholded (it can hold cells at or below the hot-spot share 0.25, which is `wrongAisleShare` strictly above 0.25 and `n >= 10`); `remainingFieldChecks[]` and `limits[]` are English strings; a coverage-only report (`--no-replay`) has no `results[]`, `hotspots[]`, `robustness[]` and states "coverage only; no estimator run". The exact member names inside `plans[].positions[]`, `results[]`, `hotspots[]`, `robustness[]` and `comparison` are fixed only by EP-17's schema file (task 4.1 of EP-17), which is not written yet.
- The report is written by a command line tool on a developer machine or in CI. The browser editor has no access to that file system; the operator picks the file.

## Goals / Non-Goals

Goals:
- Make the simulated plan evaluation readable where the plan is edited, and tie weak zones and critical beacons to canvas positions.
- Make it impossible to read the result as a measurement or a release decision (AD-9, AD-11, hard limit "simulator output is `simulated`").
- Keep the editor independent of the report format details through one adapter module.

Non-Goals: running evaluations, storing reports, readiness evidence, optimising plans, showing per-cell model coverage or the full hot-spot grid, a pass or fail rule.

## Decisions

### D1 Source and lifetime of the report
Loaded from a local file with `<input type="file" accept=".json,application/json">`. Kept in React state of `usePlanReview` only: not in the layout document, not in the undo history, not in `localStorage`, not sent anywhere. Reloading the page forgets it. Alternative (upload to the backend and list reports per store) rejected: needs API, retention and a team decision on storage; EP-17 excludes backend storage.

### D2 Adapter `planReport.ts` is the only code that knows report field names
`parsePlanReport(text: string): { report: PlanReviewModel | null; errors: string[]; warnings: string[] }` and the pure `matchDraft(model, document)`. `PlanReviewModel` is the editor's own shape:

```
PlanReviewModel {
  labelDe, labelEn            // copied from the report, must equal the fixed texts
  gridSize {width, height}
  coverageOnly: boolean       // true when results[] is absent or empty; the report's text "coverage only; no estimator run" is shown as given
  plans: PlanReview[]
  remainingFieldChecks: string[]
  limits: string[]
}
PlanReview {
  id, beaconCount, beaconsPer100m2, positions [{minor, x, y}],   // plans[] and coverage.perPlan[id] of the report
  ruleCoverage, modelCoverage {world -> share},                  // from coverage.perPlan, joined by plan id
  strategies: StrategyReview[]
}
StrategyReview {
  strategy,
  headline {aisleCorrect, world, ci [lo, hi]} | null,   // worst world
  nominalAisleCorrect, worstWrongAisle,
  hotCells [{x, y, n, wrongAisleShare}],               // n >= 10 only
  hotSegments [{label, wrongAisleShare, n}],
  criticalBeacons [minor], worstBeacon, minAisleCorrectLoo, sampled,
  versusReference {diff, ci, distinguishable} | null
}
```
Unknown extra members are ignored. A required member missing or of the wrong type is an error naming its JSON path (for example `plans[1].positions[3].x`). When the merged EP-17 schema names members differently, only `planReport.ts` and its fixture change (task 0.3), never the panel or the layer.

### D3 Acceptance rules (all must hold, otherwise nothing is shown)
- Size at most 5 MB (`PLAN_REPORT_MAX_BYTES`), valid JSON, root object.
- `schema` equals `indooro-plan-evaluation/1`. A different version (`/2`) gives "Dieses Berichtsformat (<value>) wird von dieser Editor-Version nicht gelesen." (no best-effort reading).
- `origin` equals `"simulated"` and `advisory` equals `true`. Otherwise the file is refused with "Nur Berichte mit der Kennzeichnung ‚simuliert‘ werden angezeigt." This guarantees that nothing unlabelled is ever rendered under the editor's label.
- `label` equals `Modellprognose, keine Messung` and `labelEn` equals `SIMULATED: model prediction, not a measurement` (both fixed by EP-17 D9).
- Limits: at most 8 plans, at most 500 positions per plan (`PLAN_MAX_ROWS` of `planImport.ts`), at most 10 hot cells and 10 hot segments per strategy, strings at most 500 characters (longer ones are cut with "…"), at most 20 field checks and 20 limits. Over the limit: error, not truncation, except strings.
- Numbers must be finite; shares in [0, 1]; cell coordinates integers inside the report grid; `n` an integer. Hot cells with `n < 10` are dropped and counted in a warning (EP-17 never writes them; this protects against hand-edited files).
- Report text is rendered as React text, never as HTML.

### D4 Match check between report and draft
`matchDraft(model, document)` returns `{ gridMatches, matched, moved, missingInDraft, extraInDraft }` for the selected plan. A report position matches a draft beacon element when `beaconMinor` is equal and both coordinates differ by at most 0.01 m (`planImport` rounds to centimetres). `moved` = same minor, other position; `missingInDraft` = minor only in the report; `extraInDraft` = beacon elements whose minor is not in the report. Status `passt` (no moved, missing or extra, grid equal), otherwise `weicht ab` with the counts. Draft beacons with other identities are "extra" (the evaluation did not know them). The check uses the draft including the open drag preview (`coverageElements` in `LayoutEditor.tsx`) so it never shows "passt" for a beacon that is being moved. Limits of the check, shown as text: it cannot detect changed shelves, walls or aisles; the report's layout hash (`layout.sha256`) is displayed for the operator but not compared, because the editor holds the draft, not the file bytes the tool hashed. Alternative (hash the canonical draft JSON) rejected: the tool hashes file bytes, so the values would never be equal.

### D5 Panel `PlanReviewPanel` (left aside, store mode, below `CoveragePanel`)
Title "Plan-Prüfung (simuliert)", first line always "Modellprognose, keine Messung. Kein Feldnachweis." Elements: button "Bericht laden (JSON)"; plan selector (select, label "Plan") when more than one plan; strategy selector when more than one; summary table (a `<table>` with `<th scope>`): beacons, per 100 m2, Regelabdeckung, Modellabdeckung (nominal and pessimistic), Treffer im richtigen Gang im schlechtesten Fall (value, world, interval), nominal as its own row, Fehl-Gang im schlechtesten Fall, Hot-Spot-Zellen, kritische Beacons, `minAisleCorrectLoo`; match line (D4); toggle "Schwache Zonen im Plan zeigen" (off by default when the match is `weicht ab`); list of hot cells and segments (button per row: selects range in the layer and scrolls nothing); list of critical beacons (button per row: `selectElement` of the draft beacon with that minor, or a disabled row "Beacon nicht im Entwurf"); comparison line against the reference plan ("nicht unterscheidbar" kept when the report says so); `<details open>` "Noch im Feld zu prüfen" with the report's items; `<details>` "Grenzen des Modells" with the limits. The items of `remainingFieldChecks[]` and `limits[]` are English in EP-17's report and are shown unchanged (not machine-translated, so the wording stays that of the source); headings are German. Coverage-only reports show the coverage rows and the text "Nur Abdeckung; kein Schätzer ausgeführt." and no hot-spot or robustness rows.
Words never used by the panel (checked by a test over all view strings): "empfohlen", "bestanden", "nicht bestanden", "verifiziert", "Feldnachweis erbracht", "beste". Wording rule: figures are "Prognose" or "simuliert".

### D6 Layer `PlanReviewLayer`
Inside the canvas transform group after `ReachabilityLayer`, `pointerEvents="none"`, `aria-hidden="true"`. For each hot cell a rect `x, y, 1, 1` with fill by `wrongAisleShare` in three steps (a hot cell in EP-17's rule has `wrongAisleShare` above 0.25; the top-ten list can hold lower cells, which are listed but not drawn; the steps are above 0.25 to below 0.5, 0.5 to below 0.75, 0.75 and above) plus a hatch pattern for the top step so grey-scale and colour-blind readers can tell the steps apart; critical beacons get a ring (circle r 0.7, dashed, stroke width 0.08) around the draft beacon with that minor; both only for the selected plan and strategy and only while the toggle is on. The legend below the toggle names the three steps, the ring and "Simuliert". Cells outside the draft grid are not drawn (and counted in the match line). The layer is not part of the SVG export of the layout, if any, and not stored.

### D7 Hook `usePlanReview`
State: `model | null`, `errors`, `selection {plan, strategy}`, `layerOn`, `highlight` (a cell or minor from a list click, cleared after 2 s by a timer or on the next click). `matchDraft` is memoised on `[model, selection.plan, coverageElements]`. Clearing the report is a button "Bericht entfernen". Switching the editor to legacy mode hides panel and layer (the panel is store mode only, like `PlanImportBlock`).

### D8 Accessibility and wording
German texts in `planReportView.ts`, each as a pure function with tests. Status lines in `role="status"` `aria-live="polite"`; errors in `role="alert"` with the first five errors and "… und N weitere"; the table has a caption naming the plan and "simuliert"; list buttons are reachable by keyboard; the layer duplicates its information in the list (a screen reader user gets the same cells as text); hatching plus text, not colour only; contrast follows the existing editor tokens (check dark mode like the coverage panel).

## Data shapes

The editor reads (names to be confirmed in task 0.3): `plans[].positions[] {minor, x, y}`, `results[]` entries keyed by plan id and strategy id with `headline` and `nominal`, `hotspots[]` entries with `topCells[] {x, y, n, wrongAisleShare}` and `topSegments[]`, `robustness[]` entries with `criticalBeacons[]`, `worstBeacon`, `minAisleCorrect`, `sampled`, `comparison` rows with the paired difference interval and the "not distinguishable" mark. A hand-written fixture `plan-report-sample.json` (two plans, one strategy, a 40 x 60 grid, labelled simulated, with an unknown member `fixtureNote: "hand-written test data, not an evaluation result"` so it is never mistaken for a real EP-17 output) is the contract test input until the merged EP-17 schema provides valid samples; then one of its valid samples is copied as a second fixture.

## Error cases

Unreadable or oversized file; not JSON; wrong schema version; not simulated; a required member missing; non-finite number; too many plans or positions; draft has no beacons (match line "Der Entwurf enthält keine Beacons", figures shown as outdated); report grid differs from the draft grid (cells outside are not drawn); selected beacon minor missing in the draft. Every error leaves the previously loaded report unchanged.

## Risks / Trade-offs

- Report format not yet fixed: mitigated by the adapter and by the precondition to read the merged schema.
- Reading a model prediction as a measurement: fixed label texts, refusal of unlabelled files, no verdict words, field-check list always visible.
- A stale report on a changed draft: match check; shelves cannot be checked (stated in the panel).
- `LayoutEditor.tsx` conflicts: three added lines; rebase on whichever editor change merges first.
- Large reports (many plans): limits in D3.

## Migration Plan

Additive, no data, no flag. Rollback: delete the new files and the three lines in `LayoutEditor.tsx`. EP-17 can merge and run without this change.

## Test Strategy

- Linux cloud (class 1): unit tests for the adapter (valid sample, every refusal, limits, `n < 10` drop, unknown members ignored, version `/2`), the match check (matched, moved, missing, extra, grid differs, drag preview), the view texts (German strings, forbidden words), layer geometry (steps, hatch for the top step, cells outside the grid), then a Playwright spec on the editor with the fixture: open, load, see the label and the figures, toggle the layer, select a critical beacon, load an unlabelled file and see the refusal, axe check, keyboard path, dark mode screenshot only if the visual project already covers the editor.
- macOS/Xcode and devices: none.

## Definition of Done

- With a valid report the panel shows the label first and every figure marked as simulated; an unlabelled or wrong-version file is refused; the layer draws the hot cells and rings; the match line is correct for matched and edited drafts; no verdict word occurs; the draft, undo history and dirty state are untouched by loading, toggling and clearing.
- `cd admin-ui && npm test && npm run lint && npm run typecheck && npm run build && npm run test:browser` pass.
- `npx -y @fission-ai/openspec@1.3.1 validate add-beacon-plan-review-ui --strict` passes.

## Open Questions

- Member names inside `plans[].positions[]`, `results[]`, `hotspots[]`, `robustness[]` and `comparison` of the report: fixed by EP-17's schema; this change adapts (task 0.3). Top-level names (`coverage.perPlan`, `remainingFieldChecks`, `limits`, `evidence.summary`) are already fixed by EP-17 D9 and D10. If the report keeps only the top ten cells, the layer shows only those; whether EP-17 should also embed the full grid (larger file) is for the EP-17 owner.
- Should the editor later offer the per-cell model-coverage map next to the rule coverage overlay? Not decided here.
- Should a report be attachable to a layout version for readiness evidence? Belongs to EP-16 and a backend change; not decided here.
- Wording "Treffer im richtigen Gang" versus the product term for aisle-correct rate: needs a product or UX decision (the panel uses this wording provisionally).
