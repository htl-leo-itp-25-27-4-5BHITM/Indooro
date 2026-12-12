## Why

`LegacyEditorRoute` (global customer layout, `mode="legacy"`) and `EditorRoute` (store layout, `mode="store"`) both render `LayoutEditor`, and `LayoutEditor.tsx` imports every editor panel statically. Seven editor pieces exist only for `mode === "store"` and are never rendered in legacy mode (`admin-ui/src/editor/LayoutEditor.tsx` on `origin/eng/integration` 9639eea3): the floorplan import dialog and its hook (`FloorplanImportPanel`, `useFloorplanImport`, line 667 and 140), the underlay panel (line 688), the repeat line panel (689), the plan review panel (691), the route preview panel and layer (692, 729), and the beacon plan import block `PlanImportBlock` (694, exported from `CoveragePanel.tsx`). Six of the seven become lazy; the plan review panel (2.7 KB shell) stays eager. The legacy route still downloads and parses all of it. EP-111 (merged) cut the editor core into chunks and left this as step two (EP-111 design D3: "the legacy route skips about 70 KB").

Local cloud measurement (not a team measurement), 2026-12-06, `cd admin-ui && npm ci && npm run build && npm run check:bundle` on 9639eea3:

| Chunk or metric | Raw bytes | Gzip bytes |
| --- | ---: | ---: |
| `editor-import-*.js` (floorplan*, `useFloorplanImport`, `FloorplanImportPanel`, `UnderlayPanel`, `RepeatLinePanel`) | 53986 | 19584 |
| `editor-base-*.js` (metadata, selection, shelfTemplates, `underlay`, `underlayAlignment`, `reachability`, `planImport`) | 24883 | 10328 |
| `editor-analysis-*.js` (coverage, coverageView, `useReachability`, `useCoverageOverlay`, panels, `useRoutePreview`, `RoutePreviewPanel`, `routePreviewView`) | 23248 | 8421 |
| `contracts-*.js` (`LayoutEditor.tsx` and the unlisted rest) | 47940 | 15100 |
| `initialJS` (budget 300000 / 100000, never raised) | 245061 | 77470 |
| `totalJS` (budget 805000 / 275000) | 746474 | 257742 |
| `chunkJS` largest lazy chunk (`ProductsPage`; limit 120000 / 25000) | 54160 | 17137 |
| `routeJS` `src/EditorRoute.tsx` / `src/LegacyEditorRoute.tsx` (14 files each) | 427106 / 416813 | 142934 / 139501 |

Prediction (not a measurement): the modules that only a store editor needs add up to about 134 KB of source (floorplan* 53.8, `useFloorplanImport` 11.6, `FloorplanImportPanel` 22.4, `UnderlayPanel` 14.1, `RepeatLinePanel` 2.4, `underlay` 2.5, `underlayAlignment` 5.0, `RoutePreviewPanel` 6.7, `routePreviewView` 2.3, `planImport` 7.5). With the build's raw/source ratio of about 0.51 (EP-111 proposal) that is about 66 KB raw and about 24 KB gzip (editor-import 53986 raw is measured; the remaining 12 KB are the moved base and analysis modules) that a legacy visit no longer fetches, parses or evaluates.

Finding, different from the idea text: `routeJS` cannot show this saving per route. `bundle-gate.mjs` computes `routeJS` from the static `imports` closure of the route chunk, so as soon as the panels are `import()`ed, `routeJS` falls for both editor routes by the whole lazy group, although the store route fetches the group right after mounting. The proof of the per-route saving must therefore be a network assertion in Playwright, and `routeJS` is only reported.

Second finding: `LayoutEditor` calls `useFloorplanImport()` unconditionally (line 140) and uses the session in three places (`floorplan.reset()` at 654 and 620, `floorplan.startRepeat` at 689). A plain `React.lazy` of the panel is not enough; the hook must move behind the lazy boundary, which is why this is a refactor of `LayoutEditor.tsx` and not a configuration change.

## What Changes

- New `admin-ui/src/editor/StorePanelsBoundary.tsx` (error boundary plus the context `StorePanelsFailure`, design D4: one German message in the sidebar, `null` elsewhere, "Grundriss importieren" disabled after a failure).
- New `admin-ui/src/editor/StoreImportHost.tsx` (default export, lazy): owns `useFloorplanImport()` and renders `FloorplanImportPanel`; renders `RepeatLinePanel` into the sidebar slot through a portal so that the DOM position of the sidebar stays as before. `LayoutEditor` keeps only `floorplanOpen` and a reset counter and passes `open`, `onClose`, `onApply`, `document`, `disabled`, `resetToken` and `repeatSlot`.
- `LayoutEditor.tsx` replaces the static imports of `UnderlayPanel`, `RoutePreviewPanel`, `RoutePreviewLayer`, `PlanImportBlock` and the host by `React.lazy` (`const X = lazy(() => import("./X"))`, same pattern as `PlanReviewLayer` and `LocalDraftController`), each in `{mode === "store" && <Suspense fallback={null}>…</Suspense>}` in the place of today's JSX, so legacy mode never requests them. The hook `useFloorplanImport` is no longer called in `LayoutEditor`. `useRoutePreview(…, mode === "store")` and `usePlanReview` stay (small, already inert in legacy mode).
- `PlanImportBlock` moves from `CoveragePanel.tsx` to its own file `PlanImportBlock.tsx` (default export), so that `CoveragePanel.tsx` (used in both modes) no longer imports `planImport`.
- `RoutePreviewPanel.tsx` gets default exports for the panel and the layer (or two thin files), for `lazy()`.
- `admin-ui/scripts/chunk-groups.mjs`: group `editor-import` becomes the one lazy store-only group (it keeps its modules and receives `underlay`, `underlayAlignment`, `planImport`, `PlanImportBlock`, `StoreImportHost`, `RoutePreviewPanel`, `routePreviewView` from `editor-base` and `editor-analysis`). A new constant `EDITOR_LAZY_GROUPS = ["editor-import"]` states that no eager module may import the group statically.
- Tests: `chunkGroups.test.ts` is extended (store-only group is reached from `LayoutEditor.tsx` only through `import()`); new `admin-ui/src/editor/storePanelsLazy.test.ts` (same technique as `planReviewLazy.test.ts`); two Playwright specs (legacy route fetches no `editor-import` chunk; store route still has every panel, also when the chunk is delayed by `page.route`).
- Behaviour in store mode stays the same except for one timing difference: the six lazy store-only parts appear when their chunk has arrived (about one network round trip after the editor renders). A click on "Grundriss importieren" before that is not lost (design D4).

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `admin-ui-bundle-gate` (created by EP-100, EP-111 adds to it, both still unarchived changes at planning time): two ADDED requirements ("Store-only editor modules are not loaded in legacy mode", "The lazy store group has no eager importer").
- `editor-floorplan-underlay` (existing): one ADDED requirement ("Store-only editor tools keep their behaviour when loaded on demand").
- No MODIFIED requirement, because no requirement text of the archived or the unarchived changes needs a different statement; the group list of EP-111's first requirement is amended by the design (D2) and the open question about archive order, not by a MODIFIED block (a MODIFIED block cannot target a requirement that is not in `openspec/specs/` yet).
- EP-111's requirement "Chunk groups do not change what a route loads" (`routeJS` within 3 percent) becomes false once this change lands: the `routeJS` of both editor routes falls by about 15 percent (prediction), which is the intended saving. Design D2b says who carries the MODIFIED block; open question 6.

## Impact

- Files (lane `editor`, `admin-ui/src/editor/**`): `LayoutEditor.tsx` (about 25 changed lines), new `StoreImportHost.tsx`, new `StorePanelsBoundary.tsx` (with the failure context), new `PlanImportBlock.tsx`, `CoveragePanel.tsx` (PlanImportBlock removed, import of `planImport` removed), `RoutePreviewPanel.tsx` (exports), `UnderlayPanel.tsx` and `RepeatLinePanel.tsx` (default export only, if the implementer prefers it over `.then`), `admin-ui/scripts/chunk-groups.mjs` (lists; fallback group `editor-store` if gzip of `editor-import` measures above 24000, design D6), `admin-ui/src/chunkGroups.test.ts`, new `admin-ui/src/editor/storePanelsLazy.test.ts`, new `admin-ui/tests/browser/editor-lazy-panels.spec.ts`. About 300 to 450 changed lines including tests.
- Hard dependency: EP-111 (merged; `chunk-groups.mjs`, `chunkJS` gate). Not stated as hard in the queue, but the group names and the dependency test come from it.
- Soft dependency / overlap: EP-54, EP-20, EP-23, EP-24 and EP-53 (all merged, `merged-open-human-tasks`, so the editor lane is free of writers at planning time; verified in `backlog.yaml` on 9639eea3). Open PRs on 2026-12-06 that touch `admin-ui/src/editor/**`: none (PR 376 EP-55, 385 EP-66, 371 EP-48 checked by file list). EP-55 (`improve-admin-ui-accessibility`, review) may later touch `LayoutEditor.tsx`; whichever merges second merges `eng/integration` and re-runs `npm test` and `check:bundle`.
- Shared gates named: bundle gate `npm run check:bundle` (`initialJS` 300000 raw / 100000 gzip never raised, `totalJS`, `css` and `chunkJS` unchanged; D-14), `admin-ui/src/editor/planReviewLazy.test.ts` (must stay green; `PlanReviewPanel` stays eager), Playwright `admin-ui/tests/browser/**` (`legacy-editor`, `editor-floorplan-import`, `editor-underlay`, `editor-route-preview`, `editor-plan-import`, `editor-plan-review`, `editor-controls-parity`, `editor-accessibility`), visual baseline `layout-editor` in `tests/browser/visual/screens.spec.ts` (D-10; expected unchanged, task tagged `(Mensch: Baselines prüfen)`), cloud-routine check `openspec validate --all --strict`.
- Cloud class 1 (Linux, no network beyond `npm ci`). The visual project does not run reliably in the cloud sandbox (49 of 51 screenshots differ there, EP-111 task 4.3), so the baseline check is a human task.
- NOT in this change: lazy loading of `PlanReviewPanel` (2.7 KB shell, kept eager on purpose, `planReviewLazy.test.ts` requires it), of the coverage and reachability panels (both modes use them), `useRoutePreview` and `usePlanReview` (small hooks), a `routeJS` limit, any raised budget, a prefetch hint for the store route, a change of the workers, and an edit of `LegacyEditorRoute.tsx` or `EditorRoute.tsx`.
