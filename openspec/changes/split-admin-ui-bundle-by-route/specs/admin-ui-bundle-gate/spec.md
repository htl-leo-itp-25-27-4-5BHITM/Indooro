## ADDED Requirements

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
