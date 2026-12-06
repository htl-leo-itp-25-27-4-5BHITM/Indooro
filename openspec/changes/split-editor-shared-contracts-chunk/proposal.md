## Why

After EP-24 (`add-editor-route-preview`) and EP-53 (`add-beacon-plan-review-ui`) the largest lazy chunk of the Admin UI is `assets/contracts-<hash>.js`. Measured on `origin/eng/integration` (e5c32383), 2026-12-06, `cd admin-ui && npm ci && npm run build && npm run check:bundle`:

| Metric | Raw bytes | Gzip bytes |
| --- | ---: | ---: |
| `chunkJS` = `assets/contracts-Dg2Og3u-.js` | 149342 | 51339 |
| `initialJS` (budget 300000 raw, never raised) | 244454 | 76604 |
| `totalJS` (budget 805000) | 737239 | 250676 |
| `routeJS` `src/EditorRoute.tsx` / `src/LegacyEditorRoute.tsx` | 424436 / 414152 | 138859 / 135437 |

The chunk is 658 bytes below the 150000-byte note threshold of decision D-14 (`docs/engineering/CLOUD-ROUTINE.md` 3d, `CHUNK_WARN_RAW` in `admin-ui/scripts/bundle-gate.mjs`). EP-54 (`add-editor-undo-redo-and-autosave`, in progress, edits `LayoutEditor.tsx`) will very likely push it over.

Finding, different from the idea text: the chunk is not made of "contracts". `src/editor/contracts.ts` is a 1148-byte leaf (two type guards). Rollup names the shared chunk after the first module it finds, so the name hides what is inside. A sourcemap build (`npx vite build --sourcemap`, source sizes from the map, raw output 148890 bytes) shows that the chunk is the whole editor core, imported by `EditorRoute` and `LegacyEditorRoute` alike: `LayoutEditor.tsx` 67.8 KB of source, `reachability.ts` 31.3, `FloorplanImportPanel.tsx` 22.3, `UnderlayPanel.tsx` 14.1, `floorplanSvg.ts` 13.4, `floorplanImport.ts` 12.3, `useFloorplanImport.ts` 11.6, `coverage.ts` 11.1, `floorplanXml.ts` 10.2, `planImport.ts` 7.5, `CoveragePanel.tsx` 7.4, `RoutePreviewPanel.tsx` 6.7, `useRoutePreview.ts` 6.6 and about 20 smaller modules (291 KB of source in all). `vite.config.ts` has only one manual chunk rule (`react-vendor`) and `onlyExplicitManualChunks: true`, so nothing separates the editor feature groups.

The gate code for a per-chunk limit already exists (EP-100: `measure().chunkJS`, `verdicts()` fails when `budgets.chunkJS` is set), but `admin-ui/scripts/bundle-budget.json` has no `chunkJS` entry. Today only the warning at 150000 exists, and a warning does not change the exit code. So nothing fails when the chunk grows.

## What Changes

- `admin-ui/vite.config.ts` gets editor chunk groups through `manualChunks` (rule moved into a pure, tested module `admin-ui/scripts/chunk-groups.mjs` with a `.d.mts`, like `bundle-gate.mjs`). Indicative groups, to be fixed by the measurement in task 1.1: `editor-base` (leaf modules: geometry, model, metadata, selection, shelfTemplates, underlay, underlayAlignment, and `reachability`, because `FloorplanImportPanel.tsx` imports `analyzeReachability` from it and `editor-import` and `editor-analysis` must not import each other), `editor-import` (floorplan*, planImport, useFloorplanImport, FloorplanImportPanel, UnderlayPanel, RepeatLinePanel), `editor-analysis` (coverage, coverageView, useReachability, useCoverageOverlay, ReachabilityPanel, CoveragePanel, useRoutePreview, RoutePreviewPanel, routePreviewView). `LayoutEditor.tsx` stays outside every group (natural shared chunk), because it imports all groups and a group that contained it would form an import cycle. Estimated sizes after the split (source size times 0.51, the measured ratio): base about 10 KB (about 30 KB with `reachability`), import about 55 KB, analysis about 25 KB, remaining shared editor chunk about 45 KB. A throw-away prototype of exactly these groups on e5c32383 (reviewer, not committed) built without a circular-chunk warning and gave `editor-base` 31660, `editor-import` 57300, `editor-analysis` 23260, `contracts` (natural, with `LayoutEditor.tsx`) 47440 bytes raw; the two editor routes grew by about 0.5 percent and `initialJS` by 437 bytes. All below 120000 with the 149342 bytes spread over at least four chunks.
- `admin-ui/scripts/bundle-budget.json` gets `chunkJS` with `raw: 120000` and a gzip limit set from the measurement of task 3.2 (never above 45000). `npm run check:bundle` then exits 1 when any non-initial, non-worker JS file is larger. The 150000 warning stays as a second line.
- New unit tests: the chunk rule maps module ids to groups; the groups have no import cycle (static import scan of `src/editor/**`, same technique as `planReviewLazy.test.ts`); the budget file holds `chunkJS.raw <= 120000`; `verdicts()` fails at 120001 and passes at 120000 on a synthetic measure.
- No change of source under `admin-ui/src/**` (no component, no hook, no CSS). No behaviour change: the same modules are loaded by the same routes; only the file boundaries move.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `admin-ui-bundle-gate` (created by EP-100 `split-admin-ui-bundle-by-route`, still an unarchived change at planning time): three ADDED requirements ("Editor code is split into dependency-ordered chunk groups", "No lazy chunk above 120000 bytes raw", "Chunk groups do not change what a route loads"). No MODIFIED requirement, because EP-100's requirement texts stay as they are (its warning at 150000 stays).

## Impact

- Files: `admin-ui/vite.config.ts` (manualChunks rule calls the new module), new `admin-ui/scripts/chunk-groups.mjs` and `chunk-groups.d.mts`, `admin-ui/scripts/bundle-budget.json` (add `chunkJS`), new `admin-ui/src/chunkGroups.test.ts`, extended `admin-ui/src/bundleGate.test.ts`. Nothing under `admin-ui/src/editor/**` and nothing in `.github/workflows/**` (CI already runs `npm run check:bundle` in `ci.yaml`).
- Hard dependency: EP-100 (merged; supplies `chunkJS`, `routeJS`, `bundle-gate.mjs`, `onlyExplicitManualChunks`, and lazy routes).
- Soft dependency / overlap: EP-54 (`add-editor-undo-redo-and-autosave`, in progress, lane `editor`). It edits `LayoutEditor.tsx` and adds modules to `admin-ui/src/editor/**`. This change does not touch those files, so there is no textual conflict. The semantic overlap is the bundle: EP-54's new modules fall into whatever group the chunk rule gives them. The rule therefore lists groups by explicit module name and sends every unlisted editor module to the natural shared chunk (never an error), and the new `chunkJS` gate tells EP-54's PR if it still grows a chunk past 120000. Merge order is free; whichever merges second re-runs `npm run build && npm run check:bundle` and quotes the numbers. Other soft: EP-19, EP-22, EP-23, EP-44, EP-48, EP-52, EP-55 (blocked-by-budget changes that touch admin-ui pages; they do not change the editor chunk).
- Lane: `admin-ui` (build configuration and gate scripts only; no `admin-ui/src/editor/**` file is changed, so the `editor` lane is not taken).
- Shared gates named: bundle gate `npm run check:bundle` (`initialJS` 300000 raw/100000 gzip never raised; `totalJS` 805000/275000 and `css` 120000/20000 not raised; new `chunkJS` 120000 raw added), `admin-ui/tests/browser/**` (lazy editor loading, `editor-plan-review.spec.ts` network assertion about lazily fetched scripts), visual baselines (D-10; expected unchanged), `admin-ui/src/editor/planReviewLazy.test.ts` (must stay green), cloud-routine check `openspec validate --all --strict`.
- Cloud class 1 (Linux, no network beyond `npm ci`).
- NOT in this change: lazy-loading the store-only editor panels so that `LegacyEditorRoute` skips them (needs edits in `LayoutEditor.tsx`, editor lane, overlaps EP-54; queued as idea EP-112), any raise of a budget, a `routeJS` limit, minification or dependency changes, `react-vendor` rule, workers.
