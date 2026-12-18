# data-retention Specification

## Purpose
Defines the automatic purge and anonymisation steps of the backend (error logs, upsell data, catalog import sessions, legacy and per-store layout versions, audit actors, disabled access assignments), their validated configuration, the read-only admin endpoint `GET /api/admin/retention` and the data inventory `docs/privacy/DATA_INVENTORY.md`. Implemented in `backend/indooro_server` (`RetentionPolicy`, `DataRetentionJob`, `RetentionResource`).
## Requirements
### Requirement: Validated retention configuration
The backend SHALL validate every retention property at application start. Each period or count of the steps `error-logs` (days and max rows), `upsell-cache`, `upsell-events`, `upsell-dismissals`, `catalog-import-sessions` and `legacy-layout-versions` MUST be an integer greater than or equal to 1. The opt-in steps `audit-actors` and `disabled-access` MUST be an integer greater than or equal to 0, where 0 means the step is off. An invalid value SHALL stop the start with an error message that names the property and the value. The property names and default values that exist today SHALL NOT change.

#### Scenario: Zero days would delete everything
- **GIVEN** `indooro.retention.upsell-events-days=0`
- **WHEN** the application starts
- **THEN** the start fails and the message contains `indooro.retention.upsell-events-days`

#### Scenario: Defaults are valid
- **GIVEN** no retention property is overridden
- **WHEN** the application starts
- **THEN** it starts, the opt-in steps are off, and the effective values are 1, 180, 30, 30 and 50 for the five `indooro.retention.*` steps and 30 days and 50 000 rows for `error-logs`

#### Scenario: Negative opt-in value
- **GIVEN** `indooro.retention.audit-actor-days=-5`
- **WHEN** the application starts
- **THEN** the start fails and the message contains `indooro.retention.audit-actor-days`

### Requirement: Retention policy registry
The backend SHALL expose all automatic purge and anonymisation steps through one registry. Each entry SHALL carry a stable `id`, the affected table or store, the `kind` (`DAYS`, `COUNT` or `MAX_ROWS`), the effective `value`, the configuration `property` and whether the step is `enabled`. The registry SHALL be the only source for the admin endpoint and for the inventory coverage test.

#### Scenario: All steps are registered
- **GIVEN** the default configuration
- **WHEN** the registry is read
- **THEN** it contains exactly the nine ids `error-logs`, `upsell-cache`, `upsell-events`, `upsell-dismissals`, `catalog-import-sessions`, `legacy-layout-versions`, `layout-versions`, `audit-actors` and `disabled-access`, and `layout-versions`, `audit-actors` and `disabled-access` are not enabled

### Requirement: Retention run status
The backend SHALL record, in memory, the last run of every step: time, number of changed rows and result `OK` or `FAILED`. A step that throws SHALL be recorded as `FAILED`, SHALL NOT stop the other steps, and SHALL NOT change the recorded result of other steps. The record is lost at restart; steps without a run since start SHALL report no last run.

#### Scenario: Failing step is visible
- **GIVEN** the purge of upsell events throws
- **WHEN** `DataRetentionJob.purge` runs
- **THEN** `upsell-events` is recorded as `FAILED`, the other `DataRetentionJob` steps (`upsell-cache`, `upsell-dismissals`, `catalog-import-sessions`, `legacy-layout-versions`) are recorded as `OK`, and the job does not throw

#### Scenario: No run yet
- **GIVEN** the application just started and no job ran
- **WHEN** the status is read
- **THEN** every step has no last run

### Requirement: Admin retention endpoint
The system SHALL expose `GET /api/admin/retention`, restricted to the role `admin`, returning every registry entry with its last run. The endpoint SHALL be read only; no endpoint SHALL change a retention period at runtime. The response SHALL contain no row content of any purged table.

#### Scenario: Admin reads the policy
- **GIVEN** an authenticated user with role `admin`
- **WHEN** the user calls `GET /api/admin/retention`
- **THEN** the response is 200 and lists nine steps with `id`, `label`, `target`, `kind`, `value`, `property`, `enabled` and `lastRun` (null before the first run)

#### Scenario: Non-admin is refused
- **GIVEN** a user with role `store-manager`
- **WHEN** the user calls `GET /api/admin/retention`
- **THEN** the response is 403

#### Scenario: Anonymous is refused
- **GIVEN** no credentials
- **WHEN** a client calls `GET /api/admin/retention`
- **THEN** the response is 401

### Requirement: Opt-in anonymisation of audit actors
When `indooro.retention.audit-actor-days` is greater than 0, the daily job SHALL, for `audit_logs` rows with `created_at` older than that many days and `actor_role` not `SYSTEM`, set `actor_label` to `anonymisiert` and `actor_subject` to NULL. For rows with `entity_type` `USER_ACCESS` it SHALL also set `before_json` and `after_json` to NULL and `summary` to the value of `action`. It SHALL NOT delete rows and SHALL NOT change `id`, `entity_type`, `entity_id`, `action`, `actor_role` or `created_at`. A second run over the same rows SHALL change nothing. With value 0 the step SHALL NOT touch any row.

#### Scenario: Old human audit entry is anonymised
- **GIVEN** `audit-actors` is 365 and an audit row of an admin named `erik` with subject `abc` from 400 days ago
- **WHEN** the job runs
- **THEN** the row has `actor_label` `anonymisiert`, `actor_subject` NULL and the same `actor_role`, `action`, `entity_id` and `created_at`

#### Scenario: User access entry loses personal content
- **GIVEN** an old `USER_ACCESS` audit row whose `after_json` contains an e-mail address
- **WHEN** the job runs
- **THEN** `before_json` and `after_json` are NULL and `summary` equals `action`

#### Scenario: System and recent rows stay
- **GIVEN** an old row with `actor_role` `SYSTEM` and a human row from 10 days ago
- **WHEN** the job runs with 365 days
- **THEN** neither row changes

#### Scenario: Step is off by default
- **GIVEN** `audit-actors` is 0 and old human audit rows exist
- **WHEN** the job runs
- **THEN** no row changes and the step reports 0 changed rows

#### Scenario: Idempotent
- **GIVEN** the job already anonymised a row
- **WHEN** the job runs again
- **THEN** the second run reports 0 changed rows

### Requirement: Opt-in anonymisation of disabled access assignments
When `indooro.retention.disabled-access-days` is greater than 0, the daily job SHALL, for `user_access_assignments` rows with `status` `DISABLED` and `updated_at` older than that many days that are not yet anonymised, set `username` to `anonymisiert`, `email` to NULL and `keycloak_subject` to `anon-` followed by the row id. It SHALL NOT touch `ACTIVE` rows, SHALL NOT delete rows and SHALL NOT change role, scope or status. A second run over the same rows SHALL change nothing.

#### Scenario: Disabled assignment is anonymised
- **GIVEN** `disabled-access` is 90 and a `DISABLED` assignment last updated 120 days ago with e-mail `x@example.org`
- **WHEN** the job runs
- **THEN** the row has `username` `anonymisiert`, `email` NULL, `keycloak_subject` `anon-<id>`, and unchanged `role`, `region_id`, `store_id` and `status`

#### Scenario: Active assignment is never touched
- **GIVEN** an `ACTIVE` assignment not updated for 500 days
- **WHEN** the job runs with 90 days
- **THEN** the row is unchanged

#### Scenario: Listing shows anonymised rows
- **GIVEN** an anonymised assignment
- **WHEN** the list endpoint `GET /api/admin/access-assignments` is called
- **THEN** the row is listed with `username` `anonymisiert` and no e-mail, and the existing behaviour for other rows is unchanged

### Requirement: Data inventory with coverage check
The repository SHALL contain `docs/privacy/DATA_INVENTORY.md` listing every store of data of the system. Each entry SHALL state the store, location, data fields, whether it can hold personal data (`ja`, `nein`, `moeglich`), source, retention mechanism with value or `keine`, deletion path, and owner. Columns for legal basis and legal wording SHALL contain `TEAM-ENTSCHEIDUNG` until the team decides; the document SHALL NOT claim legal compliance. The inventory SHALL contain every table created by a Flyway migration under `backend/indooro_server/src/main/resources/db/migration` and every registry step with its property name. A backend test SHALL fail when one is missing.

#### Scenario: New table without inventory entry
- **GIVEN** a migration creates a table `foo_events` that the inventory does not name
- **WHEN** `DataInventoryCoverageTest` runs
- **THEN** it fails and names `foo_events`

#### Scenario: Registry step without inventory entry
- **GIVEN** a registry step whose property name is not in the inventory
- **WHEN** `DataInventoryCoverageTest` runs
- **THEN** it fails and names the property

#### Scenario: Legal columns are marked
- **GIVEN** the inventory as committed by this change
- **WHEN** the test reads it
- **THEN** every entry has `TEAM-ENTSCHEIDUNG` in the legal columns and the text contains no sentence claiming compliance with a law

### Requirement: Opt-in retention step for layout versions
The backend SHALL register a retention step with id `layout-versions`, target `layout_versions`, kind `COUNT`, property `indooro.retention.layout-versions-per-store` and default value 0, enabled only when the value is greater than 0. The value MUST be an integer greater than or equal to 0; a negative value SHALL stop the start with an error message that names the property and the value. The step SHALL run in `DataRetentionJob.purge` after `legacy-layout-versions`, SHALL be recorded in the run log like the other steps, and SHALL be recorded as `FAILED` when at least one store was skipped. The step `legacy-layout-versions` SHALL keep its id and property and SHALL name the search index, not the table `layout_versions`, as its target.

#### Scenario: Default configuration
- **GIVEN** no layout-version property is set
- **WHEN** the registry is read
- **THEN** it contains the id `layout-versions` with value 0 and `enabled` false, and it contains nine ids in total

#### Scenario: Negative value
- **GIVEN** `indooro.retention.layout-versions-per-store=-1`
- **WHEN** the application starts
- **THEN** the start fails and the message contains `indooro.retention.layout-versions-per-store`

#### Scenario: Step is skipped when off
- **GIVEN** the value is 0
- **WHEN** `DataRetentionJob.purge` runs
- **THEN** the layout version purge is not called and no `layout-versions` run is recorded

#### Scenario: Failure of the step does not stop the others
- **GIVEN** the layout version purge throws
- **WHEN** `DataRetentionJob.purge` runs
- **THEN** `layout-versions` is recorded as `FAILED` and the steps after it still run

#### Scenario: Legacy step names the right target
- **GIVEN** the default configuration
- **WHEN** `GET /api/admin/retention` is called by an admin
- **THEN** the entry `legacy-layout-versions` has a target that does not equal `layout_versions`, and the entry `layout-versions` has target `layout_versions`

