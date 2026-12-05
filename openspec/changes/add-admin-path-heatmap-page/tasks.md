## 0. Preconditions

- [ ] 0.1 Check the starting state: `cd admin-ui && npm ci --no-audit --no-fund && npm run typecheck && npm test` passes.
- [ ] 0.1a Check `docs/engineering/backlog.yaml`: team decision `TD-14` is answered (this change is not `blocked-team`) and `add-anonymous-path-analytics` (EP-46) is merged into `eng/integration`. If TD-14 is answered no, stop and do not implement.
- [ ] 0.2 Compare the planned response shape with the merged contract: in `openspec/specs/shared-api/openapi.yaml` find `getPathAnalyticsHeatmap` and the schemas `PathHeatmapResponse`, `PathHeatmapWeek`, `PathHeatmapCell`; if a field name differs from `design.md` D2 (`weeks`, `rangeCells`, `weekStart`, `suppressed`, `walks`, `cells`, `x`, `y`), use the contract names in `api/pathHeatmap.ts` and the tests, and note the deviation in the PR.
- [ ] 0.3 Confirm the files named in `design.md` still exist with these members: `admin-ui/src/routes.ts` (`candidateAccess`, `staffRoutes`), `admin-ui/src/main.tsx` (pathname branches), `admin-ui/src/StoreDetailPage.tsx` (button "Pilot-Bereitschaft"), `admin-ui/src/api/client.ts` (`ApiClient.get`, `ApiClientError`), `admin-ui/src/PageState.tsx` (`ErrorState`, `LoadingState`, `describeError`), `admin-ui/src/editor/model.ts` (`LayoutDocument`), `admin-ui/src/editor/MobileCurrentPreview.tsx`, `admin-ui/src/editor/coverageView.ts` (`coveragePathData`), `admin-ui/tests/browser/access-assignments.spec.ts` (mock pattern).
- [ ] 0.4 Confirm the lane: `docs/engineering/backlog.yaml` lane `admin-ui` has no other change in progress. Create branch `eng/add-admin-path-heatmap-page` from `eng/integration`.

## 1. Tests first (pure modules)

- [ ] 1.1 Create `admin-ui/src/pathHeatmap.test.ts` with: `lastClosedWeekStart` and `rangeFor` (Wednesday 2026-12-09 gives `to` 2026-12-06; Monday 00:00:00Z and Sunday 23:59:59Z boundaries; year boundary 2026-12-31 / 2027-01-01; 1, 4, 13, 26 weeks; never a date in the open week), `weekOptions` (26 entries, newest first), `classify` (five classes at most, lowest starts at the smallest value, every value in exactly one class, single value, all equal values, square-root breaks deterministic), `splitByGrid` (cells outside `floor(width) x floor(height)` dropped and counted, fractional grid 40.7 gives 40 columns), `topCells` (ten, ties by y then x), `heatPaths` (runs merged per row, one path per class, cell `[5,7]` gives `M5 7h1v1h-1Z`), `legendLines` (numeric limits in German), and the wording test of spec scenario "Wording test" over every string in `HEATMAP_TEXT`.
- [ ] 1.2 Create `admin-ui/src/api/pathHeatmap.test.ts`: valid body parses; non-integer or negative coordinates, `walks` 0, missing `weeks` or `rangeCells`, wrong types give `invalid-response`; unknown extra fields are ignored; a literal `satisfies ApiSchemas["PathHeatmapCell"]` compiles (pattern `api/contract-types.test.ts`).
- [ ] 1.3 Extend `admin-ui/src/routes.test.ts`: the four access scenarios of the spec ("Store manager of the own store", "another store or without store", "Region manager and admin", plus a `viewer` role is forbidden).

## 2. Pure modules and API

- [ ] 2.1 Create `admin-ui/src/pathHeatmap.ts` (no React, no requests; `now` is a parameter) with `HEATMAP_TEXT`, `lastClosedWeekStart`, `rangeFor`, `weekOptions`, `classify`, `splitByGrid`, `topCells`, `heatPaths`, `legendLines`; make 1.1 green.
- [ ] 2.2 Create `admin-ui/src/api/pathHeatmap.ts` (`fetchHeatmap(api, storeId, range, { signal })`, runtime validation, `fetchCurrentLayout(api, storeId, { signal })` with the `validDocument` checks of `EditorRoute.tsx`); make 1.2 green.
- [ ] 2.3 Edit `admin-ui/src/routes.ts`: one `candidateAccess` branch for `/admin/next/stores/heatmap/` (rule of `stores/readiness`); make 1.3 green.

## 3. Page (browser spec first)

- [ ] 3.1 Create `admin-ui/tests/browser/path-heatmap.spec.ts` (mock pattern of `access-assignments.spec.ts`, layout from `src/editor/fixtures/store-layout.json`): heat drawn and legend with numbers; range switch sends `from` and `to` of closed weeks only; single suppressed week shows the text and no number; "Range uses the server sum" scenario (12 shown, 16 and 4 absent from the page text); empty state text; 403 shows "Zugriff verweigert"; 500 on the heat map keeps the layout and offers retry; layout 404 shows the error state; cell outside the grid note; table lists the highest cells; no word "Personen", "Besucher", "Kunden" outside the fixed note; `localStorage` and `sessionStorage` are empty after load; store manager of another store is refused.
- [ ] 3.2 Create `admin-ui/src/PathHeatmapPage.tsx` and `admin-ui/src/PathHeatmapPage.css`: page intro (eyebrow "Auswertung", h1 "Laufwege"), range control, SVG with `role="img"` and `aria-label`, legend, fixed note, table, states from design D6; two requests with `AbortController`, one retry action; make 3.1 green.
- [ ] 3.3 Edit `admin-ui/src/main.tsx` (one branch `/stores/heatmap` before `/stores`, import the page) and `admin-ui/src/StoreDetailPage.tsx` (button "Laufwege" next to "Pilot-Bereitschaft"); add the link scenario to the browser spec.

## 4. Quality gates

- [ ] 4.1 Run `cd admin-ui && npm run typecheck && npm run lint && npm test`.
- [ ] 4.2 Run `cd admin-ui && npm run build && npm run check:bundle`; if the budget fails, load the page with `lazy()` (like `EditorRoute`) and run again; do not raise the budget file.
- [ ] 4.3 Run `cd admin-ui && npm run test:browser` including the axe gate; add the new page to `tests/browser/a11y.spec.ts` only if that file lists pages explicitly (check first; skip otherwise). Check light and dark contrast of the five heat steps against the base fill (3:1).
- [ ] 4.4 Search that the page does no forbidden thing: `grep -n "localStorage\|sessionStorage\|indexedDB\|document.cookie\|Blob(\|createObjectURL\|clipboard\|console\." admin-ui/src/PathHeatmapPage.tsx admin-ui/src/pathHeatmap.ts admin-ui/src/api/pathHeatmap.ts` finds nothing.

## 5. Verification and hand-over

- [ ] 5.1 Run `npx -y @fission-ai/openspec@1.3.1 validate add-admin-path-heatmap-page --strict`.
- [ ] 5.2 Check that no file outside the Impact section changed: `git diff --stat origin/eng/integration...HEAD`.
- [ ] 5.3 (Mensch: Team) Answer open questions 1 to 5 of `design.md`, confirm the German wording with a store manager, and review the page against real data once the app collector (EP-76) sends walks. (Lokal: macOS/Xcode) The collector itself is EP-76.
