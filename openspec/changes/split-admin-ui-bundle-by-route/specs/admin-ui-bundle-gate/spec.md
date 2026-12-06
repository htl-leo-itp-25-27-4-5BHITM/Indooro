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
`admin-ui/scripts/bundle-budget.json` SHALL hold `initialJS` limits that are the measured value of the entry chunk and its static imports plus a stated margin of at most 5 percent, and a change SHALL NOT raise `initialJS` above the value in the base branch. A larger value SHALL require a documented team decision.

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

### Requirement: Total JavaScript rule is a team decision
Until the team decides the rule recorded as TD-17, `totalJS` SHALL keep its current definition (every emitted JavaScript file once, workers and lazy chunks included) and its current limits 635000 raw / 202000 gzip, and the gate script SHALL NOT be changed to weaken it. The decided rule, with its numbers and the measurement they come from, SHALL be written into `design.md` of this change (section "Decision TD-17") and into `docs/ui-quality-gates.md` in the same pull request that changes `bundle-budget.json`.

#### Scenario: Decision not yet taken
- **GIVEN** TD-17 has no recorded answer
- **WHEN** an implementer finishes the lazy-route work
- **THEN** `totalJS` is unchanged in `bundle-budget.json`, the gate fails on `totalJS` (measured 640876 raw / 216170 gzip on 2026-12-06), and the pull request stays draft with the task `(Mensch: Gate-Definition entscheiden)` open

#### Scenario: Decision recorded
- **GIVEN** the team chose one alternative of `design.md` and wrote it under "Decision TD-17"
- **WHEN** the gate and `bundle-budget.json` are changed
- **THEN** each new limit is listed in `design.md` with its measurement command and date, and `initialJS` is not above the value of the tightening requirement

### Requirement: Gate logic is unit tested
The pure functions that compute initial set, per-route set, totals and verdicts SHALL live in `admin-ui/scripts/bundle-gate.mjs` and be covered by tests that run with `npm test` using a synthetic manifest and synthetic file sizes, without a build.

#### Scenario: Synthetic manifest
- **GIVEN** a manifest with one entry, two dynamic pages and one shared lazy chunk
- **WHEN** the gate function runs with fixed sizes
- **THEN** initial, route, chunk and total values equal the hand-computed numbers in the test
