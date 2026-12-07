# admin-ui-bundle-gate Specification

## Purpose
TBD - created by archiving change split-editor-shared-contracts-chunk. Update Purpose after archive.
## Requirements
### Requirement: Editor code is split into dependency-ordered chunk groups
The Admin UI build SHALL assign the editor modules listed in `EDITOR_GROUPS` (`admin-ui/scripts/chunk-groups.mjs`) to explicit manual chunks (`editor-base`, `editor-import`, `editor-analysis`) through the `manualChunks` option of `admin-ui/vite.config.ts`. A module of a group SHALL import only modules of its own group, of a lower group (order: `editor-base` below `editor-import` and `editor-analysis`, which SHALL NOT import each other), or the foundation modules `EDITOR_FOUNDATION` (`geometry`, `model`, `validation`), which stay in the natural chunking on purpose and SHALL import nothing but each other (so they cannot close a chunk cycle); every other relative import of a listed module that points into `src/editor/` SHALL itself be listed (so that no group depends on the natural chunk that holds `LayoutEditor.tsx`); no listed module SHALL import `LayoutEditor.tsx`. An editor module that is not listed SHALL stay in the natural chunking.

#### Scenario: Listed module is mapped to its group
- **GIVEN** the module id `/repo/admin-ui/src/editor/reachability.ts?v=1`
- **WHEN** `editorChunk(id)` is called
- **THEN** it returns the group that lists `reachability`

#### Scenario: Unlisted or foreign module is not mapped
- **GIVEN** the ids of `src/editor/LayoutEditor.tsx`, of a new file `src/editor/autosaveDraft.ts` that no group lists, of `src/ProductsPage.tsx` and of a file below `node_modules`
- **WHEN** `editorChunk(id)` is called for each
- **THEN** each call returns `undefined`

#### Scenario: A group imports a higher group
- **GIVEN** a listed module of `editor-base` that statically imports a module of `editor-import`
- **WHEN** `npm test` runs `src/chunkGroups.test.ts`
- **THEN** the dependency-order test fails and names the importing module and the imported module

### Requirement: No lazy chunk above 120000 bytes raw
`admin-ui/scripts/bundle-budget.json` SHALL contain `chunkJS` with `raw` at most 120000 and `gzip` at most 45000, so that `npm run check:bundle` exits with code 1 and prints `chunkJS.raw: <size> exceeds budget <limit> bytes (<file>)` when any JavaScript file that is neither part of the initial set nor a worker is larger. A change SHALL NOT raise these two values without a team decision (TD id) named in the pull request. The warning at 150000 bytes of decision D-14 SHALL remain.

#### Scenario: Built output stays within the limit
- **GIVEN** a production build of the split configuration
- **WHEN** `npm run check:bundle` runs
- **THEN** the largest lazy chunk (`chunkJS`) is at most 120000 bytes raw, no file name in the output starts with `assets/contracts-` above 120000, and the exit code is 0

#### Scenario: A lazy chunk grows past the limit
- **GIVEN** measured sizes in which the largest lazy chunk `assets/x.js` is 120001 bytes raw
- **WHEN** the gate verdict is computed with the committed `bundle-budget.json`
- **THEN** the exit code is 1 and the message is `chunkJS.raw: 120001 exceeds budget 120000 bytes (assets/x.js)`

#### Scenario: A lazy chunk is exactly at the limit
- **GIVEN** measured sizes in which the largest lazy chunk is 120000 bytes raw
- **WHEN** the gate verdict is computed
- **THEN** the exit code is 0 for `chunkJS`

#### Scenario: Budget file is edited upwards
- **GIVEN** a pull request raises `chunkJS.raw` above 120000 or `chunkJS.gzip` above 45000
- **WHEN** the unit test `bundleGate.test.ts` runs
- **THEN** it fails

### Requirement: Chunk groups do not change what a route loads
Splitting the editor chunk SHALL NOT change which modules a route loads or the behaviour of any editor feature: no non-test file under `admin-ui/src/**` is changed by the split, the initial set stays unchanged in content (`initialJS.raw` at most the value measured before the change, 244454, plus 2000 bytes of glue), `totalJS` and `css` budgets stay unchanged, and the `routeJS` of `src/EditorRoute.tsx` and `src/LegacyEditorRoute.tsx` grows by at most 3 percent over the values measured before the change (424436 and 414152 bytes raw). It MAY fall: `lazy-load-store-only-editor-panels` (EP-112) moves the store-only modules behind `import()`, which leaves the static closure of both routes by design; the per-route proof of that saving is a network assertion in Playwright, not `routeJS`.

#### Scenario: Editor route still loads the editor
- **GIVEN** the packaged candidate and an administrator with access to a store
- **WHEN** the editor route `/admin/next/editor/?storeId=<id>` is opened
- **THEN** the editor canvas, the toolbar and the panels render as before the split and the Playwright editor specs of `admin-ui/tests/browser/` pass without a changed baseline

#### Scenario: Route sizes are compared
- **GIVEN** the table printed by `npm run check:bundle` before and after the split
- **WHEN** the `routeJS` rows of `src/EditorRoute.tsx` and `src/LegacyEditorRoute.tsx` are compared
- **THEN** each grew by at most 3 percent raw (a fall is allowed, see EP-112) and `initialJS`, `totalJS` and `css` stay within their unchanged budgets

#### Scenario: Plan review stays lazy
- **GIVEN** the groups from `EDITOR_GROUPS`
- **WHEN** `src/editor/planReviewLazy.test.ts` runs
- **THEN** it passes unchanged: `planReport`, `planReportView`, `PlanReviewBody` and `PlanReviewLayer` are in no group and are not statically reachable from the editor entry

