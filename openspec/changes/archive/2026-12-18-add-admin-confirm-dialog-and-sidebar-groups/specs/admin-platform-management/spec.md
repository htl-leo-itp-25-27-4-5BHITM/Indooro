## ADDED Requirements

### Requirement: Confirmations use one accessible in-page dialog
Every confirmation of a destructive or hard-to-undo action in the Admin UI SHALL use one shared modal dialog, not the browser's native `confirm`. The dialog SHALL show the question as its accessible name, optionally the consequences, a cancel button "Abbrechen" and a confirm button that names the action. Destructive actions SHALL use the danger style and give the first focus to "Abbrechen". Focus SHALL move into the dialog, stay inside it, return to the triggering control when it closes, and Escape SHALL cancel without running the action.

#### Scenario: Operator archives a beacon and cancels with Escape
- **GIVEN** the beacon list with a beacon the operator may archive
- **WHEN** the operator activates "Archivieren" and presses Escape
- **THEN** a dialog named "B-001 archivieren?" had opened with focus on "Abbrechen", no request was sent and focus is back on the "Archivieren" button

#### Scenario: Operator confirms
- **WHEN** the operator activates the confirm button "Archivieren" of that dialog
- **THEN** the dialog closes and the archive request is sent once

### Requirement: Sidebar navigation is grouped
The sidebar SHALL group the entries the signed-in role may open under the labels "Betrieb" (Dashboard, Stores, Beacons), "Katalog" (Produkte, Kategorien, Rezepte, Layout Editor) and "Verwaltung" (Regionen, Zugänge, Änderungsprotokoll, Suchindex, Diagnose). A group without a visible entry SHALL NOT be shown. Keyboard order SHALL follow the visual order, the current page SHALL carry `aria-current="page"` and SHALL be marked by more than colour and without a side stripe.

#### Scenario: Store viewer
- **GIVEN** a user with the role store viewer
- **WHEN** any admin page opens
- **THEN** the sidebar shows "Betrieb" and "Katalog" with their allowed entries and no "Verwaltung" group

### Requirement: Reduced motion removes movement, not feedback
With `prefers-reduced-motion: reduce` the Admin UI SHALL NOT slide, spin or scale elements and SHALL scroll without animation, and SHALL keep short opacity and colour transitions. The loading indicator SHALL still show that work is in progress.

#### Scenario: Reduced motion while loading
- **GIVEN** the operating system asks for reduced motion
- **WHEN** a page is loading
- **THEN** the loading indicator does not rotate and still changes visibly over time
