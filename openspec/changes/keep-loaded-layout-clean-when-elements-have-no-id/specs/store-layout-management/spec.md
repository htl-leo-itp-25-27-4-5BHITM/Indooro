## ADDED Requirements

### Requirement: Loading a layout without element ids leaves the editor unchanged
The layout editor SHALL assign a positive integer id to every element of a loaded document that has none, in
document order, starting after the largest positive integer id of the document and skipping every id already used,
so that loading the same document always yields the same ids. The editor SHALL compute the saved signature from the
document including these ids, so that the freshly loaded editor is not in the unsaved state, shows no
"Ungespeicherte Änderungen", writes no local draft and raises no `beforeunload` prompt until the operator changes
the document. Ids that already exist SHALL NOT change.

#### Scenario: Id-less document is clean after load
- **GIVEN** a stored layout whose only element is a shelf without `id`
- **WHEN** the editor opens it
- **THEN** the shelf has id 1, the editor is not dirty and the header does not show "Ungespeicherte Änderungen"

#### Scenario: Ids are assigned after the largest existing id
- **GIVEN** a layout with one element of id 7 and two elements without id
- **WHEN** the editor opens it
- **THEN** the two id-less elements get 8 and 9 in array order and the element with id 7 is unchanged

#### Scenario: Same document gives the same ids
- **GIVEN** an id-less layout
- **WHEN** the editor state is created twice from it
- **THEN** both documents are equal, including every id

#### Scenario: Untouched visit leaves no draft
- **GIVEN** an id-less layout is open and the operator changes nothing
- **WHEN** 3 seconds pass and the page is reloaded
- **THEN** `localStorage` holds no draft for the scope and no restore notice is shown

#### Scenario: Draft of an edited id-less layout matches the next visit
- **GIVEN** an id-less layout in which the operator moved a shelf, and the local draft was written
- **WHEN** the page is reloaded
- **THEN** the restore notice is shown without "Die gespeicherte Version hat sich seit dem Entwurf geändert"
- **AND** restoring gives the moved shelf with the same ids as before the reload

### Requirement: Assigned element ids are persisted by the next save before publishing
While the editor holds ids it assigned at load that the server copy does not yet contain, the editor SHALL keep the
save action enabled and SHALL send the assigned ids with the saved document. Where the editor has a separate publish
action (draft mode), it SHALL disable that action and SHALL show the hint "Fehlende Element-IDs wurden ergänzt.
Bitte speichern, bevor Sie veröffentlichen." as text that is associated with the disabled publish button
(`aria-describedby`) and announced politely (`role="status"`). A successful save SHALL clear this state. This state
SHALL NOT count as an unsaved change, SHALL NOT write a local draft, SHALL NOT add an undo step and SHALL NOT be
cleared by undo, redo, import or restoring a draft. In the read-only editor (viewer role) the state SHALL NOT show
the hint or any save action; the viewer sees the assigned ids in the inspector only as values.

#### Scenario: Save persists the ids
- **GIVEN** an opened id-less layout, not edited
- **WHEN** the operator presses "Entwurf speichern"
- **THEN** the save request body contains an integer `id` for every element
- **AND** the hint disappears and the publish action becomes available

#### Scenario: Publish is blocked until saved
- **GIVEN** an opened id-less layout, not edited
- **THEN** the publish action is disabled and the hint is shown

#### Scenario: Layout with ids is unaffected
- **GIVEN** a layout in which every element has an id
- **WHEN** the editor opens it
- **THEN** no hint is shown, the save action is disabled until a change and the publish action follows the existing rules

#### Scenario: Assignment is not an undo step
- **GIVEN** an id-less layout is opened
- **THEN** undo and redo are disabled
- **WHEN** the operator moves a shelf and undoes the move
- **THEN** the editor is not dirty, the ids are unchanged and the hint and disabled publish action remain

#### Scenario: Viewer is not offered a save
- **GIVEN** an id-less layout opened by a viewer (read-only editor)
- **THEN** no save action, no publish action and no hint is shown, the status shows "Nur Lesen" and closing the tab raises no prompt

#### Scenario: Legacy global editor saves the ids without a separate publish step
- **GIVEN** an id-less global layout opened in the legacy editor (immediate save mode)
- **THEN** no hint is shown and the save action ("Global veröffentlichen") is enabled and sends the assigned ids
