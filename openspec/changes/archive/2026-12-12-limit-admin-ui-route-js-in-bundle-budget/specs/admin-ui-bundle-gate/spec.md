## ADDED Requirements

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
