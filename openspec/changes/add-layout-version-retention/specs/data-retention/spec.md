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
