## ADDED Requirements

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

## MODIFIED Requirements

### Requirement: Retention policy registry
The backend SHALL expose all automatic purge and anonymisation steps through one registry. Each entry SHALL carry a stable `id`, the affected table or store, the `kind` (`DAYS`, `COUNT` or `MAX_ROWS`), the effective `value`, the configuration `property` and whether the step is `enabled`. The registry SHALL be the only source for the admin endpoint and for the inventory coverage test.

#### Scenario: All steps are registered
- **GIVEN** the default configuration
- **WHEN** the registry is read
- **THEN** it contains exactly the nine ids `error-logs`, `upsell-cache`, `upsell-events`, `upsell-dismissals`, `catalog-import-sessions`, `legacy-layout-versions`, `layout-versions`, `audit-actors` and `disabled-access`, and `layout-versions`, `audit-actors` and `disabled-access` are not enabled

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
