## ADDED Requirements

### Requirement: Editor keeps unsaved changes in a local draft
The layout editor SHALL keep the unsaved layout document in the browser's `localStorage` under a key that contains
the editor scope (the store id, or `legacy` for the global layout editor) while the document differs from the last
saved one, SHALL write it no later than 1.5 seconds after the last change and immediately when the page is hidden
or closed, and SHALL remove it when the document equals the saved one. The local draft SHALL contain only the
layout document, the time of writing and a signature of the document the editor was loaded with. The editor SHALL
NOT send the local draft to the server.

#### Scenario: Edit is written after the debounce
- **GIVEN** the editor is open for store `store-1` with a saved layout
- **WHEN** the operator moves a shelf and waits 2 seconds
- **THEN** `localStorage` holds exactly one record under the store-1 key whose document contains the moved shelf
- **AND** the header shows "Lokal gesichert" with the time of the write

#### Scenario: Saving removes the local draft
- **GIVEN** a local draft exists for the open store
- **WHEN** the operator presses "Entwurf speichern" and the server confirms
- **THEN** the record is removed and the header shows "Gespeichert"

#### Scenario: Undo back to the saved state removes the local draft
- **GIVEN** the operator moved a shelf and a local draft exists
- **WHEN** the operator undoes the move so that the document equals the saved one
- **THEN** the record is removed

#### Scenario: Page is hidden before the debounce elapsed
- **GIVEN** the operator changed a label less than 1.5 seconds ago
- **WHEN** the page becomes hidden or is closed
- **THEN** the record already contains the changed label

### Requirement: Editor offers to restore a local draft after a reload
The layout editor SHALL show a non-modal notice with the time of the draft and the actions "Wiederherstellen" and
"Verwerfen" when it opens and a valid local draft for its scope exists whose document differs from the loaded
document, and SHALL NOT change the document, write, or remove the record until the operator chooses. Restoring
SHALL replace the document as one undoable step, SHALL leave the editor in the unsaved state and SHALL NOT call the
API. Discarding SHALL remove the record. A record whose document equals the loaded document, is older than 30 days,
has an unknown format or fails the import validation SHALL be removed without a notice.

#### Scenario: Restore after reload
- **GIVEN** the operator moved a shelf, waited for the local write and reloaded the page
- **WHEN** the editor has loaded
- **THEN** the notice "Nicht gespeicherte Änderungen vom" with the time is shown and the shelf is still at its saved position
- **WHEN** the operator presses "Wiederherstellen"
- **THEN** the shelf is at the moved position, the header shows "Ungespeicherte Änderungen", no layout save request was sent and "Rückgängig" restores the saved position

#### Scenario: Discard
- **GIVEN** the restore notice is shown
- **WHEN** the operator presses "Verwerfen"
- **THEN** the notice disappears, the record is removed and the document is unchanged

#### Scenario: Nothing is overwritten while the notice is pending
- **GIVEN** the restore notice is shown and the operator has not decided
- **WHEN** the operator edits an element
- **THEN** the stored record still holds the older draft until the operator restores or discards it

#### Scenario: Server version changed since the draft
- **GIVEN** a local draft whose base signature differs from the signature of the loaded document
- **WHEN** the notice is shown
- **THEN** it also states that the saved version changed since the draft was written

#### Scenario: Expired or corrupt record
- **GIVEN** a record older than 30 days, or a record whose JSON is invalid, or whose document has a grid size of 0
- **WHEN** the editor opens
- **THEN** no notice is shown and the record is removed

### Requirement: Editor works when local storage is unavailable
The editor SHALL keep working with the same behaviour as before this requirement when `localStorage` cannot be read
or written (blocked, private window, quota exceeded) or when the serialized local draft exceeds 2,000,000
characters, and SHALL show a short status text instead ("Lokale Sicherung nicht verfügbar" or "Lokale Sicherung zu
groß"). A thrown storage error SHALL NOT surface as an unhandled error or block saving, undo or redo.

#### Scenario: Blocked storage
- **GIVEN** `localStorage` throws on every access
- **WHEN** the operator opens the editor and moves a shelf
- **THEN** editing, undo, redo and "Entwurf speichern" work and the header shows "Lokale Sicherung nicht verfügbar"

#### Scenario: Oversized document
- **GIVEN** a document whose serialized local draft is longer than 2,000,000 characters
- **WHEN** the operator makes a change
- **THEN** no record is written and the header shows "Lokale Sicherung zu groß"

### Requirement: Discarding changes on purpose removes the local draft
When the operator confirms the "Ungespeicherte Änderungen verwerfen?" prompt of the "Zurück" action, the editor SHALL
remove the local draft of its scope before leaving.

#### Scenario: Leave and discard
- **GIVEN** unsaved changes and a local draft
- **WHEN** the operator presses "Zurück" and confirms
- **THEN** the record is removed and the next editor load shows no restore notice
