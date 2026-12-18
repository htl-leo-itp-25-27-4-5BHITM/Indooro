## Why

`evaluate-beacon-plans-by-simulation` (EP-17) produces a report `plan-report.json` (`indooro-plan-evaluation/1`) with coverage, worst-world aisle-correct rates, wrong-aisle hot spots, leave-one-beacon-out robustness, the label "Modellprognose, keine Messung" and a fixed list of remaining field checks. Its proposal states "Out of scope: a UI in the editor or the Lab" and "Should the Lab or the editor later show the hot-spot map? Not in this change." Today the person who places beacons works in the layout editor (`admin-ui/src/editor/LayoutEditor.tsx`) and sees only the rule coverage overlay (`CoveragePanel.tsx`, `CoverageLayer`, `useCoverageOverlay.ts`: number of beacons within a radius, the planner's rule). The simulated result would have to be read from JSON, Markdown and SVG files next to the editor, and nothing connects a weak spot in the report to the place in the plan.

Evidence (verified in this branch):

- `admin-ui/src/editor/` has the pattern for a view-only derived layer (`CoverageLayer` and `ReachabilityLayer` inside the canvas transform, `pointerEvents="none"`, `aria-hidden`), a panel in `le-left` (`CoveragePanel`, `PlanImportBlock` with a file input and German error list) and a plan CSV importer `planImport.ts` (`PLAN_CSV_HEADER`, `PLAN_MAX_BYTES`, placeholder identities `Indooro<minor>`, minors 1 to 65535). Cell convention in `coverage.ts`: 1 unit = 1 m, cell (i, j) has its centre at (i + 0.5, j + 0.5).
- Audit 02 section 5 (two placement models with different physics, no aisle-level result) and AD-1 (aisle correctness is the product metric), AD-9 and AD-11 (simulated coverage is never shown as field-verified).

## What Changes

- A read-only "Plan-Prüfung (simuliert)" panel in the layout editor (store mode). The operator opens a `plan-report.json` from the file system (file input, like `PlanImportBlock`). The editor validates it (schema id, `origin: "simulated"`, `advisory: true`, label, size limits), keeps it in memory only and shows, per evaluated plan: beacon count and beacons per 100 m2, rule coverage and model coverage, the headline worst-world aisle-correct rate with its world and interval, the nominal rate as a separate column, hot-spot count, critical beacons, the comparison to the reference plan ("not distinguishable" kept as written), the remaining field checks and the limits.
- A view-only canvas layer "Schwache Zonen (simuliert)": the report's hot-spot cells (cells with at least 10 evaluated epochs, as written by EP-17) drawn by wrong-aisle share, with hatching and a text list so colour is not the only carrier, and the critical beacons ringed. A list entry selects the cell range or the beacon in the editor.
- A match check "Plan und Entwurf": the report lists the beacon positions it evaluated; the editor compares them with the beacon elements of the open draft (minor, position within 0.01 m) and the report grid size with the draft grid size, and says "passt zum Entwurf" or "weicht ab" with counts. When it deviates the figures stay visible but marked "veraltet", and the layer is off by default. The check cannot see moved shelves; the panel says so.
- Every figure, the layer legend, the print of the list and the summary line carry "Modellprognose, keine Messung" and the word "simuliert". The panel never shows pass, fail, "empfohlen" or "bestanden" and never offers to mark a stage as done.

## Capabilities

### New Capabilities
- none

### Modified Capabilities
- `beacon-placement-planning`: ADDED requirements for loading and showing a simulated plan evaluation in the editor. The existing requirements (coverage overlay, planner, planner outputs, CSV import) are not changed.

## Impact

- Admin UI only, directory `admin-ui/src/editor/` (lane `editor`): new `planReport.ts` (parse, validate, match check, pure), `planReportView.ts` (German texts, layer geometry, pure), `PlanReviewPanel.tsx` (panel and `PlanReviewLayer`), `usePlanReview.ts` (state), tests `planReport.test.ts`, `planReportView.test.ts`, a fixture `admin-ui/src/editor/fixtures/plan-report-sample.json`; small edits in `LayoutEditor.tsx` (one import, one panel line, one layer line, selection hook) and `LayoutEditor.css`; Playwright spec `admin-ui/tests/browser/editor-plan-review.spec.ts`.
- Dependency by EP id: hard EP-17 (report format and its JSON Schema `tools/sim-lab/plan_eval/schema/indooro-plan-evaluation-1.schema.json`; task 0 aligns the reader with the merged schema; this change owns the reader, EP-17 owns the format). Soft EP-12 (layer conventions), EP-23 and EP-24 (they also edit `LayoutEditor.tsx` and `LayoutEditor.css`; rebase on whichever merges first).
- Shared files that can conflict: `LayoutEditor.tsx`, `LayoutEditor.css` (EP-12, EP-13, EP-14, EP-16, EP-23, EP-24, EP-54). Mount points are one import and two JSX lines.
- Cloud class 1 (Linux: `npm test`, `npm run lint`, `npm run typecheck`, Playwright). No API, no migration, no new dependency, no stored data, no network call. Estimated 600 to 800 changed lines including tests.
- NOT in this change: generating or running evaluations (EP-17 command line), a backend store or API for reports or evidence, attaching evidence to readiness stages (EP-16), proposing or optimising plans (EP-60), importing the plan into the draft (exists: `PlanImportBlock`), the per-cell model-coverage map and the per-cell hot-spot grid files, a UI in the Positioning Lab, any claim of real accuracy, any pass or fail rule, legacy (global) editor mode, Swift or Android.
