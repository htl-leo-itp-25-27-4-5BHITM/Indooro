## ADDED Requirements

### Requirement: Editor supports multi-selection
The layout editor SHALL let the user select several elements at once: Shift, Ctrl or Cmd + click toggles an element on the canvas and in the element list, a drag on empty canvas with the select tool selects every element whose bounds intersect the dragged rectangle (extending the selection when a modifier key is held), Ctrl/Cmd+A selects all elements and Escape clears the selection. Locked elements SHALL be selectable. With exactly one selected element the editor SHALL show the existing inspector and resize and rotate handles; with two or more it SHALL show the number of selected elements and the group actions instead. Selection changes SHALL NOT create undo steps.

#### Scenario: Toggle with modifier key
- **GIVEN** a layout with three shelves and shelf A selected
- **WHEN** the user Shift-clicks shelf B and then Shift-clicks shelf A
- **THEN** after the first click A and B are selected and the panel shows "2 Elemente ausgewählt"; after the second click only B is selected and the single-element inspector is shown

#### Scenario: Rubber-band selection
- **GIVEN** a layout with shelves inside and outside a rectangle on the canvas
- **WHEN** the user drags the rectangle with the select tool on empty canvas
- **THEN** exactly the elements whose bounds intersect the rectangle are selected and the history is unchanged

#### Scenario: Plain click on background
- **GIVEN** two selected elements
- **WHEN** the user clicks empty canvas without dragging and without a modifier key
- **THEN** the selection is empty

#### Scenario: Locked element in selection
- **GIVEN** a locked and an unlocked shelf
- **WHEN** the user selects both
- **THEN** both appear selected and no resize or rotate handle is shown

### Requirement: Editor applies group operations as single undo steps
With a selection of one or more elements the layout editor SHALL support moving the selection by pointer drag and by arrow keys (1 m, 10 m with Shift), aligning two or more elements to the left, horizontal centre, right, top, vertical centre or bottom edge of the union of their bounds, and deleting the selection after one confirmation. Moving SHALL keep the relative positions of the elements, SHALL snap the movement delta when snapping is on and SHALL stop at the grid boundary for the whole group. Locked elements SHALL NOT be moved, aligned or deleted but SHALL count as reference for alignment. Each operation SHALL be one undo step, and an operation that changes nothing SHALL NOT create an undo step.

#### Scenario: Group move keeps shape
- **GIVEN** shelves A at (2, 2) and B at (6, 2), both 3 × 1 m, selected, snapping on
- **WHEN** the user presses the right arrow once
- **THEN** A is at (3, 2) and B at (7, 2) and one undo restores both

#### Scenario: Group stops at the boundary
- **GIVEN** a 20 × 20 m grid, shelf A at (0, 5) and shelf B at (16, 5), both 4 × 1 m, selected
- **WHEN** the user moves the selection 3 m to the right
- **THEN** B is at x = 16 (its right edge is at 20), A stays at x = 0 and the distance between them is unchanged

#### Scenario: Align left
- **GIVEN** shelves at x = 2, 5 and 9 selected
- **WHEN** the user chooses "Links ausrichten"
- **THEN** all three have the left edge of the leftmost shelf (x = 2), their y positions and sizes are unchanged, and one undo restores the previous x values

#### Scenario: Locked element is a reference only
- **GIVEN** a locked shelf at x = 4 and an unlocked shelf at x = 9 selected
- **WHEN** the user chooses "Links ausrichten"
- **THEN** the unlocked shelf moves to x = 4 and the locked shelf is unchanged

#### Scenario: Nothing to change
- **GIVEN** two shelves with equal x selected
- **WHEN** the user chooses "Links ausrichten"
- **THEN** the history length is unchanged

#### Scenario: Group delete
- **GIVEN** three selected shelves, one of them locked
- **WHEN** the user presses Delete and confirms once
- **THEN** the two unlocked shelves are removed in one undo step and the locked shelf and its selection remain

### Requirement: Editor copies and pastes elements without creating invalid duplicates
The layout editor SHALL provide copy, paste and duplicate for the selection (keyboard shortcuts Ctrl/Cmd+C, Ctrl/Cmd+V, Ctrl/Cmd+D for two or more selected elements, and buttons). Copies SHALL get new unique numeric element ids, be unlocked and be offset by 1 m per paste of the same clipboard, kept inside the grid as a group. Copies of QR anchors SHALL get the next free `A<n>` anchor id. Copies of shelves SHALL NOT keep `layoutCode` or `productPositions`, and a copied shelf with a category code SHALL get the lowest unused section of that code in `category` (`CODE/SECTION`) and `meter`. Beacons SHALL NOT be copied and the editor SHALL tell the user how many were skipped. A paste SHALL be one undo step and SHALL select the pasted elements. The clipboard SHALL exist only inside the editor session and SHALL NOT use the system clipboard.

#### Scenario: Paste a shelf row
- **GIVEN** shelves `510/1`, `510/2` and `510/3` selected and copied, and no other shelf with code 510
- **WHEN** the user pastes once
- **THEN** three new shelves exist with categories `510/4`, `510/5` and `510/6` and the same `meter` numbers, positions offset by (1, 1), the pasted shelves are selected, the validation shows no `shelf-address-duplicate`, and one undo removes all three

#### Scenario: Product bindings are not copied
- **GIVEN** a selected shelf with `layoutCode` `510/1/2/1` and `productPositions` `["510/1/2/1"]`
- **WHEN** the user copies and pastes it
- **THEN** the copy has neither `layoutCode` nor `productPositions` and the original keeps both

#### Scenario: Anchors keep unique ids
- **GIVEN** a selected QR anchor with `anchorId` `A1` and an existing `A2`
- **WHEN** the user duplicates the selection together with a shelf
- **THEN** the copied anchor has `anchorId` `A3` and the validation shows no `anchor-duplicate`

#### Scenario: Beacons are skipped
- **GIVEN** a selection of two shelves and one beacon
- **WHEN** the user copies and pastes
- **THEN** two shelves are added, no beacon is added and the message states that 1 beacon was not copied

#### Scenario: Element limit
- **GIVEN** a layout with 4 999 elements and a selection of two shelves
- **WHEN** the user pastes
- **THEN** the document is unchanged and the message states the limit of 5000 elements

#### Scenario: Group at the border
- **GIVEN** a selection whose bounds touch the right and bottom grid edge
- **WHEN** the user pastes
- **THEN** the copied group lies completely inside the grid with its original relative positions

### Requirement: Editor inserts numbered shelf rows from templates
The layout editor SHALL offer the templates "Gondel (zweiseitig)" (two back-to-back rows of `shelf`), "Wandregal" (one row of `shelf`) and "Kühlregal" (one row of `cooler`) with the parameters module count, module length (0.5 to 10 m), depth (0.5 to 3 m), orientation (horizontal or vertical), optional category code (1 to 4 digits, first digit not 0) and optional first section. Inserting SHALL create all modules as adjacent axis-aligned elements in one undo step, centred on the visible canvas and kept inside the grid, and SHALL select them. At most 60 elements SHALL be created per insertion. For `shelf` templates with a category code every module SHALL get `category` `CODE/SECTION` and `meter` with consecutive unused sections, starting at the first section or at the lowest unused section of that code, and skipping sections already used by shelves of the same code. Without a category code no `category` or `meter` SHALL be written. The cooler template SHALL NOT write `category` or `meter`. Invalid parameters or a footprint larger than the grid SHALL leave the document unchanged and show a German message. The template defaults SHALL be documented as editor defaults and not as store measurements.

#### Scenario: Wall shelf with numbering
- **GIVEN** an empty 40 × 60 m layout and the Wandregal template with count 4, length 3, depth 1, horizontal, code 510, first section empty
- **WHEN** the user inserts it
- **THEN** four `shelf` elements 3 × 1 m are adjacent along x (x increasing by 3, same y), their categories are `510/1` to `510/4` with `meter` 1 to 4, rotation is 0, and one undo removes all four

#### Scenario: Gondola numbering across both sides
- **GIVEN** the Gondel template with count 3, length 3, depth 1, horizontal, code 520, first section 5
- **WHEN** the user inserts it
- **THEN** six shelves exist: row 0 has sections `520/5`, `520/6`, `520/7` and row 1, directly below (y increased by 1), has `520/8`, `520/9`, `520/10`

#### Scenario: Used sections are skipped
- **GIVEN** a layout with shelves `510/2` and `510/3` and the Wandregal template with count 3, code 510, first section empty
- **WHEN** the user inserts it
- **THEN** the new shelves have `510/1`, `510/4` and `510/5`

#### Scenario: Vertical orientation
- **WHEN** a vertical Wandregal with count 2, length 3, depth 1 is inserted
- **THEN** the modules are 1 m wide and 3 m high, stacked along y, rotation 0

#### Scenario: Cooler has no address
- **WHEN** the Kühlregal template with code 510 is inserted
- **THEN** the elements have type `cooler` and no `category` or `meter`

#### Scenario: Footprint does not fit
- **GIVEN** a 15 × 20 m grid and count 8, length 3 (24 m)
- **WHEN** the user inserts the horizontal template
- **THEN** the document is unchanged and the message says that the row does not fit in the layout

#### Scenario: Invalid category code
- **WHEN** the code is `0510` or `12345` or `abc`
- **THEN** the insert is rejected with a message and the document is unchanged

### Requirement: Group editing keeps the persisted layout contract
Selection state, clipboard contents and template parameters SHALL NOT be written to the layout JSON. Documents produced by group operations and templates SHALL contain only the element fields that the editor writes today, in store mode and in legacy/global mode, and SHALL remain compatible with the existing backend validation and the iOS layout decoder.

#### Scenario: Saved document
- **GIVEN** a layout edited with group move, paste and a template insertion
- **WHEN** the user saves a draft
- **THEN** the request body contains `shopName`, `gridSize` and `elements` with the usual element keys, no key named `selectedIds`, `clipboard` or `template`, and every `id` is a positive safe integer

#### Scenario: Legacy mode
- **GIVEN** the editor in legacy/global mode
- **WHEN** the user pastes a selection that contains no beacons
- **THEN** the behaviour and the saved format are the same as in store mode, and legacy beacon numbering `Indooro<n>` is unchanged
