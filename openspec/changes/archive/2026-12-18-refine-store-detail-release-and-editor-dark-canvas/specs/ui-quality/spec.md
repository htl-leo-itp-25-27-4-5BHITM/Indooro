## ADDED Requirements

### Requirement: The editor canvas follows the colour theme
In the dark theme the layout editor SHALL draw its plan sheet, grid, element outlines, selection and analysis overlays with theme tokens that have dark values, so that the plan sheet is not white. Element shapes and selection SHALL keep a contrast of at least 3:1 against the plan sheet and element labels SHALL keep at least 4.5:1 against the element fill in both themes. Export and print output SHALL stay light.

#### Scenario: Operator opens the editor in the dark theme
- **GIVEN** the dark theme
- **WHEN** the operator opens a layout with shelves, walls, a QR anchor and beacons
- **THEN** the plan sheet uses the dark sheet token, every element is distinguishable from the sheet by fill or outline at 3:1, and every label reaches 4.5:1 on its fill

#### Scenario: Operator switches to the light theme
- **WHEN** the operator selects "Hell"
- **THEN** the plan sheet is white again
