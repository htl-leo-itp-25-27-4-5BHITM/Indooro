## ADDED Requirements

### Requirement: Store-only editor tools keep their behaviour when loaded on demand
The store editor SHALL keep the behaviour of the floorplan import (dialog, repeat line tool, one undo step on apply, import source with the draft), the underlay panel, the route preview and the beacon plan import after they are loaded on demand. A control that depends on a not yet loaded part SHALL NOT lose the operator's action: opening the floorplan dialog before its code has arrived SHALL open it, with a fresh session, as soon as the code has arrived. The order of the sidebar sections and the tab order SHALL be the same as before once all parts have loaded.

#### Scenario: Import dialog opened before the chunk arrived
- **GIVEN** the store editor with the requests for `editor-import-*.js` and `editor-store-*.js` delayed by 1500 ms
- **WHEN** the operator clicks "Grundriss importieren" during the delay
- **THEN** the dialog is open with an empty session after the chunk has arrived and no error is shown

#### Scenario: Import still applies in one undo step
- **GIVEN** the store editor with all parts loaded and a valid SVG plan chosen in the dialog
- **WHEN** the operator confirms scale and applies the import
- **THEN** the elements appear, one undo removes them all, the dialog is closed, and the next click on "Grundriss importieren" shows the empty first step with no stale file name

#### Scenario: Repeat line starts the import dialog
- **GIVEN** the store editor with all parts loaded
- **WHEN** the operator starts "Regalreihe" with two valid points
- **THEN** the floorplan dialog opens with the repeat proposals, as before the change

#### Scenario: Section order is unchanged
- **GIVEN** the store editor with all parts loaded
- **WHEN** the headings of the left panel are listed
- **THEN** their order is the order before the change (Grundrissbild, Regalreihe, coverage, plan review, Routenvorschau, reachability, beacon plan import)

#### Scenario: Legacy editor keeps its tools
- **GIVEN** the global editor route
- **WHEN** the operator uses coverage, reachability, element editing and "Global veröffentlichen"
- **THEN** they work as before, and no store-only section is shown
