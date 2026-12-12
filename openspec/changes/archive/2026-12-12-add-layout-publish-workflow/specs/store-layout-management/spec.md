## ADDED Requirements

### Requirement: Every layout publication is recorded
The system SHALL append one publication record for each activation of a store layout version that changes which version is ACTIVE, whether it happens through `POST /api/stores/{storeId}/layout/versions/{layoutId}/activate` or through a save with an effective activation. A record SHALL contain the store, the activated version id and number, the replaced ACTIVE version id and number (null when there was none), the kind `PUBLISH` or `ROLLBACK`, an optional note of at most 500 characters, the acting role and label and the time. The kind SHALL be `ROLLBACK` when the activated version had status ARCHIVED before the call and `PUBLISH` otherwise. Records SHALL NOT be updated or deleted by the application. The record SHALL be written in the same transaction as the status change.

#### Scenario: First publish of a draft
- **GIVEN** a store with ACTIVE version 3 and DRAFT version 4
- **WHEN** an authorised admin activates version 4 with the note "Regal 7 verschoben"
- **THEN** version 4 is ACTIVE, version 3 is ARCHIVED, and one record exists with kind `PUBLISH`, version 4, replaced version 3, the note and the actor

#### Scenario: Rollback
- **GIVEN** ACTIVE version 4 and ARCHIVED version 3
- **WHEN** an authorised admin activates version 3
- **THEN** one record exists with kind `ROLLBACK`, version 3, replaced version 4

#### Scenario: Save with activation is recorded
- **WHEN** a layout is saved with `activate` true over an ACTIVE version 2
- **THEN** a record of kind `PUBLISH` exists for the new version with replaced version 2 and the change note as note

#### Scenario: Failed activation writes nothing
- **GIVEN** a draft that fails the activation validation
- **WHEN** it is activated
- **THEN** the request answers 400, no record is written and the ACTIVE version is unchanged

### Requirement: Publishing can require that the live version is still the one the editor saw
The activate operation SHALL accept an optional request body with `expectedActiveLayoutId` and `note`. When `expectedActiveLayoutId` is present and differs from the id of the store's current ACTIVE version, or the store has no ACTIVE version, the system SHALL answer HTTP 409 with an error text starting `PUBLISH_BASE_CONFLICT:` and SHALL NOT change any version or write any record. When the body or the field is absent the system SHALL not perform this check. A `note` longer than 500 characters SHALL be rejected with HTTP 400.

#### Scenario: Stale editor
- **GIVEN** an editor loaded when version 3 was ACTIVE, and another admin has since published version 4
- **WHEN** the first editor activates its draft with `expectedActiveLayoutId` of version 3
- **THEN** the answer is 409 `PUBLISH_BASE_CONFLICT`, version 4 stays ACTIVE and no record is written

#### Scenario: Matching precondition
- **WHEN** the activate call carries the id of the current ACTIVE version
- **THEN** the activation succeeds

#### Scenario: Legacy call without body
- **WHEN** a client activates a version with no request body
- **THEN** the activation behaves as before this change

#### Scenario: Note too long
- **WHEN** the note has 501 characters
- **THEN** the answer is 400 and nothing is written

### Requirement: Activating the active version changes nothing
Activating a version that is already ACTIVE SHALL answer HTTP 200 with that version, SHALL NOT change `activatedAt`, SHALL NOT write a publication record or an audit entry, and SHALL NOT evaluate `expectedActiveLayoutId`. The mobile layout ETag of the store SHALL remain unchanged by such a call.

#### Scenario: Double click
- **GIVEN** version 4 is ACTIVE since 10:00
- **WHEN** an authorised admin activates version 4 again
- **THEN** the answer is 200, `activatedAt` is still 10:00, the number of publication records is unchanged, and `GET /api/mobile/stores/{storeId}/layout/current` returns the same ETag as before

### Requirement: The publication history can be listed
`GET /api/stores/{storeId}/layout/publications` SHALL return the publication records of the store, newest first, limited by the optional `limit` parameter (default 50, at most 200, values below 1 treated as 1), for the roles `admin`, `region-manager` and `store-manager` with access to the store. It SHALL answer 403 outside the caller's store scope and 404 for an unknown store. A store without records SHALL get an empty list.

#### Scenario: Newest first with limit
- **GIVEN** three records
- **WHEN** the list is requested with `limit=2`
- **THEN** the two newest records are returned, newest first

#### Scenario: Other store
- **WHEN** a store manager requests the publications of a store outside their assignment
- **THEN** the answer is 403 and the repository is not read

### Requirement: The mobile layout reflects only the active version
The mobile layout read for a store SHALL be derived from the ACTIVE version only. Saving a draft, restoring a version as draft or listing versions SHALL NOT change the mobile layout response or its ETag.

#### Scenario: Draft save does not leak
- **GIVEN** an ACTIVE version and the mobile layout response with its ETag
- **WHEN** a DRAFT version is saved for the same store
- **THEN** the mobile layout response and ETag are identical to before

### Requirement: The editor shows the publication history and sends the publish precondition
The admin editor route SHALL send `expectedActiveLayoutId` (the id of the ACTIVE version it loaded, omitted when the store has none) and the optional note when it publishes or reactivates a version, SHALL show a German message asking for a reload when the answer is `PUBLISH_BASE_CONFLICT` while keeping unsaved editor content, and SHALL list the publication history with time, version, kind (Veröffentlicht or Zurückgerollt), actor, replaced version and note. The note input SHALL have a visible label.

#### Scenario: Conflict message
- **GIVEN** the publish call answers 409 `PUBLISH_BASE_CONFLICT`
- **WHEN** the user publishes
- **THEN** the page shows the reload hint and the editor content is unchanged

#### Scenario: History panel
- **GIVEN** two records
- **WHEN** the editor route loads
- **THEN** the panel "Veröffentlichungen" shows two rows, newest first, each with kind label and actor
