## 0. Preconditions

- [x] 0.1 EP-111 is on the base: `test -f admin-ui/scripts/chunk-groups.mjs && grep -n "chunkJS" admin-ui/scripts/bundle-budget.json && grep -n "EDITOR_GROUPS" admin-ui/scripts/chunk-groups.mjs`. If not, stop and set `status: blocked`.
- [x] 0.2 Editor lane is free: `grep -n "lane: editor" docs/engineering/backlog.yaml` shows no `in-progress` change, and `gh api "repos/htl-leo-itp-25-27-4-5bhitm/indooro/pulls?state=open"` lists no PR that changes `admin-ui/src/editor/LayoutEditor.tsx`. Otherwise wait or merge `eng/integration` after that PR and redo task 1.1.
- [x] 0.3 Baseline (local cloud measurement): `cd admin-ui && npm ci --no-audit --no-fund && npm run build && npm run check:bundle`. Quote `initialJS` (245061 on 9639eea3), `totalJS` (746474), the four editor chunks (`editor-import` 53986, `editor-base` 24883, `editor-analysis` 23248, `contracts` 47940) and `routeJS` of both editor routes (427106 / 416813). A moved base replaces the expected numbers; budgets do not change.
- [x] 0.4 Create branch `eng/lazy-load-store-only-editor-panels` from `eng/integration`.

## 1. Measure and fix the cut (no behaviour change yet)

- [x] 1.1 Re-read the store-only use sites in `LayoutEditor.tsx` (`grep -n 'mode === "store"\|floorplan\|useFloorplanImport' admin-ui/src/editor/LayoutEditor.tsx`) and compare with design D3; if EP-54 or another change added a use site, add it to the table in the PR.
- [x] 1.2 Import scan of `src/editor/**` (technique of `planReviewLazy.test.ts`): for each module of the lazy list of design D2 list who imports it with a static value import. Expected: only other lazy members, `LayoutEditor.tsx` (type-only, erased) and `planReport` (lazy by itself). Put the table in the PR.
- [x] 1.3 (record the result in the PR and as a line under this task: selectors found or "none") `grep -n "le-plan-import\|le-repeat-panel\|le-sidebar\|> section\|:nth-child\|:first-child\|:last-child" admin-ui/src/editor/LayoutEditor.css` and confirm that no selector depends on the direct-child position of the sections that move behind a `display: contents` slot (design D3); list findings in the PR.
  Result: no selector depends on the direct-child position of a moved section. `.le-left>*{min-width:0}` also hits the `le-slot` div, which has `display: contents` and no box. All other hits are descendant selectors (`.le-left .le-plan-import h2`, `.le-left .le-plan-review h2`) or `.le-plan-import{...}` on the section itself.

## 2. Tests first

- [x] 2.1 Write `admin-ui/src/editor/storePanelsLazy.test.ts` (design D5.1, D5.4; the regex checks on `import()` and the message text scan `LayoutEditor.tsx` only, the reachability walk covers the rest): lazy members not statically reachable from `LayoutEditor.tsx`, the five `import()` expressions present, `CoveragePanel.tsx` without `planImport`, `PlanReviewPanel` still reachable. It fails first.
- [x] 2.2 Extend `admin-ui/src/chunkGroups.test.ts` (design D5.2): expected lazy list, `EDITOR_LAZY_GROUPS`, dependency order with the moved modules. It fails first.
- [x] 2.3 Write `admin-ui/tests/browser/editor-lazy-panels.spec.ts` (design D5.3, scenarios of both delta specs): legacy route has no `editor-import-` request and no store sections; store route has the request and the three sections; delayed chunk plus click keeps the action; aborted chunk shows the message and keeps canvas and save usable; section order. Include the reset assertion (second click after apply shows the empty first step) and the failure scenario (message once, "Grundriss importieren" disabled). Mock the API like `tests/browser/editor-route-preview.spec.ts` and `legacy-editor.spec.ts`.

## 3. Implementation

- [x] 3.1 Move `PlanImportBlock` from `admin-ui/src/editor/CoveragePanel.tsx` to the new `admin-ui/src/editor/PlanImportBlock.tsx` (default export, same props and markup); remove the `planImport` import from `CoveragePanel.tsx`. `npm run typecheck`.
- [x] 3.2 Create `admin-ui/src/editor/StoreImportHost.tsx` (design D3: hook, `FloorplanImportPanel`, portal for `RepeatLinePanel`, `useLayoutEffect` reset on `importResetToken`) and `admin-ui/src/editor/StorePanelsBoundary.tsx` (error boundary and `StorePanelsFailure` context, design D4) and add default exports (or `.then` adapters in the `lazy()` calls) for `UnderlayPanel`, `RoutePreviewPanel`, `RoutePreviewLayer`. No change of markup or class names inside these components.
- [x] 3.3 Edit `admin-ui/src/editor/LayoutEditor.tsx` (design D1, D3, D4): `lazy()` for the five targets, `Suspense fallback={null}` inside `StorePanelsBoundary`, the German message once in the sidebar, other sites `null`, "Grundriss importieren" disabled on failure (design D4), `le-slot` with `display: contents`, `floorplanOpen` plus `importResetToken`, remove the `useFloorplanImport` call and the static imports. Keep `useRoutePreview`, `usePlanReview`, `PlanReviewPanel` eager.
- [x] 3.4 Update `admin-ui/scripts/chunk-groups.mjs` (design D2 lists, `EDITOR_LAZY_GROUPS`, comments) and make tests 2.1 and 2.2 pass: `cd admin-ui && npm test`.
- [x] 3.5 `admin-ui/tests/browser/visual/screens.spec.ts`: for `layout-editor` also wait for the heading "Routenvorschau" before the screenshot (test timing only, no baseline file touched).

## 4. Gate and measurement

- [x] 4.1 `cd admin-ui && npm run build 2>&1 | tee /tmp/build.log; grep -ci circular /tmp/build.log` prints 0; `npm run check:bundle` exits 0. Quote the real build numbers: the new `editor-import` size raw and gzip. The reviewer prototype gave 23.82 kB gzip before `PlanImportBlock`, host and boundary were added. If `editor-import` gzip is above 24000, apply the fallback of design D6: create the second lazy group `editor-store` (`RoutePreviewPanel`, `routePreviewView`, `PlanImportBlock`, `planImport`), list both in `EDITOR_LAZY_GROUPS`, extend `chunkGroups.test.ts` and the Playwright prefixes, and quote both sizes; never raise the limit, `initialJS` (at most the task 0.3 value plus 1000), `totalJS`, and `routeJS` rows (reported only, they fall for both routes by design).
- [x] 4.2 Measure what a legacy visit fetches before and after with the Playwright script of task 2.3 or a scratch script (sum of `.js` response sizes while opening `/admin/next/editor/`, base vs branch). Quote it as "local cloud measurement" next to the prediction of about 66 KB raw and 24 KB gzip. Never call it a team measurement.
- [x] 4.3 `git diff origin/eng/integration --stat` shows only the files of the proposal "Files" list and the change folder; `admin-ui/scripts/bundle-budget.json`, `EditorRoute.tsx` and `LegacyEditorRoute.tsx` are unchanged.

## 5. Behaviour unchanged

- [x] 5.1 `cd admin-ui && npm run typecheck && npm run lint && npm test` (includes `planReviewLazy.test.ts`, `chunkGroups.test.ts`, `storePanelsLazy.test.ts`).
- [x] 5.2 `cd admin-ui && npm run test:browser` (needs `npx playwright install --with-deps chromium`; if it cannot be installed, quote the CI job). The specs named in design D5.5 (`editor-floorplan-import` covers the undo-step scenario; `legacy-editor`, `editor-coverage` and `editor-reachability` cover the legacy-tools scenario) and the new spec pass without edits to the old ones.
- [ ] 5.3 (Mensch: Baselines prüfen) The visual screenshot `layout-editor` (`admin-ui/tests/browser/visual/screens.spec.ts`) must be unchanged: same section order, no layout shift after load. In the cloud sandbox 49 of 51 screenshots differ before any change (EP-111 task 4.3), so a human runs `npm run test:visual` in CI or locally and compares; a changed baseline is a defect of this change unless the person confirms it in the PR.

## 6. Verification

- [x] 6.1 `npx -y @fission-ai/openspec@1.3.1 validate lazy-load-store-only-editor-panels --strict` and `npx -y @fission-ai/openspec@1.3.1 validate --all --strict`.
- [ ] 6.2 PR body: baseline and result table, lazy member table (1.2), the legacy fetch measurement (4.2, labelled local), the circular-warning count, the open questions of the design, and "EP-55 overlap: whichever merges second re-runs `npm test` and `check:bundle`".
