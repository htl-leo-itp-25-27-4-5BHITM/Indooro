## Context

Facts (verified on `origin/eng/integration` 9639eea3, 2026-12-06):

- `EditorRoute.tsx` and `LegacyEditorRoute.tsx` import `LayoutEditor` statically (line 4 of each). `LegacyEditorRoute` passes `mode="legacy"`; `EditorRoute` passes `mode="store"`.
- `LayoutEditor.tsx` (787 lines) imports 20 editor modules statically (lines 7 to 22). Store-only use sites: `useFloorplanImport()` line 140 (unconditional), button and `floorplan.reset()` line 654, `FloorplanImportPanel` 667, `UnderlayPanel` 688, `RepeatLinePanel` 689 (calls `floorplan.startRepeat`), `PlanReviewPanel` 691, `RoutePreviewPanel` 692, `PlanImportBlock` 694, `RoutePreviewLayer` 729, `applyFloorplan` 616 (calls `floorplan.reset()`). Pointer handlers use `routePreview.picking` (lines 415, 437), so `useRoutePreview` stays.
- Both modes use `CoveragePanel`, `CoverageLayer`, `ReachabilityPanel`, `ReachabilityLayer`, `useCoverageOverlay`, `useReachability`, `TemplatePanel`; `useReachability` imports `analyzeReachability` from `reachability.ts`, so `reachability` stays in `editor-base` and is loaded in legacy mode.
- Precedent for lazy parts of the editor: `const PlanReviewLayer = lazy(() => import("./PlanReviewLayer"))` and `LocalDraftController` (lines 27, 28), rendered in `<Suspense fallback={null}>`; `draftStatusSlot` (line 70) is an existing "slot element" pattern.
- EP-111 chunk groups in `admin-ui/scripts/chunk-groups.mjs`: `editor-base`, `editor-import`, `editor-analysis`; `EDITOR_FOUNDATION` (`geometry`, `model`, `validation`); `EDITOR_GROUP_RANK`. `src/chunkGroups.test.ts` scans static imports and fails when a group imports a higher group.
- `bundle-gate.mjs` builds `routeJS` from the static `imports` closure (line 16), `chunkJS` from the largest non-initial file. Budgets: `initialJS` 300000/100000, `totalJS` 805000/275000, `css` 120000/20000, `chunkJS` 120000/25000 (`admin-ui/scripts/bundle-budget.json`).

## Goals / Non-Goals

Goals:
- A legacy editor visit makes no request for the store-only code (prediction about 66 KB raw, about 24 KB gzip less; EP-111 had estimated "about 70 KB").
- Store mode keeps every feature and every test; the only difference is that six panels appear after their chunk arrives.
- `initialJS` is never raised (D-14); it should not change at all, because `LayoutEditor` already sits behind the lazy route chunks.

Non-Goals: making the store route lighter (it loads the group as soon as it mounts; a deferral to first use is an open question), changing budgets, touching workers, redesigning the panels.

## Decisions

### D1. One lazy group, several `lazy()` boundaries

One manual chunk (the existing `editor-import`, renamed in meaning, not in name) holds every store-only module, and `LayoutEditor` reaches it through several `lazy(() => import("./X"))` expressions (`StoreImportHost`, `UnderlayPanel`, `RoutePreviewPanel`, `RoutePreviewLayer`, `PlanImportBlock`). Because all targets live in the same manual chunk, the browser fetches one file; the other `import()` calls resolve from the module cache. Alternative A: one `StoreEditorPanels` component with all seven pieces. Rejected: the pieces sit in four places of the JSX (toolbar, dialog, sidebar between eager panels, SVG layer), so one component would need portals for all of them and would move DOM nodes (visual baseline, tab order). Alternative B: one chunk per panel. Rejected: seven requests for the store route, small chunks (2 to 7 KB) with module glue, and no gain for the legacy route.

### D2. Group lists change, the order rule gets one more sentence

`chunk-groups.mjs` after the change (the implementer confirms by the dependency scan of task 1.2):
- `editor-import` (lazy, store-only): `floorplanApply`, `floorplanClassify`, `floorplanImport`, `floorplanRepeat`, `floorplanScale`, `floorplanSvg`, `floorplanXml`, `useFloorplanImport`, `FloorplanImportPanel`, `UnderlayPanel`, `RepeatLinePanel`, plus moved in: `underlay`, `underlayAlignment`, `planImport` (from `editor-base`), `routePreviewView`, `RoutePreviewPanel` (from `editor-analysis`), and the new `StoreImportHost`, `PlanImportBlock`.
- `editor-base` keeps `metadata`, `selection`, `shelfTemplates`, `reachability`. `editor-analysis` keeps `coverage`, `coverageView`, `useReachability`, `useCoverageOverlay`, `ReachabilityPanel`, `CoveragePanel`, `useRoutePreview`.
- `FloorplanImportPanel` imports `reachability` (base): allowed (lazy group may import lower groups). `reachability` must not import any lazy module (checked: it imports only `geometry`/`model`-level code and nothing from the lazy list).
- New rule in the test and in `chunk-groups.mjs` (`EDITOR_LAZY_GROUPS`): no module outside the lazy group, except `LayoutEditor.tsx`, imports a module of the lazy group with a static value import; `LayoutEditor.tsx` reaches it only through `import()` (type-only imports such as `ApplyPlan`, `ImportSource`, `LayoutUnderlay` are erased and allowed). Today `useRoutePreview` imports only `coverageView`; `planReport` (unlisted, lazy) imports `planImport` statically, which is allowed because `planReport` is itself reached only by `import()`; the test scans reachability from `LayoutEditor.tsx` over static edges and lists the lazy group's members that are reached.
- Tension with EP-111: its first requirement names the three groups and their rank. The group names stay, so that requirement still holds; only the membership moves. If EP-111 is archived before this change merges, nothing needs a MODIFIED block either (membership is in code, not in the requirement text). Open question 1 covers the case that the team wants the group renamed `editor-store`.

### D3. Hook behind the boundary: `StoreImportHost`

`StoreImportHost` (default export of `StoreImportHost.tsx`) calls `useFloorplanImport()` and renders `<FloorplanImportPanel open session document disabled onClose onApply />` and, through `createPortal(<RepeatLinePanel disabled onStart />, repeatSlot)`, the repeat panel in the sidebar slot. `LayoutEditor` renders `<div className="le-slot" ref={setRepeatSlot} style={{ display: "contents" }} />` at the old position of `RepeatLinePanel` (display `contents`, so no box and no CSS change; checked in `LayoutEditor.css` task 1.3 that no selector depends on direct children of the sidebar). It keeps `floorplanOpen` and a numeric `importResetToken`. Rules:
- The toolbar button (eager, `mode === "store"`) does `setImportResetToken((n) => n + 1); setFloorplanOpen(true)` instead of `floorplan.reset(); setFloorplanOpen(true)`. The host resets its session in an effect keyed on the token (not on mount, to avoid a double reset).
- `applyFloorplan` does `setFloorplanOpen(false)` and bumps the token instead of `floorplan.reset()`.
- `RepeatLinePanel.onStart` is a host prop: `const failure = session.startRepeat(a, b, options); if (!failure) onOpen(); return failure;` where `onOpen` is `() => setFloorplanOpen(true)` of the editor.
- The host unmounts with the editor; closing the dialog does not unmount it (session state survives close and reopen as today).
Alternative: keep the hook in `LayoutEditor` and lazy only the panels. Rejected: the hook pulls in `floorplanApply/Classify/Import/Repeat/Scale/Svg/Xml` (about 54 KB of the 66 KB), so nothing would be saved. Alternative: a context provider that is lazy. Rejected: a lazy provider would delay all its children.

### D4. Suspense timing

All boundaries use `<Suspense fallback={null}>`, as the two existing lazy parts do. The host and the panels mount at the first render of the store editor, so the chunk request starts immediately, in parallel with the already requested `contracts` chunk (Vite adds `modulepreload` only for static imports; the dynamic ones start at first render). Visible differences in store mode: the sidebar sections `Grundrissbild`, `Regalreihe`, `Routenvorschau` and the beacon plan block show up after the chunk arrived; their order and DOM positions stay. A click on "Grundriss importieren" before the host exists is kept in `floorplanOpen`/`importResetToken` and takes effect when the host mounts (scenario in the spec). Test fixtures and baselines wait for a lazy heading (task 3.3). Failure to load the chunk (offline, deploy while open): `React.lazy` rejects and, with no error boundary, would blank the editor. Decision: wrap the lazy group in one small `StorePanelsBoundary` (class error boundary, German message "Import- und Vorschau-Werkzeuge konnten nicht geladen werden. Seite neu laden.") rendered only in store mode, so a failed chunk degrades to a message and the canvas, toolbar and save keep working. Alternative: leave it; rejected, because today a failed `LocalDraftController` chunk has the same risk and this change would add six more.

### D5. Tests

1. `src/editor/storePanelsLazy.test.ts` (unit, like `planReviewLazy.test.ts`): static value imports reachable from `LayoutEditor.tsx` do not contain any module of the lazy group (`floorplan*`, `useFloorplanImport`, `FloorplanImportPanel`, `UnderlayPanel`, `RepeatLinePanel`, `underlay`, `underlayAlignment`, `planImport`, `RoutePreviewPanel`, `routePreviewView`, `StoreImportHost`, `PlanImportBlock`); `LayoutEditor.tsx` contains `import("./StoreImportHost")` and the other four `import()`; `CoveragePanel.tsx` no longer mentions `planImport`; `PlanReviewPanel` is still reachable statically (keeps `planReviewLazy.test.ts` green).
2. `src/chunkGroups.test.ts` (extended): the lazy group list equals the list above; the dependency-order test still passes with the moved modules.
3. Playwright `tests/browser/editor-lazy-panels.spec.ts`: legacy route requests no script whose name starts with `editor-import-`; store route requests it and shows the sections; store route with `page.route("**/assets/editor-import-*.js", delay 1500 ms)`: the click on "Grundriss importieren" during the delay opens the dialog after the chunk arrives; blocked chunk (`route.abort()`): the boundary message shows, the canvas and "Entwurf speichern" remain usable.
4. Existing specs stay unchanged and green: `editor-floorplan-import`, `editor-underlay`, `editor-route-preview`, `editor-plan-import`, `editor-plan-review`, `legacy-editor`, `editor-controls-parity`, `editor-accessibility`, `editor-global-accessibility`.
5. Build: `npm run check:bundle` after `npm run build`; no new gate. `routeJS` rows are reported only (design finding in the proposal).

### D6. Numbers and their source

- 66 KB raw / 24 KB gzip saving for a legacy visit: prediction from the table in the proposal (source size times 0.51, measured ratio of EP-111). Task 4.2 replaces it by the difference of the files requested by the legacy route before and after, measured locally with Playwright (`page.on("response")` sum of content-length of `.js`), labelled "local cloud measurement".
- No limit is added to `bundle-budget.json`. The largest lazy chunk stays `ProductsPage` (54160 raw); the group `editor-import` grows from 53986 to about 66000 raw, below `chunkJS` 120000/25000 (gzip about 24000 is close to the 25000 gzip limit: measured in task 4.1; if above, re-cut by moving `routePreviewView`/`RoutePreviewPanel` out, never raise the limit).

## Error cases and risks

- Gzip of `editor-import` could exceed the `chunkJS.gzip` 25000 (19584 now plus about 4500 for moved modules is about 24000). Mitigation in D6; this is the main risk of the change.
- Circular chunk warning from Rollup if a lazy-group module is imported statically from an eager one (the unit test of D5.1 catches it before the build; task 2.4 greps the build log for `Circular`).
- Layout shift in the sidebar when sections appear late: accepted for this change (fallback `null`), measured by the visual project (human task); a reserved-height placeholder is open question 3.
- A hidden eager consumer of `underlay.ts` appears (for example EP-54 draft code): `LayoutEditor` uses only `type LayoutUnderlay` (erased). The import scan shows it.
- Store-route first interaction before the chunk: covered by the delayed-chunk scenario.
- `display: contents` wrapper and accessibility tree: a wrapper `div` without role is ignored by assistive technology; `editor-accessibility.spec.ts` and `editor-global-accessibility.spec.ts` verify.

## Migration

None (no data, API, CSS). Revert is the revert of the commit.

## Open questions for the team (not decided here)

1. Keep the group name `editor-import` for the whole store-only set (this plan), or rename it `editor-store` (touches EP-111's requirement text and its tests)?
2. Should the store route defer the chunk until first use (open the dialog, expand a section) or prefetch at idle, instead of loading at mount? It would lighten the store route too but adds a first-use delay in a tool that is used rarely; the plan keeps "load at mount" (no behaviour risk).
3. Reserve the height of the late sections with a placeholder (no layout shift, more code) or accept the shift (fallback `null`, plan)?
4. Is the boundary with a German error message (D4) wanted, or should a failed chunk surface through the existing global error handling?
5. Should `PlanReviewPanel` (2.7 KB shell) move into the lazy group? The plan says no (tiny, and `planReviewLazy.test.ts` asserts it is eager).
