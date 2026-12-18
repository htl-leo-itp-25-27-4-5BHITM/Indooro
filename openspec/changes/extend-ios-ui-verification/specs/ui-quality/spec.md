## ADDED Requirements

### Requirement: iOS audits cover dark appearance and system alerts
`AccessibilityAuditUITests` SHALL audit the main screens (Start, store map, product search, shopping list, recipes, settings) in dark appearance in addition to the default appearance, and SHALL audit the list rename alert. The same fixture, exclusion and evidence rules as the default-appearance audits SHALL apply.

#### Scenario: Dark appearance has a contrast issue
- **GIVEN** a screen whose text fails contrast only in dark appearance
- **WHEN** the nightly or on-demand iOS audit runs
- **THEN** the dark-appearance audit for that screen fails and names the element

#### Scenario: Rename alert is audited
- **WHEN** the iOS audit opens the list rename alert with fixtures
- **THEN** `performAccessibilityAudit` runs on the alert and its findings fail the run

### Requirement: Polished iOS screens have simulator evidence
Screens changed by the polish work that the audits do not reach (upsell sheet, permission banner, study mode, list transfer sheets, store map) SHALL have committed simulator screenshots in light and dark appearance at default and AccessibilityXXXL text size, taken with `-uiTesting` fixtures, together with a short findings note.

#### Scenario: Evidence is reviewed
- **WHEN** a reviewer opens `docs/archive/polish/ios-screens/README.md`
- **THEN** each listed screen has light, dark and large-text screenshots and a note on found and fixed defects
