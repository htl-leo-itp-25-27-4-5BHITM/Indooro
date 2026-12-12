## ADDED Requirements

### Requirement: Admin pages have distinct document titles
Every admin route and shell state (loading, forbidden, not found, session expired, profile error) SHALL set a `document.title` of the form `<page> – Indooro Admin` that is unique per route and updates before the page is interactive. The title SHALL come from one pure function that is unit tested against every entry of `staffRoutes` and every sub-page (store creation, store details, readiness, QR anchors).

#### Scenario: Two routes, two titles
- **GIVEN** a signed-in admin
- **WHEN** the stores list and the regions list are opened
- **THEN** the titles are "Stores – Indooro Admin" and "Regionen – Indooro Admin"

#### Scenario: Access denied
- **GIVEN** a store manager opens a route the role may not use
- **WHEN** the page shows "Zugriff verweigert"
- **THEN** the title is "Zugriff verweigert – Indooro Admin"

#### Scenario: New route without a title
- **GIVEN** a route is added to `staffRoutes` without a title entry
- **WHEN** `npm test` runs in `admin-ui`
- **THEN** the title unit test fails and names the route

### Requirement: Form field errors are programmatically tied to their field
When a save of the store creation or store details form returns field errors, each affected input SHALL carry `aria-invalid="true"` and `aria-describedby` pointing at the element that holds its message, and keyboard focus SHALL move to the first invalid field in document order. Fields without an error SHALL carry neither attribute.

#### Scenario: Server rejects a store code
- **GIVEN** the store creation form and a server answer with a field error on `storeCode`
- **WHEN** the save fails
- **THEN** the Store-Code input has `aria-invalid="true"`, its `aria-describedby` target contains the message and the input has focus

#### Scenario: Correct field stays clean
- **GIVEN** the same answer
- **WHEN** the form is shown again
- **THEN** the Name input has no `aria-invalid` and no `aria-describedby`

#### Scenario: No second focus steal
- **GIVEN** the first invalid field has focus and the user moves to another field
- **WHEN** the form re-renders without a new save
- **THEN** focus stays where the user put it

### Requirement: Accessibility scan covers failure states, WCAG 2.2 target size and 320 px reflow
The `a11y` Playwright project SHALL scan the forbidden, session-expired, not-found, loading, list-error and server-validation states with the tags `wcag2a`, `wcag2aa`, `wcag21a`, `wcag21aa` and `wcag22aa`, SHALL check that no non-editor route scrolls horizontally at a viewport width of 320 CSS px, and SHALL fail on any finding that is not listed in `admin-ui/tests/browser/a11y-known.json`. A listed finding that no longer occurs SHALL also fail the run, so the list only shrinks.

#### Scenario: Error state has a serious issue
- **GIVEN** the stores list answers 500 and shows the error state with its retry button
- **WHEN** the scan reports a serious violation not in the known list
- **THEN** the accessibility job fails and names the rule and the affected nodes

#### Scenario: Reflow at 320 px
- **GIVEN** a viewport of 320 x 640
- **WHEN** any non-editor admin route is loaded with fixture data
- **THEN** the document width does not exceed the viewport width

#### Scenario: Known finding fixed
- **GIVEN** `a11y-known.json` lists `target-size` for a route
- **WHEN** the rule no longer reports on that route
- **THEN** the run fails with a message to remove the entry
