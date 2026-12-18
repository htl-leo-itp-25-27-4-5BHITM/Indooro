## ADDED Requirements

### Requirement: Layout version history is bounded per store when retention is configured
When `indooro.retention.layout-versions-per-store` is an integer N greater than 0, the daily retention job SHALL delete, for every store, the layout versions that lie outside the newest N versions of that store (ordered by `version_no`), with these exceptions that SHALL never be deleted: the version with status ACTIVE, and every version referenced by a row of `layout_publications`. Versions of other stores SHALL NOT be affected. With the value 0 (default) the job SHALL NOT delete any layout version. The purge of one store SHALL run in its own transaction under the store lock that save, restore and publish use. No HTTP endpoint SHALL delete a layout version. Version numbers SHALL NOT be reused after a purge.

#### Scenario: Old unpublished versions are deleted
- **GIVEN** a store with versions 1 to 12, version 12 ACTIVE, none published through `layout_publications` except 12, and N = 5
- **WHEN** the retention job runs
- **THEN** versions 8 to 12 remain and versions 1 to 7 are deleted

#### Scenario: Active version outside the newest N is kept
- **GIVEN** a store with versions 1 to 10, version 2 ACTIVE (rolled back), and N = 3
- **WHEN** the retention job runs
- **THEN** versions 2, 8, 9 and 10 remain

#### Scenario: Published version is kept
- **GIVEN** a store with versions 1 to 10, a `layout_publications` row for version 3, version 10 ACTIVE and N = 2
- **WHEN** the retention job runs
- **THEN** versions 3, 9 and 10 remain and the publication row still references version 3

#### Scenario: Fresh restore copy is kept
- **GIVEN** a store with versions 1 to 10, version 10 a DRAFT created by restoring version 1, version 9 ACTIVE and N = 2
- **WHEN** the retention job runs
- **THEN** versions 9 and 10 remain and version 1 is deleted

#### Scenario: Off by default
- **GIVEN** no value configured and a store with 100 versions
- **WHEN** the retention job runs
- **THEN** all 100 versions remain

#### Scenario: Other stores are not touched
- **GIVEN** store A with 12 versions and store B with 3 versions and N = 5
- **WHEN** the retention job runs
- **THEN** store A keeps its newest 5 (plus protected ones) and store B keeps all 3

#### Scenario: Next version number after a purge
- **GIVEN** a purge removed versions 1 to 7 of a store whose newest version is 12
- **WHEN** an admin saves a new version
- **THEN** the new version has number 13

#### Scenario: Purged version is not found
- **GIVEN** version 3 of a store was purged
- **WHEN** a client calls `GET /api/stores/{storeId}/layout/versions/{layoutId}` with its id
- **THEN** the response is 404

#### Scenario: Locked store is skipped
- **GIVEN** the store lock of store A cannot be taken in time and store B has surplus versions
- **WHEN** the retention job runs
- **THEN** store B is purged, store A keeps all rows, and the step is recorded as `FAILED`

#### Scenario: Second run changes nothing
- **GIVEN** the job just purged a store
- **WHEN** it runs again without new saves
- **THEN** the step reports 0 changed rows
