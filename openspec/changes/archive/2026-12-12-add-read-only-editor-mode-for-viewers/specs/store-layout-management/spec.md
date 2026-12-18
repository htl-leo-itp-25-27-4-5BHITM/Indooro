## ADDED Requirements

### Requirement: Layout editor opens read-only for roles that cannot write
The admin UI SHALL open the store layout editor in a read-only mode when the signed-in role is not allowed to change store data (`store-viewer`, and any unknown or missing role, by deny-by-default). In read-only mode the editor SHALL NOT start any gesture or keyboard action that changes the layout document, SHALL NOT offer save, publish, import, template, element creation, restore or underlay controls, SHALL NOT send any request other than `GET`, and SHALL NOT read, offer or write a local draft. It SHALL show the reason in a visible, announced message. Selection, pan, zoom, JSON export and the read-only analysis views (validation, coverage, reachability, route preview, plan review) SHALL stay available. Roles that can write (`admin`, `region-manager`, `store-manager`, `store-editor`) and the legacy global editor SHALL be unchanged. The backend SHALL remain the only authority for permissions.

#### Scenario: Viewer opens the editor of the assigned store
- **GIVEN** a signed-in `store-viewer` of store A with a layout of two elements
- **WHEN** the viewer opens the layout editor of store A
- **THEN** the plan is shown with both elements, a status message says that the role may only read, and no button "Speichern", "Veröffentlichen", "JSON importieren", "Grundriss importieren" or "Neues Layout" exists

#### Scenario: Drag and keyboard do not change the layout
- **GIVEN** a viewer has selected a shelf in the read-only editor
- **WHEN** the viewer drags the shelf, presses Delete, an arrow key, Ctrl+Z or Ctrl+D
- **THEN** the layout document stays identical to the loaded one, no unsaved-changes indicator appears, and no confirmation dialog opens

#### Scenario: Viewer can still inspect
- **GIVEN** a viewer in the read-only editor
- **WHEN** the viewer selects an element, zooms, pans, exports JSON and opens the route preview
- **THEN** the element's values are shown as text, the view changes, the export contains the loaded layout, and the route preview works

#### Scenario: No write request and no local draft
- **GIVEN** a viewer works in the read-only editor for the whole session
- **WHEN** the page is loaded, used and closed
- **THEN** every request the page sent is a `GET`, and no local draft record exists in the browser storage for the store

#### Scenario: Unknown role is read-only
- **GIVEN** the profile returns a role that the UI does not know
- **WHEN** the editor route renders
- **THEN** the editor is read-only

#### Scenario: Writers and the legacy editor are unchanged
- **GIVEN** a signed-in `store-editor`, `store-manager`, `region-manager` or `admin`
- **WHEN** the user opens the editor of a store they may change, or an `admin` opens the legacy global editor
- **THEN** all editing, save and publish controls behave as before and no read-only message is shown

#### Scenario: Canvas toolbar and inspector offer no edit action
- **GIVEN** a viewer has selected an element in the read-only editor
- **WHEN** the viewer looks at the canvas toolbar, the clipboard row and the inspector
- **THEN** no undo, redo, copy-paste, align, duplicate, rotate or delete button exists, and the inspector shows x, y, width, height, rotation, category and label as text

#### Scenario: A change that slips past the UI is dropped
- **GIVEN** a read-only editor with a loaded layout
- **WHEN** any code path asks the editor state to replace the document (command, undo, redo or import)
- **THEN** the document keeps its loaded value and the history stays empty, while a selection-only change is applied

#### Scenario: Reason is announced
- **GIVEN** a viewer opens the read-only editor with a screen reader
- **WHEN** the page is loaded and the viewer moves focus to the canvas
- **THEN** the message that the role may only read is exposed as a status and as the description of the canvas

#### Scenario: Version list offers no restore to a viewer
- **GIVEN** a viewer on the editor page with two saved versions
- **WHEN** the version list is shown
- **THEN** each row offers "Öffnen" and "Vergleichen" and no "Als Entwurf wiederherstellen", and there is no field for a publication note
