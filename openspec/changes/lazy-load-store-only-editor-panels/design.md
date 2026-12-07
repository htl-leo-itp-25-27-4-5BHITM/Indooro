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
- Store mode keeps every feature and every test; the only difference is that six lazy parts appear after their chunk arrives.
- `initialJS` is never raised (D-14); it should not change at all, because `LayoutEditor` already sits behind the lazy route chunks.

Non-Goals: making the store route lighter (it loads the group as soon as it mounts; a deferral to first use is an open question), changing budgets, touching workers, redesigning the panels.

## Decisions

### D1. One lazy group, several `lazy()` boundaries

One manual chunk (the existing `editor-import`, renamed in meaning, not in name) holds every store-only module, and `LayoutEditor` reaches it through several `lazy(() => import("./X"))` expressions (`StoreImportHost`, `UnderlayPanel`, `RoutePreviewPanel`, `RoutePreviewLayer`, `PlanImportBlock`). Because all targets live in the same manual chunk, the browser fetches one file; the other `import()` calls resolve from the module cache. Alternative A: one `StoreEditorPanels` component with all six lazy pieces. Rejected: the pieces sit in four places of the JSX (toolbar, dialog, sidebar between eager panels, SVG layer), so one component would need portals for all of them and would move DOM nodes (visual baseline, tab order). Alternative B: one chunk per panel. Rejected: six requests for the store route, small chunks (2 to 7 KB) with module glue, and no gain for the legacy route.

### D2. Group lists change, the order rule gets one more sentence

`chunk-groups.mjs` after the change (the implementer confirms by the dependency scan of task 1.2):
- `editor-import` (lazy, store-only): `floorplanApply`, `floorplanClassify`, `floorplanImport`, `floorplanRepeat`, `floorplanScale`, `floorplanSvg`, `floorplanXml`, `useFloorplanImport`, `FloorplanImportPanel`, `UnderlayPanel`, `RepeatLinePanel`, plus moved in: `underlay`, `underlayAlignment`, `planImport` (from `editor-base`), `routePreviewView`, `RoutePreviewPanel` (from `editor-analysis`), and the new `StoreImportHost`, `PlanImportBlock`.
- `editor-base` keeps `metadata`, `selection`, `shelfTemplates`, `reachability`. `editor-analysis` keeps `coverage`, `coverageView`, `useReachability`, `useCoverageOverlay`, `ReachabilityPanel`, `CoveragePanel`, `useRoutePreview`.
- `FloorplanImportPanel` imports `reachability` (base): allowed (lazy group may import lower groups). `reachability` must not import any lazy module (checked: it imports only `geometry`/`model`-level code and nothing from the lazy list).
- New rule in the test and in `chunk-groups.mjs` (`EDITOR_LAZY_GROUPS`): no module outside the lazy group, except `LayoutEditor.tsx`, imports a module of the lazy group with a static value import; `LayoutEditor.tsx` reaches it only through `import()` (type-only imports such as `ApplyPlan`, `ImportSource`, `LayoutUnderlay` are erased and allowed). Today `useRoutePreview` imports only `coverageView`; `planReport` (unlisted, lazy) imports `planImport` statically, which is allowed because `planReport` is itself reached only by `import()`; the test scans reachability from `LayoutEditor.tsx` over static edges and lists the lazy group's members that are reached.
- Tension with EP-111: its first requirement names the three groups and their rank. The group names stay, so that requirement still holds; only the membership moves. If EP-111 is archived before this change merges, nothing needs a MODIFIED block either (membership is in code, not in the requirement text). Open question 1 covers the case that the team wants the group renamed `editor-store`.

### D2b. EP-111 requirement that becomes false

EP-111's requirement "Chunk groups do not change what a route loads" (`openspec/changes/split-editor-shared-contracts-chunk/specs/admin-ui-bundle-gate/spec.md`) says the `routeJS` of `src/EditorRoute.tsx` and `src/LegacyEditorRoute.tsx` stays within 3 percent of 424436 and 414152. Once EP-112 lands, the static closure of both routes loses the whole lazy group (about 66 KB, roughly 15 percent of 427106 / 416813, prediction), so that requirement is false. The drop is intended: it is the saving of this change (for the store route it only means "loaded after mount"). It is not MODIFIED here, because it is not in `openspec/specs/` yet and a MODIFIED block needs the archived text. Plan: if EP-111 is archived before EP-112 merges, EP-112's implementation PR carries a MODIFIED block (full requirement copied, the 3 percent clause replaced by "`routeJS` may fall; the per-route proof is the network assertion"); if not, the implementer corrects EP-111's spec file in the same PR with the reason (guide section 4, separate commit `docs(openspec): ...`). Open question 6.

### D3. Hook behind the boundary: `StoreImportHost`

`StoreImportHost` (default export of `StoreImportHost.tsx`) calls `useFloorplanImport()` and renders `<FloorplanImportPanel open session document disabled onClose onApply />` and, through `createPortal(<RepeatLinePanel disabled onStart />, repeatSlot)`, the repeat panel in the sidebar slot. `LayoutEditor` renders `<div className="le-slot" ref={setRepeatSlot} style={{ display: "contents" }} />` at the old position of `RepeatLinePanel` (display `contents`, so no box and no CSS change; checked in `LayoutEditor.css` task 1.3 that no selector depends on direct children of the sidebar). It keeps `floorplanOpen` and a numeric `importResetToken`. Rules:
- The toolbar button (eager, `mode === "store"`) does `setImportResetToken((n) => n + 1); setFloorplanOpen(true)` instead of `floorplan.reset(); setFloorplanOpen(true)`. The host resets its session deterministically in a `useLayoutEffect` keyed on the token (runs before paint and before the dialog's own effects; the first run at mount is skipped while the token has its initial value, so there is no double reset). The Playwright scenario asserts that after "apply" and a second click the dialog shows its empty first step with no stale file name.
- `applyFloorplan` does `setFloorplanOpen(false)` and bumps the token instead of `floorplan.reset()`.
- `RepeatLinePanel.onStart` is a host prop: `const failure = session.startRepeat(a, b, options); if (!failure) onOpen(); return failure;` where `onOpen` is `() => setFloorplanOpen(true)` of the editor.
- The host unmounts with the editor; closing the dialog does not unmount it (session state survives close and reopen as today).
Alternative: keep the hook in `LayoutEditor` and lazy only the panels. Rejected: the hook pulls in `floorplanApply/Classify/Import/Repeat/Scale/Svg/Xml` (about 54 KB of the 66 KB), so nothing would be saved. Alternative: a context provider that is lazy. Rejected: a lazy provider would delay all its children.

### D4. Suspense timing

All boundaries use `<Suspense fallback={null}>`, as the two existing lazy parts do. The host and the panels mount at the first render of the store editor, so the chunk request starts immediately, in parallel with the already requested `contracts` chunk (Vite adds `modulepreload` only for static imports; the dynamic ones start at first render). Visible differences in store mode: the sidebar sections `Grundrissbild`, `Regalreihe`, `Routenvorschau` and the beacon plan block show up after the chunk arrived; their order and DOM positions stay. A click on "Grundriss importieren" before the host exists is kept in `floorplanOpen`/`importResetToken` and takes effect when the host mounts (scenario in the spec). Test fixtures and baselines wait for a lazy heading (task 3.3). Failure to load the chunk (offline, deploy while open): `React.lazy` rejects and, with no error boundary, would blank the editor. Decision: wrap the lazy group in one small `StorePanelsBoundary` (class error boundary, German message "Import- und Vorschau-Werkzeuge konnten nicht geladen werden. Seite neu laden.") rendered only in store mode, so a failed chunk degrades to a message and the canvas, toolbar and save keep working. Alternative: leave it; rejected, because today a failed `LocalDraftController` chunk has the same risk and this change would add six more.

Shape of the failure state (one source, rendered once): `StorePanelsBoundary` (class component in `StorePanelsBoundary.tsx`, with a small context `StorePanelsFailure` exported from the same file) wraps the lazy parts, catches the load error and publishes `failed = true` through the context. Exactly one place renders the German message: the sidebar slot that holds the store-only sections (text with `role="alert"`, once). Every other boundary site (dialog host, route preview panel, plan import block, and the route preview layer inside the `<svg>`) renders `null` on failure; the SVG layer never receives a `div`. The toolbar button "Grundriss importieren" is disabled (title carries the same message) while `failed` is true, because the dialog cannot open. Several `lazy()` boundaries share one chunk, so one failed request rejects all of them; the shared context makes them agree.

### D5. Tests

1. `src/editor/storePanelsLazy.test.ts` (unit, like `planReviewLazy.test.ts`): static value imports reachable from `LayoutEditor.tsx` do not contain any module of the lazy group (`floorplan*`, `useFloorplanImport`, `FloorplanImportPanel`, `UnderlayPanel`, `RepeatLinePanel`, `underlay`, `underlayAlignment`, `planImport`, `RoutePreviewPanel`, `routePreviewView`, `StoreImportHost`, `PlanImportBlock`); `LayoutEditor.tsx` contains `import("./StoreImportHost")` and the other four `import()`; `CoveragePanel.tsx` no longer mentions `planImport`; `PlanReviewPanel` is still reachable statically (keeps `planReviewLazy.test.ts` green).
2. `src/chunkGroups.test.ts` (extended): the lazy group list equals the list above; the dependency-order test still passes with the moved modules.
3. Playwright `tests/browser/editor-lazy-panels.spec.ts`: legacy route requests no script whose name starts with `editor-import-`; store route requests it and shows the sections; store route with `page.route("**/assets/editor-import-*.js", delay 1500 ms)`: the click on "Grundriss importieren" during the delay opens the dialog after the chunk arrives; blocked chunk (`route.abort()`): the boundary message shows, the canvas and "Entwurf speichern" remain usable.
4. `storePanelsLazy.test.ts` also asserts the failure shape: `StorePanelsBoundary.tsx` exports the context, `LayoutEditor.tsx` contains the German message text exactly once, and the route preview layer boundary in the `<svg>` renders no `<div`. Its regex checks scan `LayoutEditor.tsx` only; other eager modules are covered by the reachability walk.
5. Existing specs stay unchanged and green: `editor-floorplan-import` (covers "Import still applies in one undo step"), `legacy-editor`, `editor-coverage` and `editor-reachability` (cover "Legacy editor keeps its tools"), `editor-underlay`, `editor-route-preview`, `editor-plan-import`, `editor-plan-review`, `legacy-editor`, `editor-controls-parity`, `editor-accessibility`, `editor-global-accessibility`.
6. Build: `npm run check:bundle` after `npm run build`; no new gate. `routeJS` rows are reported only (design finding in the proposal).

### D6. Numbers and their source

- 66 KB raw / 24 KB gzip saving for a legacy visit: prediction from the table in the proposal (source size times 0.51, measured ratio of EP-111). Task 4.2 replaces it by the difference of the files requested by the legacy route before and after, measured locally with Playwright (`page.on("response")` sum of content-length of `.js`), labelled "local cloud measurement".
- No limit is added to `bundle-budget.json`. The largest lazy chunk stays `ProductsPage` (54160 raw); the group `editor-import` grows from 53986 to about 66000 raw, below `chunkJS.raw` 120000. Gzip is the tight value (prototype 23.82 kB, expected 24.5 to 25.3 kB against 25000). The one concrete fallback, applied when task 4.1 measures `editor-import` above 24000 gzip (a margin of 1000 for hash and glue changes): a second lazy group `editor-store`, rank 1 like `editor-import` (it may import `editor-base` and `editor-analysis`; `editor-import` and `editor-store` must not import each other), holding `RoutePreviewPanel`, `routePreviewView`, `PlanImportBlock` and `planImport`. `EDITOR_LAZY_GROUPS` then lists both; the browser requests two files instead of one, so every scenario accepts a request for `editor-import-` or `editor-store-`. The limit is never raised and no module moves back to `editor-analysis`. If both groups still do not fit, stop and write it under Questions.

## Error cases and risks

- Gzip of `editor-import` could exceed the `chunkJS.gzip` 25000. A reviewer prototype of the moved modules (not committed) built `editor-import` at 23.82 kB gzip (reviewer measurement, local cloud); `PlanImportBlock`, `StoreImportHost` and the failure state add about 0.7 to 1.5 kB, so 24.5 to 25.3 kB is expected, on the limit. Mitigation: the fallback of D6 (second lazy group `editor-store`). This is the main risk of the change.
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
4. Is the German failure message (D4: shown once in the sidebar, "Grundriss importieren" disabled) wanted, or should a failed chunk surface through the existing global error handling?
5. Should `PlanReviewPanel` (2.7 KB shell) move into the lazy group? The plan says no (tiny, and `planReviewLazy.test.ts` asserts it is eager).
6. Who carries the MODIFIED block for EP-111's "Chunk groups do not change what a route loads" (D2b): EP-112's implementation PR (plan), or an EP-111 follow-up archived first? The `routeJS` drop of about 15 percent is intended.
