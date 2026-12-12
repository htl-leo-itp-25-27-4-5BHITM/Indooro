## ADDED Requirements

### Requirement: Layout version history shows author, note and size
`GET /api/stores/{storeId}/layout/versions` SHALL return, for every version of the store ordered by version number descending, the existing summary fields and additionally `changeNote`, `createdByLabel`, `createdByRole` and `elementCount` (the number of entries in `layout.elements`, 0 when absent). The added fields SHALL be nullable in the contract and clients that ignore them SHALL keep working. The endpoint SHALL keep requiring a role of `admin`, `region-manager` or `store-manager` with access to the store.

#### Scenario: Summary carries author and note
- **GIVEN** a store with a DRAFT version 3 saved by "Max Muster" with change note "Regal 4 verschoben" and 12 elements
- **WHEN** an authorised admin requests the version list
- **THEN** the entry for version 3 contains `createdByLabel` "Max Muster", `changeNote` "Regal 4 verschoben" and `elementCount` 12

#### Scenario: Version without note
- **GIVEN** a version whose `changeNote` is null
- **WHEN** the list is requested
- **THEN** the entry has `changeNote` null and the request succeeds

### Requirement: A layout version can be restored as a new draft
`POST /api/stores/{storeId}/layout/versions/{layoutId}/restore` SHALL create a new version of the same store with status DRAFT, the next free version number, the layout document and layout name copied from the named version, and a change note that starts with `Wiederhergestellt aus Version N` (N is the source version number) followed by `: ` and the optional request `changeNote` when one is given. The request body is optional; `changeNote` SHALL be at most 1500 characters (HTTP 400 otherwise). The operation SHALL NOT modify any existing version, SHALL NOT change which version is ACTIVE, SHALL be allowed for DRAFT, ACTIVE and ARCHIVED sources, SHALL record the acting role and label, and SHALL write an audit entry for entity `LAYOUT` with action `RESTORE`. It SHALL answer HTTP 201 with the new version as `StoreLayoutResponse` and a `Location` header. It SHALL answer HTTP 404 when the version does not exist in that store, HTTP 403 outside the caller's store scope or role, and HTTP 400 without writing anything when the stored document no longer passes the basic layout document validation. It SHALL be serialised with other saves of the store.

#### Scenario: Restore an archived version
- **GIVEN** a store with ACTIVE version 5 and ARCHIVED version 2
- **WHEN** an authorised admin restores version 2
- **THEN** a new DRAFT version 6 exists with the layout of version 2, the change note "Wiederhergestellt aus Version 2", and version 5 is still ACTIVE and unchanged

#### Scenario: Restore with a note
- **WHEN** an authorised admin restores version 2 with `changeNote` "Rückbau nach Umbau"
- **THEN** the new version's change note is "Wiederhergestellt aus Version 2: Rückbau nach Umbau"

#### Scenario: Version of another store
- **GIVEN** a version id that belongs to a different store
- **WHEN** it is restored through the path of this store
- **THEN** the response is HTTP 404 and no version is created

#### Scenario: Caller without access
- **WHEN** a store manager without access to the store calls restore
- **THEN** the response is HTTP 403 and no version is created

#### Scenario: Stored document fails validation
- **GIVEN** a stored version whose document has no `elements` list
- **WHEN** it is restored
- **THEN** the response is HTTP 400 and the version count is unchanged

#### Scenario: Audit entry
- **WHEN** a restore succeeds
- **THEN** the audit log contains an entry for entity `LAYOUT`, the new version id and action `RESTORE`

### Requirement: Editor route offers history, comparison and restore
The editor route SHALL list the store's versions with number, name, status, author, date, element count and change note, and SHALL offer for each version the actions open, restore as draft and compare. Restore SHALL ask for confirmation that names the source version and states that unsaved editor changes are lost and the active version stays unchanged, and on success SHALL open the new draft in the editor. Compare SHALL show the number and the first 20 ids of elements added, removed and changed between the chosen version and the active version (or the newest draft when no version is active), computed from the two stored documents by element `id`, and whether the grid size differs. Failures SHALL be shown as a message with `role="alert"`; the list SHALL stay usable.

#### Scenario: Restore from the history panel
- **GIVEN** the editor route with versions 1 to 4 listed
- **WHEN** the user confirms "Als Entwurf wiederherstellen" on version 2
- **THEN** the browser opens the editor for a new draft version 5 whose elements equal those of version 2

#### Scenario: Restore declined
- **WHEN** the user cancels the confirmation
- **THEN** no request is sent and the list is unchanged

#### Scenario: Restore fails
- **GIVEN** the server answers 400 or 404 for the restore call
- **WHEN** the user confirms
- **THEN** an alert with the server message is shown and the version list remains visible

#### Scenario: Compare with active version
- **GIVEN** the active version has elements with ids 1 to 10 and version 3 has ids 2 to 11 with element 4 moved
- **WHEN** the user compares version 3 with the active version
- **THEN** the summary shows 1 added (11), 1 removed (1) and 1 changed (4)
