## ADDED Requirements

### Requirement: Releasing a store below the routable stage needs an audited override
`PATCH /api/stores/{storeId}/release` SHALL accept an optional JSON body with `overrideReason` (10 to 500 characters). When the store's `reachedStage` is below `ROUTABLE`, or the readiness report cannot be computed (for example the product catalogue is unreachable), the call SHALL answer HTTP 409 with a message starting `RELEASE_BELOW_ROUTABLE`, carrying `code` and the current `stage`, and SHALL NOT change the store, unless a valid `overrideReason` is sent; with it the store SHALL be released and the audit entry `STORE`/`RELEASE` SHALL contain the reason, `reachedStage` and the blocking codes. At or above `ROUTABLE` a given `overrideReason` SHALL be ignored. The release SHALL NOT require `COVERAGE_PLANNED` or `FIELD_VERIFIED`. Role, idempotency, the 409 for archived stores and `withdraw` SHALL stay as defined by the store release gate. Stores released before this change SHALL stay released. This requirement supersedes the sentence "The release SHALL NOT depend on the readiness verdict" of the release gate for stages below `ROUTABLE`.

#### Scenario: Release without reason below routable
- **GIVEN** an unreleased store with a blocking `SHELF_UNREACHABLE`
- **WHEN** an admin calls release without a body
- **THEN** the response is HTTP 409 `RELEASE_BELOW_ROUTABLE` with the stage `DATA_COMPLETE` and the store stays unreleased

#### Scenario: Release with reason
- **WHEN** the admin repeats the call with `overrideReason` "Pilot mit Betreiber abgestimmt, Regal 520/1 wird verlegt"
- **THEN** the store is released and the audit entry contains the reason, the stage and the code `SHELF_UNREACHABLE`

#### Scenario: Routable store
- **GIVEN** a store at `ROUTABLE`
- **WHEN** an admin calls release without a body
- **THEN** it is released without an override

#### Scenario: Readiness unavailable
- **GIVEN** the product catalogue is unreachable
- **WHEN** an admin calls release without a reason
- **THEN** the response is HTTP 409 `RELEASE_BELOW_ROUTABLE` and the audit log is unchanged

#### Scenario: Other roles
- **WHEN** a store manager calls release
- **THEN** the response is HTTP 403

### Requirement: Store pages show the readiness stage
The readiness page SHALL show the five stages as a ladder with satisfied state, missing codes or evidence kind per stage, the evidence records with origin, actor, date, validity and stale or revoked reason, and an INFO group. Evidence of kind `COVERAGE_PLAN` SHALL carry the label "Modellprognose, keine Messung" and SHALL NOT be labelled as measurement; the label "Feldmessung" SHALL appear only for a valid `FIELD_VERIFICATION` record with origin `measured`. The store detail page and the setup section SHALL show the current stage as a badge; the seven setup steps and their order SHALL NOT change. The release action SHALL show the stage; below `ROUTABLE` it SHALL list the blocking codes and SHALL require the reason before it calls the API.

#### Scenario: Simulated evidence on the page
- **GIVEN** a store with a valid `COVERAGE_PLAN` record and no field record
- **WHEN** the readiness page renders
- **THEN** the ladder shows `COVERAGE_PLANNED` satisfied with the label "Modellprognose, keine Messung" and `FIELD_VERIFIED` open

#### Scenario: Release dialog
- **GIVEN** a store below `ROUTABLE`
- **WHEN** an admin chooses "Für Kunden freigeben"
- **THEN** a dialog lists the blocking codes, requires a reason of at least 10 characters and the button stays disabled until it is entered

#### Scenario: Conflict dialog in the editor
- **GIVEN** a save answered with `LAYOUT_BASE_CONFLICT`
- **WHEN** the editor handles it
- **THEN** it shows who saved and when, offers "Neu laden" and "Als neuen Entwurf speichern", and keeps the unsaved changes until a choice is made
