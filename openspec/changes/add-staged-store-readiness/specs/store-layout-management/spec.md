## ADDED Requirements

### Requirement: Readiness findings can have the severity INFO
The readiness report SHALL support the severity `INFO` in addition to `BLOCKING` and `WARNING`, SHALL order findings BLOCKING, then WARNING, then INFO, and SHALL report `infoCount`. INFO findings SHALL NOT change `status`, `blockingCount` or `warningCount`: the status SHALL be RED when any BLOCKING finding exists, YELLOW when only WARNING findings exist among the others, GREEN otherwise. The 20 existing codes SHALL keep their codes and severities.

#### Scenario: Only INFO findings
- **GIVEN** a store with no BLOCKING and no WARNING finding and one INFO finding
- **WHEN** the report is evaluated
- **THEN** the status is GREEN, `infoCount` is 1 and the finding is listed last

#### Scenario: Existing store unchanged
- **GIVEN** a store whose report had 2 blocking and 3 warning findings before this change
- **WHEN** the report is evaluated again
- **THEN** the same 5 findings with the same codes and severities are present

### Requirement: Readiness computes a stage from exact code sets and evidence
The readiness report SHALL contain `reachedStage` (`NONE`, `DATA_COMPLETE`, `ROUTABLE`, `COVERAGE_PLANNED`, `FIELD_VERIFIED`), `stage` (the same value, or `RELEASED` when the store is released and `reachedStage` is at least `ROUTABLE`), `releasedBelowRoutable` and `stages[]` with `stage`, `satisfied` and `missing`. `DATA_COMPLETE` SHALL be satisfied when an ACTIVE layout exists, no finding of the data set is BLOCKING (`NO_ACTIVE_LAYOUT`, `ENTRANCE_COUNT`, `NO_SHELVES`, `NO_STORE_PRODUCTS`, `NO_BEACONS`, `PRODUCT_NO_SHELF`, `TARGET_SHELF_WITHOUT_LABEL`, `BEACON_UUID_ALL_ZERO`, `BEACON_MAJOR_MINOR_MISSING`, `BEACON_IDENTITY_DUPLICATE`, `BEACON_IDENTITY_MISMATCH`, `LAYOUT_BEACON_NOT_REGISTERED`, and `BEACON_REFERENCE_INVALID` where that code exists) and `PRODUCT_LIMIT_REACHED` is absent. `ROUTABLE` SHALL additionally require `reachability.computed` true and no BLOCKING `SHELF_UNREACHABLE`, `WALKABLE_DISCONNECTED` or `ENTRANCE_NOT_CONNECTED`. `COVERAGE_PLANNED` SHALL additionally require a valid `COVERAGE_PLAN` evidence record, and `FIELD_VERIFIED` a valid `FIELD_VERIFICATION` evidence record with origin `measured`, a receiver model, and a passing accuracy assessment or an audited manual confirmation while thresholds are pending. Stages SHALL be linear: a stage SHALL NOT be satisfied while a lower one is not. WARNING findings SHALL NOT prevent a stage. `missing` SHALL list the BLOCKING codes or the evidence kind that prevent the stage.

#### Scenario: Data complete but not routable
- **GIVEN** a store with no data-set blocking finding and a BLOCKING `SHELF_UNREACHABLE`
- **WHEN** the report is evaluated
- **THEN** `reachedStage` is `DATA_COMPLETE` and the `ROUTABLE` entry lists `SHELF_UNREACHABLE` as missing

#### Scenario: Warnings do not block a stage
- **GIVEN** a routable store with `LOW_BEACON_COVERAGE` and `AISLE_TOO_NARROW` warnings
- **WHEN** the report is evaluated
- **THEN** `reachedStage` is `ROUTABLE`

#### Scenario: Reachability not computed
- **GIVEN** a store with a 1001 × 1000 grid (`reachability.computed` false)
- **WHEN** the report is evaluated
- **THEN** `reachedStage` is `DATA_COMPLETE` at most

#### Scenario: Truncated product scan
- **GIVEN** a report with `PRODUCT_LIMIT_REACHED`
- **WHEN** the stage is computed
- **THEN** `DATA_COMPLETE` is not satisfied

#### Scenario: Released store
- **GIVEN** a released store with `reachedStage` `ROUTABLE`
- **WHEN** the report is evaluated
- **THEN** `stage` is `RELEASED` and `reachedStage` is `ROUTABLE`

### Requirement: Readiness evidence is stored, attributed and bound to the layout geometry
`POST /api/stores/{storeId}/readiness/evidence` SHALL create an evidence record from `kind` (`COVERAGE_PLAN` or `FIELD_VERIFICATION`), `origin` (`planner_rule`, `simulated` or `measured`), `layoutVersionId`, `summary` (at most 500 characters) and `payload` (JSON object of at most 256 KiB) for roles `admin`, `region-manager` and `store-manager` within their store scope (HTTP 403 outside it). The server SHALL compute the payload SHA-256, SHALL require `layoutVersionId` to be the store's ACTIVE version (HTTP 409 `EVIDENCE_LAYOUT_NOT_ACTIVE` otherwise), SHALL compute and store the geometry fingerprint of that version, SHALL store the actor, SHALL return the existing record for an identical kind and payload hash, and SHALL write an audit entry. A record SHALL be valid only while its fingerprint equals the fingerprint of the store's ACTIVE version and it is not revoked; `GET` on the same path SHALL list records with `valid` and `staleReason` (`LAYOUT_CHANGED`, `POSITIONING_CONFIGURATION_CHANGED` or `REVOKED`). `PATCH /api/stores/{storeId}/readiness/evidence/{id}/revoke` SHALL be admin-only, SHALL require a reason of at least 10 characters and SHALL audit. The fingerprint SHALL be the SHA-256 of the sorted lines `type|x|y|width|height|rotation` for elements and `type|x|y|identity` for beacons with numbers rounded to three decimals; labels, categories, product positions, colours and element ids SHALL NOT be part of it. For `FIELD_VERIFICATION`, the server SHALL also include resolved beacon identity and position, measured power (`measuredPowerDbm`), TX power, advertising interval and the active positioning-profile revision for the stated receiver model (including an explicit defaults revision if no profile is active). It SHALL verify that the evidence describes that configuration at attachment and SHALL mark it stale when the registry settings or profile revision change.

#### Scenario: Label edit keeps evidence valid
- **GIVEN** a valid evidence record for the active version and a new activated version that differs only in shelf labels
- **WHEN** the evidence list is read
- **THEN** the record is still `valid`

#### Scenario: Moving a beacon invalidates
- **GIVEN** the same record and a new activated version in which one beacon moved by 0.5 m
- **WHEN** the evidence list is read
- **THEN** the record is not valid with `staleReason` `LAYOUT_CHANGED` and the stage falls back

#### Scenario: Evidence for a draft
- **WHEN** a client attaches evidence with the id of a DRAFT version
- **THEN** the response is HTTP 409 `EVIDENCE_LAYOUT_NOT_ACTIVE`

#### Scenario: Duplicate upload
- **WHEN** the identical payload is posted twice
- **THEN** one record exists and the second response returns it with HTTP 200

### Requirement: Coverage planning evidence is labelled as a model forecast
A `COVERAGE_PLAN` record SHALL have origin `planner_rule` or `simulated` (HTTP 400 for `measured`), SHALL contain `schema`, `tool.name`, `tool.version` and `method` in its payload (HTTP 400 otherwise), and every report and page that shows it SHALL show the label "Modellprognose, keine Messung". It SHALL satisfy only the stage `COVERAGE_PLANNED`.

#### Scenario: Simulated plan attached
- **GIVEN** a routable store
- **WHEN** an admin attaches a `COVERAGE_PLAN` record with origin `simulated`
- **THEN** `reachedStage` becomes `COVERAGE_PLANNED` and the record carries the label

#### Scenario: Missing tool
- **WHEN** the payload has no `tool.version`
- **THEN** the response is HTTP 400 and nothing is stored

### Requirement: Field verification requires measured recording evidence and never simulated data
A `FIELD_VERIFICATION` record SHALL be accepted only when `origin` is `measured`, `payload.recording.origin` is `measured`, `payload.recording.format` is `indooro-recording/3`, `payload.recording.sha256` is 64 hexadecimal characters, `payload.recording.sessionId`, `payload.truth.kind` (`marker`, `continuous` or `anchor`), `payload.report.schema`, `payload.operator` and `payload.device.model` are present. The server SHALL answer HTTP 422 `EVIDENCE_ORIGIN_NOT_MEASURED` and store nothing when `origin` or `payload.recording.origin` is `simulated` or `external`, when `payload.recording.source` contains a `simulator` entry. The recording file name SHALL NOT influence acceptance or origin (origin comes only from the session line, `recording/README.md`). The stage computation SHALL ignore any `FIELD_VERIFICATION` record whose stored origin or recording origin is not `measured`, even if it was inserted by other means. `FIELD_VERIFIED` SHALL NOT be reachable through any combination of `COVERAGE_PLAN` records, simulated records or external datasets. The report SHALL include held-out accuracy metrics (P50 and P90 metres, correct-aisle and wrong-aisle shares, and failure rate), and a pass/fail against the team-approved, versioned criterion. The server SHALL use the stated metrics to apply that criterion. Until the team sets thresholds, the criterion SHALL be pending and the stage SHALL require explicit manual confirmation with a reason from an authorised user in an audit entry. A failed configured criterion SHALL leave the stage unsatisfied.

#### Scenario: Simulated recording
- **GIVEN** a payload with `recording.origin` `simulated`
- **WHEN** it is posted as `FIELD_VERIFICATION` with origin `measured`
- **THEN** the response is HTTP 422 `EVIDENCE_ORIGIN_NOT_MEASURED` and the stage is unchanged

#### Scenario: File name does not decide
- **GIVEN** a payload whose `recording.fileName` is `rehearsal-2026-12-01.jsonl`, with `recording.origin` `simulated`
- **WHEN** it is posted as `FIELD_VERIFICATION` with origin `measured`
- **THEN** the response is HTTP 422 `EVIDENCE_ORIGIN_NOT_MEASURED` because of the origin, and a `measured` `/3` payload with the same file name is not rejected for its name

#### Scenario: Measured record
- **GIVEN** a store at `COVERAGE_PLANNED` and a complete measured record for the active version
- **WHEN** the report is evaluated
- **THEN** `reachedStage` is `FIELD_VERIFIED` if the report passes the configured criterion, or after audited manual confirmation while thresholds are pending, and the page shows the actor and date of the attestation

#### Scenario: Tampered row
- **GIVEN** a stored `FIELD_VERIFICATION` row whose `payload.recording.origin` is `simulated`
- **WHEN** the stage is computed
- **THEN** it is ignored and `FIELD_VERIFIED` is not reached

#### Scenario: Radio settings or profile change
- **GIVEN** valid field evidence for a receiver and its active configuration
- **WHEN** registry measured power, TX power or advertising interval changes, or a new profile revision is activated for that receiver
- **THEN** the record is stale with `POSITIONING_CONFIGURATION_CHANGED` and cannot satisfy `FIELD_VERIFIED`

#### Scenario: Thresholds are pending
- **GIVEN** measured evidence with receiver model and held-out accuracy metrics but no approved thresholds
- **WHEN** the server computes readiness before manual confirmation
- **THEN** the stage remains below `FIELD_VERIFIED`

### Requirement: Readiness reports newer drafts and concurrent drafts
The readiness report SHALL contain an INFO finding `DRAFT_NEWER_THAN_ACTIVE` when a DRAFT with a higher version number than the ACTIVE version exists, naming the version number, author label and time, and a WARNING finding `CONCURRENT_DRAFTS` when such drafts exist from at least two distinct author labels. It SHALL contain INFO findings `COVERAGE_EVIDENCE_MISSING` or `COVERAGE_EVIDENCE_STALE` when `ROUTABLE` is satisfied and no valid `COVERAGE_PLAN` exists, and `FIELD_EVIDENCE_MISSING` or `FIELD_EVIDENCE_STALE` when `COVERAGE_PLANNED` is satisfied and no valid `FIELD_VERIFICATION` exists; it SHALL NOT contain them for stores below the corresponding stage.

#### Scenario: Newer draft
- **GIVEN** an ACTIVE version 3 and a DRAFT version 4
- **WHEN** the report is evaluated
- **THEN** it contains INFO `DRAFT_NEWER_THAN_ACTIVE` for version 4 and the report still describes version 3

#### Scenario: Two authors
- **GIVEN** drafts 4 and 5 by different authors
- **WHEN** the report is evaluated
- **THEN** it contains WARNING `CONCURRENT_DRAFTS`

### Requirement: Layout saves detect concurrent edits with a base version
`LayoutSaveRequest` SHALL accept an optional `baseVersionId`. When present, the server SHALL determine the editable version (the newest DRAFT with a higher version number than the ACTIVE one, else the ACTIVE one) and, when its id differs from `baseVersionId`, SHALL answer HTTP 409 with a message that starts with `LAYOUT_BASE_CONFLICT` and names the editable version number, its author and time, without writing anything, for drafts and for activation. When absent, behaviour SHALL be unchanged. The editor SHALL send the id of the version it loaded or last saved, SHALL show a dialog on 409 that offers reloading or saving its content as a new draft without `baseVersionId`, and SHALL keep unsaved changes until the user decides.

#### Scenario: Second editor loses the race
- **GIVEN** two editors loaded ACTIVE version 3
- **WHEN** both save a draft with `baseVersionId` of version 3, one after the other
- **THEN** the first creates version 4 and the second receives HTTP 409 `LAYOUT_BASE_CONFLICT`

#### Scenario: Own consecutive saves
- **GIVEN** an editor that saved draft version 4 and received its id
- **WHEN** it saves again with that id as `baseVersionId`
- **THEN** version 5 is created

#### Scenario: Rollback elsewhere
- **GIVEN** the ACTIVE version 3 re-activated by an admin while version 5 exists as ARCHIVED and no newer draft
- **WHEN** an editor that loaded version 3 saves with its id
- **THEN** the save succeeds

#### Scenario: Legacy client
- **WHEN** a client saves without `baseVersionId`
- **THEN** no conflict check runs
