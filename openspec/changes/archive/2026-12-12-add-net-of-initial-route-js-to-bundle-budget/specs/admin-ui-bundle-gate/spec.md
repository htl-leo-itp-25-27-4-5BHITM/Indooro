## ADDED Requirements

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
