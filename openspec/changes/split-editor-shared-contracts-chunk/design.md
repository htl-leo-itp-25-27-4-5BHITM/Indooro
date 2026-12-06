## Context

Evidence is in the proposal (measured 2026-12-06 on e5c32383). Vite config: `build.rollupOptions.output.manualChunks(id)` returns `react-vendor` for React packages and nothing else; `onlyExplicitManualChunks: true` means modules without a manual rule go through the natural chunking. `LayoutEditor.tsx` statically imports about 25 editor modules and lazily imports `PlanReviewLayer`, `PlanReviewPanel` imports `PlanReviewBody` lazily, `useRoutePreview` imports `routePreview` and `usePlanReview` imports `planReport` dynamically (EP-24, EP-53). Both `EditorRoute.tsx` and `LegacyEditorRoute.tsx` import `LayoutEditor`, so both pull the same chunk; the natural chunking merged all of it into one file named after `contracts.ts`.

D-14 (CLOUD-ROUTINE 3d): `initialJS` at most 300000 raw, never raised by the routine; no lazy chunk above 150000 raw without a PR note. EP-100's spec text says the gate fails when `chunkJS` exceeds a limit in `bundle-budget.json`; the file has none.

## Goals / Non-Goals

Goals:
- No lazy JavaScript chunk above 120000 bytes raw (target of the owner's planning request), with the editor chunk spread over several files so that EP-54 and later editor features have room (about 30 percent of 150000 as headroom per chunk).
- A gate that fails, not only warns, when a lazy chunk exceeds that.
- No raised budget, no behaviour change, no edit of editor sources.

Non-Goals:
- Making `LegacyEditorRoute` load less than `EditorRoute` (D3 explains why a pure configuration change cannot do that).
- Reducing the total size; chunk boundaries add a few hundred bytes of module glue, `totalJS` may grow by about 1 percent (budget 805000, measured 737239).
- Touching the entry chunk, `react-vendor`, workers, CSS.

## Decisions

### D1. Split by feature group with `manualChunks`, ordered by dependency

Alternative A: `React.lazy` for the heavy panels (floorplan import, underlay, route preview). Real saving for routes, but it needs edits in `LayoutEditor.tsx` (hooks such as `useFloorplanImport` are called unconditionally there) and Suspense fallbacks inside the editor; it collides with EP-54 in the same file and changes loading timing (visual baselines, Playwright). Rejected for this change, queued as EP-112.
Alternative B: raise the threshold or add a PR note. Forbidden by the owner's request (no gate raised) and does not give EP-54 room.
Alternative C: one manual chunk for the whole `src/editor/` directory. Same 149 KB. Rejected.
Chosen: explicit groups through `manualChunks`, defined in a pure module `scripts/chunk-groups.mjs` exporting `editorChunk(id: string): string | undefined` and `EDITOR_GROUPS` (group name to list of module basenames). A group must only import from itself or from a group lower in the order `editor-base` < `editor-import` and `editor-analysis` (these two must not import each other). `LayoutEditor.tsx` and every module not listed stay out of the rule. A cycle between groups would make Rollup emit circular chunk imports (works at runtime with ESM live bindings, but it hides initialisation order bugs), so the test in D4 forbids it.

Exception, `EDITOR_FOUNDATION` (`geometry`, `model`, `validation`): `anchors.ts` (AnchorPrintPage) already imports `validation`, which imports `geometry` and `model`, so these three sit in a small shared chunk. Listing them in `editor-base` would make AnchorPrintPage load the whole base group (measured +25 KB on that route). They stay unlisted; groups may import them because they import nothing but each other and so cannot close a cycle. The dependency test checks both facts.

If the dependency scan (task 1.2) finds a module that two groups need, it moves to the lower group (`editor-base`) rather than creating a cycle. Known cases: `FloorplanImportPanel.tsx` (`editor-import`) imports `reachability.ts`, so `reachability` belongs to `editor-base`, not to `editor-analysis`. `CoveragePanel.tsx` contains `PlanImportBlock`, which imports `planImport.ts`; `planImport.ts` goes to `editor-base` if `editor-analysis` would otherwise import `editor-import`.

### D2. Module ids by basename list, not by directory

`manualChunks(id)` receives absolute ids. The rule normalises `\` to `/`, strips query strings, requires the path to contain `/admin-ui/src/editor/` (or `/src/editor/`), and compares the file name without extension against `EDITOR_GROUPS`. Unknown editor modules (EP-54's new files, future files) fall through to natural chunking. No glob, so that a new file never silently lands in a group and an existing group never grows without the author seeing the list in the diff. Alternative: group by prefix (`floorplan*`). Rejected: prefix rules would absorb new files without review.

### D3. What this change can and cannot promise per route

With `manualChunks` only, a static importer still loads every chunk it needs. `EditorRoute` and `LegacyEditorRoute` both render `LayoutEditor`, which statically imports all groups, so both routes still load all of them; `routeJS` for both stays near today's 424436 and 414152 (plus glue). The change gives smaller, separately cacheable files (an edit of `reachability.ts` invalidates 35 KB instead of 149 KB), a gate with room, and a structure on which EP-112 can lazy-load whole groups for the store-only editor panels (`mode === "store"` in `LayoutEditor.tsx`: floorplan import, underlay, repeat line, plan import, plan review, route preview) so that the legacy route skips about 70 KB. The owner's wish "each editor route only loads what it needs" is therefore met in two steps; this change is step one and says so. Measurement of how much step two saves is in task 3.4 (a prediction from the group sizes, not a claim).

### D4. Tests

1. `chunkGroups.test.ts`: `editorChunk` returns the group for each listed module (absolute posix and Windows-style ids, with `?v=1`), `undefined` for `LayoutEditor`, for an unlisted editor module, for a non-editor module and for `node_modules`.
2. Same file: dependency order. Scans static value imports of every listed module with the technique of `planReviewLazy.test.ts` (regex, `import type` ignored, `.ts`/`.tsx` resolution) and asserts that each module imports only modules of its own group, of a lower group, or unlisted modules that do not import a listed module of a higher group; asserts no listed module imports `LayoutEditor`; and asserts that every relative static import of a listed module is itself listed or lies outside `src/editor/` (for example `validation`, `../api/client`). An unlisted editor module imported by a group would land in the natural chunk together with `LayoutEditor.tsx`, which imports every group, and that is a chunk cycle (group to natural chunk to group); the test therefore catches a forgotten `floorplanClassify` or `coverageView` before the build does.
3. `bundleGate.test.ts` (extended): the committed `bundle-budget.json` has `chunkJS.raw` at most 120000 and `chunkJS.gzip` at most 45000; `verdicts()` with `chunkJS` 120001 raw returns exit code 1 and the message `chunkJS.raw: 120001 exceeds budget 120000 bytes (assets/x.js)`; 120000 passes.
4. Build-level: `npm run check:bundle` after `npm run build` (already in CI) fails above the limit. No new CI step.

### D5. Numbers and their source

- 120000 raw: the owner's target in the planning request (guess about headroom: 20 percent below the 150000 threshold); the measured post-split maximum is expected at about 70000 (estimate = source size times 0.51, the measured ratio 148890/291215 of this build). Task 3.2 replaces the estimate by the measured value and writes it into the PR.
- gzip limit: guess 45000 before measurement (the old chunk is 51339 gzip, the largest new chunk is expected near 25000). Task 3.2 sets the final gzip limit to the largest measured lazy chunk rounded up to the next 5000 plus one further 5000 step of headroom (the largest chunk may be an unrelated page), but never above 45000. If the largest chunk measures above 45000 gzip after the split, the groups are re-cut, the budget is not raised.

## Error cases and risks

- Circular chunk warning from Rollup: fails task 2.4 (build output is checked for `Circular`); fix by moving the shared module down a group.
- A group still above 120000 after the cut (for example `editor-import` bigger than estimated): split it by the next seam (`floorplanXml`/`floorplanSvg`/`floorplanImport` versus `FloorplanImportPanel`/`useFloorplanImport`/`UnderlayPanel`), do not raise the limit.
- EP-54 merges first and adds modules to `LayoutEditor`'s natural chunk: the remaining shared chunk (about 35 KB) has room for it; if a new module is big, the `chunkJS` gate names the file and the author adds it to a group by editing `EDITOR_GROUPS`.
- Chunk hashes change for the editor files, as with any build; `admin-ui/scripts/verify-candidate.mjs` and `package-candidate.mjs` read the manifest, not fixed names. Task 2.5 checks that no script or test names `contracts-` as a file (a grep over `admin-ui/scripts`, `admin-ui/tests`, `.github/workflows`).
- Visual and browser tests: no markup or CSS changes. If a baseline differs, that is a defect of this change, not a baseline to regenerate.
- Module-glue overhead raises `totalJS` slightly; budget has 67761 bytes of room, no change needed.

## Migration

None. No data, no API, no CSS. Reverting is deleting the rule and the budget entry.

## Open questions for the team (not decided here)

1. Is a hard `chunkJS` limit of 120000 raw acceptable as the new D-14 line (the owner asked for it as a target; the D-14 text says 150000 with a note)? The CLOUD-ROUTINE text should then name 120000. This change does not edit CLOUD-ROUTINE.md; the PR asks the team and the orchestrator can fold it into the next D-14 amendment.
2. Do we want a `routeJS` limit now (EP-100 allows it)? Editor routes are at 424436 and the Products route at 301412 raw; a limit without a measurement of what is acceptable would be a guess, so none is added here.
3. Take EP-112 (lazy store-only panels) before or after EP-54 merges? It edits `LayoutEditor.tsx`, so it must wait for EP-54, EP-20 and EP-23 to leave the editor lane.
