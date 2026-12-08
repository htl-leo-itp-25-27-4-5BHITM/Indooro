## ADDED Requirements

### Requirement: The store list shows the cached readiness stage

The store list response SHALL include for each store an optional `readiness` object with `stage`, `reachedStage`, `status`, `blockingCount`, `warningCount`, `infoCount`, `computedAt`, `stale` and `staleReasons`, taken from the last default-radius readiness evaluation of that store. The list SHALL NOT evaluate readiness itself and SHALL use a number of additional queries that does not depend on the page size. A store without a snapshot SHALL have `readiness` null.

#### Scenario: Stage is shown for an evaluated store
- **GIVEN** a store whose last default-radius readiness report had stage `ROUTABLE`, two blocking and one warning finding
- **WHEN** an authorised user lists stores
- **THEN** that store's entry has `readiness.stage` `ROUTABLE`, `blockingCount` 2, `warningCount` 1 and the evaluation time

#### Scenario: Store without snapshot
- **GIVEN** a store that has never been evaluated
- **WHEN** the list is requested
- **THEN** `readiness` is null and no readiness evaluation or catalogue access takes place

#### Scenario: Constant query cost
- **GIVEN** a list page of 20 stores
- **WHEN** the page is loaded
- **THEN** snapshots and active layout version ids are loaded with one query each for the whole page

### Requirement: A readiness snapshot is marked stale when it may no longer match

A snapshot SHALL be reported with `stale` true and the matching `staleReasons` when it is older than the configured maximum age (`AGE`), when its recorded layout version differs from the store's current ACTIVE version (`LAYOUT_CHANGED`), or when its recorded release flag differs from the store's current one (`RELEASE_CHANGED`).

#### Scenario: Old snapshot
- **GIVEN** a snapshot computed 25 hours ago and a maximum age of 24 hours
- **WHEN** the list is requested
- **THEN** `stale` is true with reason `AGE`

#### Scenario: New active layout
- **GIVEN** a snapshot recorded for layout version A and the store's ACTIVE version is now B
- **WHEN** the list is requested
- **THEN** `stale` is true with reason `LAYOUT_CHANGED`

#### Scenario: Fresh snapshot
- **GIVEN** a snapshot computed one hour ago for the current ACTIVE version and release flag
- **WHEN** the list is requested
- **THEN** `stale` is false and `staleReasons` is empty

### Requirement: Snapshots are recorded by default-radius evaluations only

Every successful readiness evaluation without an explicit radius SHALL record the store's snapshot. An evaluation with an explicit radius, a failed evaluation, and a failing snapshot write SHALL NOT change the previous snapshot and SHALL NOT fail the readiness response.

#### Scenario: Default radius records
- **GIVEN** a store with an old snapshot
- **WHEN** `GET /api/stores/{storeId}/readiness` is called without `radius`
- **THEN** the snapshot is replaced by the new stage, counts, layout version, release flag and time

#### Scenario: Custom radius does not record
- **WHEN** the same call is made with `radius=20`
- **THEN** the snapshot is unchanged

#### Scenario: Snapshot write fails
- **GIVEN** the snapshot write throws an exception
- **WHEN** the readiness report is requested
- **THEN** the report is returned with status 200 and the failure is logged

### Requirement: The store list filters by cached readiness

`GET /api/stores` SHALL accept `readinessStage` (`NONE`, `DATA_COMPLETE`, `ROUTABLE`, `COVERAGE_PLANNED`, `FIELD_VERIFIED`, `RELEASED`, `UNKNOWN`) and `readinessBlocking` (boolean). The filters SHALL apply to the cached values, SHALL be combined with the existing filters and the caller's role scope by AND, and an unknown `readinessStage` SHALL be answered with 400.

#### Scenario: Filter by stage
- **GIVEN** three stores with stages `ROUTABLE`, `ROUTABLE` and `DATA_COMPLETE`
- **WHEN** the list is requested with `readinessStage=ROUTABLE`
- **THEN** exactly the two `ROUTABLE` stores are returned and `totalElements` is 2

#### Scenario: Filter for stores never evaluated
- **WHEN** the list is requested with `readinessStage=UNKNOWN`
- **THEN** only stores without snapshot are returned

#### Scenario: Blocking filter
- **GIVEN** one store with `blockingCount` 0 and one with 3
- **WHEN** the list is requested with `readinessBlocking=true`
- **THEN** only the second store is returned

#### Scenario: Scope is not widened
- **GIVEN** a `store-manager` of store A and a `ROUTABLE` store B
- **WHEN** the manager lists with `readinessStage=ROUTABLE`
- **THEN** store B is not in the result

#### Scenario: Invalid stage
- **WHEN** the list is requested with `readinessStage=FOO`
- **THEN** the answer is 400

### Requirement: Readiness can be refreshed for a bounded set of stores

`POST /api/stores/readiness-overview/refresh` SHALL accept 1 to 10 distinct store ids and, for each, evaluate readiness with the default radius (recording the snapshot) unless the store's snapshot is younger than five minutes. The response SHALL report one result per id: `refreshed`, `skipped`, `forbidden`, `not_found` or `failed`. A store outside the caller's scope SHALL yield `forbidden` without evaluation. One failing store SHALL NOT stop the others.

#### Scenario: Refresh within scope
- **GIVEN** a region-manager and two stores of their region with stale snapshots
- **WHEN** both ids are posted
- **THEN** both results are `refreshed` and both snapshots carry the new time

#### Scenario: Fresh snapshot is skipped
- **GIVEN** a snapshot computed two minutes ago
- **WHEN** its store id is posted
- **THEN** the result is `skipped` and no evaluation runs

#### Scenario: Store outside scope
- **GIVEN** a store-manager of store A
- **WHEN** the ids of store A and store B are posted
- **THEN** store A is `refreshed` and store B is `forbidden`

#### Scenario: Catalogue unavailable
- **GIVEN** the product catalogue is unreachable
- **WHEN** two ids are posted
- **THEN** both results are `failed` and the response status is 200

#### Scenario: Too many ids
- **WHEN** 11 ids or an empty list are posted
- **THEN** the answer is 400

### Requirement: The admin store list shows and filters readiness

The admin UI store list SHALL show a column with the backend's stage label, the blocking and warning counts and the age of the snapshot, mark stale snapshots as "veraltet" and missing ones as "nicht berechnet", offer a stage filter and a blocking filter kept in the URL, and a button that refreshes the stores of the current page. The UI SHALL NOT derive a stage itself.

#### Scenario: Column content
- **GIVEN** a store with stage `ROUTABLE`, 0 blocking, 2 warnings, computed 3 hours ago, not stale
- **WHEN** the list page renders
- **THEN** the row shows "Routenfähig", "0 blockierend, 2 Warnungen" and "Stand vor 3 Std." without the stale marker

#### Scenario: Never evaluated
- **GIVEN** a store with `readiness` null
- **WHEN** the list page renders
- **THEN** the row shows "nicht berechnet"

#### Scenario: Filter kept in URL
- **GIVEN** the URL query `?stage=ROUTABLE&blocking=1`
- **WHEN** the page loads
- **THEN** the API request contains `readinessStage=ROUTABLE&readinessBlocking=true` and the filter controls show the same values

#### Scenario: Refresh button
- **GIVEN** a page of 20 stores
- **WHEN** the operator presses "Bereitschaft aktualisieren"
- **THEN** one request with the first 10 ids is sent, the button is disabled meanwhile, a result line with the counts is shown and the list reloads
