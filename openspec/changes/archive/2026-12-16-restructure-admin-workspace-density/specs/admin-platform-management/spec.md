## ADDED Requirements

### Requirement: Work pages show their main content in the first view
At a viewport of 1440 x 900, list pages of the Admin UI SHALL show the filter controls and the first data row without scrolling, and the readiness page SHALL show the verdict and the first finding without scrolling.

#### Scenario: Operator opens the products of a store
- **GIVEN** a store with at least 40 products
- **WHEN** the products page opens at 1440 x 900
- **THEN** the filters and the first product rows are visible and the import area is closed

#### Scenario: Operator opens readiness with a blocking finding
- **GIVEN** a store with a blocking finding
- **WHEN** the readiness page opens at 1440 x 900
- **THEN** the verdict and the first blocking finding are visible

### Requirement: Store detail uses the desktop width
At a viewport width of at least 1100 px the store detail page SHALL place store state and master data beside the work sections, and SHALL limit the embedded change history to five entries with a link to the full history.

#### Scenario: Operator opens a store with a long history
- **GIVEN** a store with more than five audit entries
- **WHEN** the store detail page opens at 1440 x 900
- **THEN** five entries and the link to the full history are shown

#### Scenario: Narrow window
- **WHEN** the same page opens at a width of 768 px
- **THEN** all sections appear in one column without horizontal page scrolling

### Requirement: Table rows offer one primary action and a menu
Product and beacon rows SHALL show one primary action and SHALL offer further actions in a keyboard-accessible menu. Destructive actions SHALL keep their confirmation.

#### Scenario: Operator deletes a product from the menu
- **WHEN** the operator opens the row menu with the keyboard and selects delete
- **THEN** the confirmation appears before any request is sent
