# admin-ui-bundle-gate Specification

## Purpose
Defines the JavaScript size gate of the React admin (`admin-ui/`): editor chunk groups (`admin-ui/scripts/chunk-groups.mjs`), lazy route loading, and the budgets in `admin-ui/scripts/bundle-budget.json` checked by `npm run check:bundle` (`admin-ui/scripts/check-bundle-budget.mjs`, logic in `bundle-gate.mjs`). CI runs the check after packaging the admin bundle.
## Requirements
### Requirement: Editor code is split into dependency-ordered chunk groups
The Admin UI build SHALL assign the editor modules listed in `EDITOR_GROUPS` (`admin-ui/scripts/chunk-groups.mjs`) to explicit manual chunks (`editor-base`, `editor-import`, `editor-store`, `editor-analysis`) through the `manualChunks` option of `admin-ui/vite.config.ts`. A module of a group SHALL import only modules of its own group, of a lower group (order: `editor-base` below `editor-import`, `editor-store` and `editor-analysis`, which SHALL NOT import each other), or the foundation modules `EDITOR_FOUNDATION` (`geometry`, `model`, `validation`), which stay in the natural chunking on purpose and SHALL import nothing but each other (so they cannot close a chunk cycle); every other relative import of a listed module that points into `src/editor/` SHALL itself be listed (so that no group depends on the natural chunk that holds `LayoutEditor.tsx`); no listed module SHALL import `LayoutEditor.tsx`. An editor module that is not listed SHALL stay in the natural chunking.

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

### Requirement: Route own JavaScript has a committed limit
`admin-ui/scripts/bundle-gate.mjs` `measure()` SHALL return `routeOwnJS`: for each route key, the raw and gzip size of the files of that route that are not in the initial set, so that `routeOwnJS[key] + initialJS` equals `routeJS[key]` for both metrics. `admin-ui/scripts/bundle-budget.json` SHALL contain `routeOwnJS` with `raw` and `gzip` as the ceiling for every route and `routes`, a map from the manifest key of each page module to its own `raw` and `gzip` limit. Each limit SHALL be the value measured by `npm run check:bundle` plus 10 percent (computed as `measured * 11 / 10`, rounded up to a whole byte, in integer arithmetic), rounded up to the next 1000 bytes when the measured value is below 50000 and to the next 5000 bytes otherwise. `npm run check:bundle` SHALL exit 1 and print `routeOwnJS.<metric>: <size> exceeds budget <limit> bytes (route <key>)` when a route exceeds its own limit, or the ceiling when it has no entry. A value equal to the limit SHALL pass. A route without an entry and an entry for a route that is not in the build SHALL print a warning and SHALL NOT change the exit code. An entry that is not a positive safe integer, or that is above the ceiling, SHALL make the check throw `Invalid budget: routeOwnJS.routes.<key>.<metric>`. The ceiling SHALL NOT be raised above 135000 raw and 47000 gzip, and no change SHALL raise an entry without a team decision (TD id) named in the pull request. `routeJS`, `initialJS`, `totalJS`, `css` and `chunkJS` SHALL NOT be changed by this requirement.

#### Scenario: Own size is computed without the initial set
- **GIVEN** a synthetic manifest with initial files of 4000 raw bytes, a page chunk of 500 and a shared static import of 2000
- **WHEN** `measure` runs
- **THEN** `routeOwnJS` for that page is 2500 raw and `routeJS` for it is 6500 raw

#### Scenario: One small page grows past its own limit
- **GIVEN** the committed `bundle-budget.json` and a measurement in which `src/Dashboard.tsx` own raw is one byte above its committed `routeOwnJS.routes` entry
- **WHEN** `verdicts` runs
- **THEN** the exit code is 1 and the message list contains `routeOwnJS.raw: <limit+1> exceeds budget <limit> bytes (route src/Dashboard.tsx)`

#### Scenario: Initial set grows but no page does
- **GIVEN** a measurement in which `initialJS` and every `routeJS` value grow by 20000 bytes and every own value equals its limit
- **WHEN** `verdicts` runs
- **THEN** no message starts with `routeOwnJS`

#### Scenario: A route is exactly at its own limit
- **GIVEN** a measurement in which every route own value equals its committed limit
- **WHEN** `verdicts` runs
- **THEN** there is no `routeOwnJS` message and no `routeOwnJS` warning

#### Scenario: New page without entry or removed page with entry
- **GIVEN** a measured route `src/NewPage.tsx` below the ceiling without an entry, and an entry `src/GonePage.tsx` for a route not in the build
- **WHEN** `verdicts` runs
- **THEN** the exit code is 0 and one warning names each of the two keys

#### Scenario: Invalid entry cannot disable a limit
- **GIVEN** a `routeOwnJS.routes` entry whose `raw` is `0`, a string, or above the ceiling
- **WHEN** `verdicts` runs
- **THEN** it throws `Invalid budget: routeOwnJS.routes.<key>.raw`

#### Scenario: Group is optional
- **GIVEN** a budget file without `routeOwnJS`
- **WHEN** `verdicts` runs
- **THEN** no `routeOwnJS` message or warning is produced

#### Scenario: Budget file is edited upwards
- **GIVEN** a pull request that raises `routeOwnJS.raw` above 135000 or `routeOwnJS.gzip` above 47000
- **WHEN** `npm test` runs `src/bundleGateCli.test.ts`
- **THEN** the pin test fails until the pull request cites a TD id and edits that test

### Requirement: Store-only editor modules are not loaded in legacy mode
The Admin UI SHALL load the editor modules that only `mode === "store"` renders (floorplan import and its hook, underlay panel, repeat line panel, route preview panel and layer, beacon plan import block) through dynamic `import()` from `admin-ui/src/editor/LayoutEditor.tsx`, in one lazy manual chunk group (`editor-import` in `admin-ui/scripts/chunk-groups.mjs`; a second group `editor-store` is allowed when the gzip size of the first would exceed 24000, design D6). Opening the global editor route (`LegacyEditorRoute`, `mode="legacy"`) SHALL NOT request a script file of these groups. Opening the store editor route SHALL request it when the editor renders. `initialJS` SHALL stay at most the value measured before the change plus 1000 bytes of glue and SHALL never be raised.

#### Scenario: Legacy route does not fetch the store group
- **GIVEN** the packaged candidate and an administrator
- **WHEN** the global editor route `/admin/next/editor/` is opened and the editor canvas is visible
- **THEN** no request for a script whose file name starts with `editor-import-` or `editor-store-` was made, and the sections "Grundrissbild", "Regalreihe" and "Routenvorschau" do not exist

#### Scenario: Store route fetches the store group
- **GIVEN** the packaged candidate and an administrator with access to a store
- **WHEN** the store editor route `/admin/next/editor/?storeId=<id>` is opened
- **THEN** a script request for `editor-import-*.js` (and `editor-store-*.js` if the second group exists) is made and the sections "Grundrissbild", "Regalreihe" and "Routenvorschau" become visible

#### Scenario: Eager code does not import the lazy group statically
- **GIVEN** the static value imports reachable from `LayoutEditor.tsx`
- **WHEN** `npm test` runs `src/editor/storePanelsLazy.test.ts`
- **THEN** none of the lazy group's modules is reachable, and the test fails with the importing and the imported module named when one is added

#### Scenario: Budgets stay
- **GIVEN** a production build after the change
- **WHEN** `npm run check:bundle` runs
- **THEN** the exit code is 0, `initialJS` is not above the value before the change plus 1000 bytes, and `bundle-budget.json` is not changed in any value

### Requirement: A failed store group degrades to a message
When the script of the store-only group cannot be loaded, the store editor SHALL show one message ("Import- und Vorschau-Werkzeuge konnten nicht geladen werden. Seite neu laden.") in place of the store-only panels and SHALL render it exactly once, SHALL disable "Grundriss importieren", SHALL render nothing at the other sites (never a block element inside the SVG canvas), and SHALL keep canvas, toolbar, element editing and "Entwurf speichern" usable.

#### Scenario: Chunk request is blocked
- **GIVEN** the store editor with the requests for `editor-import-*.js` and `editor-store-*.js` aborted
- **WHEN** the editor is opened
- **THEN** the message is visible, an element can be created and selected, and "Entwurf speichern" is enabled after the change; the message appears once (in the sidebar), "Grundriss importieren" is disabled, and the route preview layer in the canvas renders nothing

### Requirement: Every route has a committed JavaScript limit
`admin-ui/scripts/bundle-budget.json` SHALL contain `routeJS` with `raw` and `gzip` as the ceiling for every route and `routes`, a map from the manifest key of each page module (for example `src/ProductsPage.tsx`) to its own `raw` and `gzip` limit. Each limit SHALL be the value measured by `npm run check:bundle` plus 10 percent, rounded up to the next 5000 bytes. `npm run check:bundle` SHALL exit 1 and print `routeJS.<metric>: <size> exceeds budget <limit> bytes (route <key>)` when a route exceeds its own limit, or the ceiling when it has no entry. A value equal to the limit SHALL pass. A route without an entry SHALL print a warning and a `routes` entry for a route that is not in the build SHALL print a warning; neither SHALL change the exit code. An entry that is not a positive safe integer, or that is above the ceiling, SHALL make the check throw `Invalid budget: routeJS.routes.<key>.<metric>`. The ceiling SHALL NOT be raised above 405000 raw and 135000 gzip, and no change SHALL raise a route limit without a team decision (TD id) named in the pull request. `initialJS` SHALL NOT be changed by this requirement.

#### Scenario: One route grows past its limit
- **GIVEN** the committed `bundle-budget.json` and a measurement in which `src/ProductsPage.tsx` is one byte above its committed `routes` entry (raw)
- **WHEN** `verdicts` runs
- **THEN** the exit code is 1 and the only message is `routeJS.raw: <limit+1> exceeds budget <limit> bytes (route src/ProductsPage.tsx)`

#### Scenario: A route is exactly at its limit
- **GIVEN** a measurement in which every route equals its committed limit
- **WHEN** `verdicts` runs
- **THEN** the exit code is 0 and there is no routeJS message

#### Scenario: A new page has no entry yet
- **GIVEN** a measured route `src/NewPage.tsx` below the ceiling and without a `routes` entry
- **WHEN** `verdicts` runs
- **THEN** the exit code is 0 and a warning names `src/NewPage.tsx` and the ceiling

#### Scenario: A route above the ceiling without an entry
- **GIVEN** a measured route without an entry whose raw size is above `routeJS.raw`
- **WHEN** `verdicts` runs
- **THEN** the exit code is 1 and the message names the route and the ceiling

#### Scenario: A removed page leaves an entry behind
- **GIVEN** a `routes` entry for `src/GonePage.tsx` and a build without that route
- **WHEN** `verdicts` runs
- **THEN** the exit code is 0 and a warning names `src/GonePage.tsx`

#### Scenario: Invalid entry cannot disable a limit
- **GIVEN** a `routes` entry whose `raw` is `0`, a string, or above the ceiling
- **WHEN** `verdicts` runs
- **THEN** it throws `Invalid budget: routeJS.routes.<key>.raw`

#### Scenario: Budget file is edited upwards
- **GIVEN** a pull request that raises `routeJS.raw` above 405000 or `routeJS.gzip` above 135000
- **WHEN** `npm test` runs `src/bundleGateCli.test.ts`
- **THEN** the pin test fails until the pull request cites a TD id and edits that test

### Requirement: Route modules are loaded on demand
The Admin UI SHALL import every route page module in `admin-ui/src/main.tsx` through `React.lazy` and `import()`, so that the entry chunk contains only the shell (masthead, navigation, access check, route switch, `PageState`, theme control, API client). Route styles that must keep their cascade order MAY stay imported eagerly as CSS. Each route SHALL render inside one `Suspense` boundary whose fallback is the existing `LoadingState`.

#### Scenario: Entry chunk holds no page code
- **GIVEN** a production build with `build.manifest` enabled
- **WHEN** the static imports of the entry chunk are listed from `dist/.vite/manifest.json`
- **THEN** none of `Dashboard`, `StoresPage`, `StoreDetailPage`, `ReadinessPage`, `RegionsPage`, `StoreCreatePage`, `BeaconsPage`, `DiagnosticsPage`, `ProductsPage`, `CategoriesPage`, `SearchIndexPage`, `AccessAssignmentsPage` is in that set and each appears as a dynamic import of the entry

#### Scenario: Deep link to a lazy route
- **GIVEN** an administrator with access to `/admin/next/beacons/`
- **WHEN** the page is opened directly
- **THEN** the loading state "Seite wird geladen …" may show briefly and the beacons heading is rendered afterwards, with one `h1` only

### Requirement: Initial JavaScript budget only goes down
`admin-ui/scripts/bundle-budget.json` SHALL hold `initialJS.raw` of at most 300000 bytes (decision D-14, `docs/engineering/CLOUD-ROUTINE.md` 3d), where `initialJS` is the entry chunk and every file loaded before the first render (static imports of the entry in `dist/.vite/manifest.json`). A change SHALL NOT raise `initialJS.raw` or `initialJS.gzip` above the value in the base branch. A larger value SHALL require a documented team decision.

#### Scenario: Entry chunk grows
- **GIVEN** a change adds eager code so that `initialJS.raw` exceeds the budget
- **WHEN** `npm run check:bundle` runs
- **THEN** it prints `initialJS.raw: <size> exceeds budget <limit> bytes` and exits with code 1

#### Scenario: Budget file is edited upwards
- **GIVEN** a pull request raises `initialJS.raw` or `initialJS.gzip` in `bundle-budget.json`
- **WHEN** it is reviewed
- **THEN** it is rejected unless it references a team decision (TD-id) for that value

### Requirement: Lazy chunks and routes have their own limits
The gate SHALL additionally measure `chunkJS` (the largest single JavaScript file that is not part of the initial set, workers excluded) and `routeJS` (for each page module that is a dynamic import of the entry: initial set plus the page chunk plus the chunks it imports statically, each file once) and fail when a measured value exceeds its limit in `bundle-budget.json`. The log SHALL name the route or chunk that is largest.

#### Scenario: One route grows
- **GIVEN** a page chunk that makes its route's load exceed `routeJS.raw`
- **WHEN** `npm run check:bundle` runs
- **THEN** the output names the route and sizes and the exit code is 1

#### Scenario: Shared lazy chunk
- **GIVEN** two routes import the same lazy chunk
- **WHEN** `routeJS` is computed
- **THEN** the shared chunk is counted once per route and the other route's page chunk is not counted

### Requirement: Total JavaScript and CSS budgets follow decision D-14
`totalJS` (every emitted JavaScript file once, workers and lazy chunks included) and `css` SHALL be budgets of the measured value of the split build plus 25 percent, rounded up to the next 5000 bytes, set by this change. The pull request that merges the last of the seven blocked changes (EP-19, EP-22, EP-23, EP-44, EP-48, EP-52, EP-55) SHALL reset them to the measured value plus 10 percent, rounded up to the next 5000 bytes. Every later raise SHALL be a team decision. A lazy chunk larger than 150000 bytes raw SHALL produce a warning in the gate output (not a failure) and a note in the pull request.

#### Scenario: Split build passes
- **GIVEN** the lazy-route build with `totalJS` 640879 raw and `css` 93831 raw
- **WHEN** `npm run check:bundle` runs with the D-14 budgets
- **THEN** it exits with code 0

#### Scenario: Large lazy chunk
- **GIVEN** a lazy chunk of more than 150000 bytes raw
- **WHEN** `npm run check:bundle` runs
- **THEN** a warning names the file and the exit code is not changed by the warning

### Requirement: Gate logic is unit tested
The pure functions that compute initial set, per-route set, totals and verdicts SHALL live in `admin-ui/scripts/bundle-gate.mjs` and be covered by tests that run with `npm test` using a synthetic manifest and synthetic file sizes, without a build.

#### Scenario: Synthetic manifest
- **GIVEN** a manifest with one entry, two dynamic pages and one shared lazy chunk
- **WHEN** the gate function runs with fixed sizes
- **THEN** initial, route, chunk and total values equal the hand-computed numbers in the test

