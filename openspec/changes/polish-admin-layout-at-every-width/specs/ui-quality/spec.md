## ADDED Requirements

### Requirement: Admin pages keep their layout at every window width
Every admin route SHALL stay readable from 360 px to 2560 px window width with realistic data, including long store names, codes and e-mail addresses and lists of more than one page. The page SHALL NOT scroll sideways, and no text SHALL be squeezed into a column of a few characters. An automated browser check SHALL open every admin route with such data at common widths and next to each CSS breakpoint and SHALL fail on either defect.

#### Scenario: Store with many layout versions
- **GIVEN** a store with twelve layout versions
- **WHEN** an administrator opens the store detail page at any width from 360 px to 2560 px
- **THEN** each version shows its name, state, dates and editor link in readable lines inside its section
- **AND** the page does not scroll sideways

#### Scenario: Long account name in the audit log on a phone
- **GIVEN** an audit entry of an account with a 70 character e-mail address
- **WHEN** the audit log is opened at 360 px
- **THEN** the address wraps inside its card and the page does not scroll sideways

### Requirement: Admin tables keep their actions in view
An admin table SHALL show its first column, its state column and its row actions without sideways scrolling at every width from 360 px. When the width does not fit all columns, less important columns SHALL be hidden or the rows SHALL become cards. On windows wider than 1440 px the content SHALL use the additional width before a table hides a column.

#### Scenario: Product list on a laptop
- **GIVEN** products with long names, categories and store codes
- **WHEN** the product list is opened at 1280 px
- **THEN** the action button of every row is visible without scrolling sideways

### Requirement: The layout editor shows the plan at every width
The layout editor SHALL show the plan inside the first screen height at every width from 360 px, so that the operator does not see an empty canvas before scrolling.

#### Scenario: Editor on a tablet
- **WHEN** a layout is opened in the editor at 768 px width
- **THEN** the plan is visible without scrolling the page
