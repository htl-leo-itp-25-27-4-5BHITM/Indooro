# beacon-placement-planning Specification

## Purpose
Pilot tooling for beacon deployment: the Python script `scripts/beacon-planner/plan.py` proposes beacon positions from a layout JSON (CSV, SVG and a layout patch; there is no backend endpoint for it), and the admin editor (`admin-ui/src/editor`) shows a beacon coverage overlay and a read-only view of simulated plan evaluation reports from `simlab plan-eval`. Planner coverage rests on a geometric rule; simulated figures are model predictions and not field evidence.
## Requirements
### Requirement: Editor shows beacon coverage while editing
The layout editor SHALL offer an overlay that colors walkable cells by the number of placed beacons within a configurable radius (default 8 m) and SHALL show the share of walkable area with at least three beacons; the computation SHALL produce the same counts as the Python planner for shared test vectors, and the overlay SHALL NOT be stored in the layout.

#### Scenario: Moving a beacon
- **GIVEN** the coverage overlay is on and 88 % of the area has ≥ 3 beacons
- **WHEN** a beacon is moved closer to an uncovered aisle
- **THEN** the overlay and the percentage update without saving

### Requirement: Planner proposes beacon positions from a layout
The beacon planner SHALL read a layout JSON with 1 unit = 1 meter, SHALL derive walkable cells with the same blocking rule as the iOS walkable graph including rotated elements, SHALL propose mounting candidates on shelves and walls, and SHALL select a deterministic set of beacons so that at least the target share of walkable cells (default 95 %) has at least `k` (default 3) beacons within radius `R` (default 8 m) and an HDOP below the threshold (default 2.5), or SHALL report that the target cannot be reached with the maximum count. The same input and parameters SHALL always produce the same output.

#### Scenario: Demo supermarket
- **GIVEN** the demo supermarket layout (40 × 60 units)
- **WHEN** the planner runs with default parameters
- **THEN** it writes a plan, the share of covered walkable cells is at least 95 %, and the number of beacons is reported

#### Scenario: Unreachable target
- **GIVEN** a maximum of 4 beacons for a 40 × 60 layout
- **WHEN** the planner runs
- **THEN** it exits with a non-zero code and reports the achieved coverage share

#### Scenario: Determinism
- **WHEN** the planner runs twice with identical input
- **THEN** both `beacons-plan.csv` files are byte-identical

### Requirement: Planner outputs are usable for mounting and records
The planner SHALL write `beacons-plan.csv` with columns `minor,x_m,y_m,mount,notes`, an SVG coverage map that shows walkable cells colored by the number of beacons in range and numbered beacons, and a copy of the layout with beacon elements carrying a placeholder UUID and sequential minors, without modifying the input file.

#### Scenario: Outputs for the store contact
- **WHEN** a plan is created for the pilot area
- **THEN** the SVG can be opened in a browser and the CSV can be imported into the configuration record of the site

### Requirement: Editor loads a simulated plan evaluation report only when it is labelled and valid
The layout editor in store mode SHALL let the operator open a local `plan-report.json` and SHALL accept it only when it is at most 5 MB, is valid JSON, has `schema` equal to `indooro-plan-evaluation/1`, `origin` equal to `simulated`, `advisory` equal to `true` and `label` equal to `Modellprognose, keine Messung`, and when every member the editor reads is present with a valid type (finite numbers, shares between 0 and 1, integer cell coordinates inside the report grid, at most 8 plans, at most 500 positions per plan, at most 10 hot cells and 10 hot segments per strategy). Otherwise it SHALL show a German error naming the first problems and SHALL keep a previously loaded report unchanged. The report SHALL be held in memory only: it SHALL NOT be written to the layout document, the undo history, browser storage or any network request, and loading or removing it SHALL NOT change the dirty state of the draft.

#### Scenario: Valid report
- **GIVEN** the editor in store mode with an unmodified draft
- **WHEN** the operator loads a valid simulated report with two plans
- **THEN** the panel "Plan-Prüfung (simuliert)" shows both plans and the draft stays unmodified, undo is not available and saving is not offered as changed

#### Scenario: Not marked as simulated
- **GIVEN** a report file whose `origin` is `measured`
- **WHEN** the operator loads it
- **THEN** the editor shows "Nur Berichte mit der Kennzeichnung ‚simuliert‘ werden angezeigt." and shows no figure of that file

#### Scenario: Other format version
- **GIVEN** a report with `schema` `indooro-plan-evaluation/2`
- **WHEN** the operator loads it
- **THEN** the editor names the unsupported version and shows no figure

#### Scenario: Error keeps the previous report
- **GIVEN** a valid report is shown
- **WHEN** the operator loads a file that is not JSON
- **THEN** an error is shown and the first report is still shown

#### Scenario: Hand-edited hot cell with too few samples
- **GIVEN** a report whose hot cell has `n` equal to 4
- **WHEN** it is loaded
- **THEN** that cell is not drawn or listed and a warning names how many cells were dropped

### Requirement: Plan review shows simulated figures with the label and without a verdict
The plan review panel SHALL start with the text "Modellprognose, keine Messung. Kein Feldnachweis.", SHALL show per selected plan and strategy the beacon count, beacons per 100 m2, rule coverage, model coverage per world given in the report, the headline aisle-correct rate of the worst world with its world name and interval, the nominal rate as a separate row, the worst-world wrong-aisle share, the number of hot-spot cells, the critical beacons and the minimum aisle-correct rate of the leave-one-beacon-out test, and the comparison to the reference plan including the report's "not distinguishable" marks. The panel SHALL always list the report's "remaining field checks" and its limits, SHALL describe a coverage-only report as "Nur Abdeckung; kein Schätzer ausgeführt." without hot-spot or robustness figures, and SHALL NOT contain the words "empfohlen", "bestanden", "verifiziert" or a superlative verdict, and SHALL NOT offer an action that marks a readiness stage as done.

#### Scenario: Headline is the worst world
- **GIVEN** a report with aisle-correct 0.82 for `nominal` and 0.64 for `pessimistic`
- **WHEN** the panel is shown
- **THEN** the headline row shows 64 % with "schlechtester Fall: pessimistic" and the nominal value 82 % is a separate row

#### Scenario: Coverage-only report
- **GIVEN** a report generated with `--no-replay`
- **WHEN** it is loaded
- **THEN** the panel shows coverage rows, the text "Nur Abdeckung; kein Schätzer ausgeführt." and no hot-spot or robustness rows

#### Scenario: No verdict wording
- **WHEN** the test collects every text the panel can render for the sample report
- **THEN** none contains "empfohlen", "bestanden" or "verifiziert"

#### Scenario: Field checks always visible
- **WHEN** a valid report is loaded
- **THEN** the section "Noch im Feld zu prüfen" lists every item of the report's remaining field checks and is open by default

### Requirement: Editor tells whether the report matches the open draft
The panel SHALL compare the beacon positions of the selected plan with the beacon elements of the open draft, including a drag preview, and the report grid size with the draft grid size. A report beacon SHALL match a draft beacon when `beaconMinor` is equal and both coordinates differ by at most 0.01 m. The panel SHALL say "passt zum Entwurf" only when every report beacon matches, the draft has no further beacon, and the grid sizes are equal; otherwise it SHALL say "weicht ab" with the counts of moved, missing and extra beacons, SHALL mark the figures "veraltet" and SHALL leave the weak-zone layer off by default. The panel SHALL state that changed shelves, walls and aisles are not detected.

#### Scenario: Draft equals the evaluated plan
- **GIVEN** a report for plan `A` with beacons at the positions of the draft's beacons
- **WHEN** the report is loaded
- **THEN** the panel says "passt zum Entwurf" and the layer toggle is available

#### Scenario: Beacon moved after the evaluation
- **GIVEN** a matching report and draft
- **WHEN** the operator moves one beacon by 1 m
- **THEN** the panel says "weicht ab", reports one moved beacon and marks the figures "veraltet"

#### Scenario: Drag in progress
- **GIVEN** a matching report and draft
- **WHEN** a beacon is dragged and not yet released
- **THEN** the panel already says "weicht ab"

#### Scenario: Different grid
- **GIVEN** a report with grid 40 × 60 and a draft with grid 30 × 50
- **WHEN** the report is loaded
- **THEN** the panel says "weicht ab" and names both grid sizes

### Requirement: Weak zones and critical beacons are shown as a view-only layer with a text equivalent
When the operator switches on "Schwache Zonen im Plan zeigen", the editor SHALL draw, inside the canvas transform and without pointer handling, one 1 m cell for each hot cell of the selected plan and strategy that lies inside the draft grid, shaded in three steps by wrong-aisle share (above 0.25 to below 0.5, 0.5 to below 0.75, 0.75 and above; cells at or below 0.25 are listed but not drawn) with an additional hatch on the highest step, and a ring around each draft beacon whose minor is a critical beacon of the selection. The same cells, segments and beacons SHALL be listed as text in the panel, a list entry SHALL highlight its cell or select its beacon in the editor, and the legend SHALL contain the word "simuliert". The layer SHALL NOT change the layout document, SHALL NOT be written to storage and SHALL NOT be shown in legacy (global) mode.

#### Scenario: Three steps
- **GIVEN** hot cells with wrong-aisle share 0.30, 0.60 and 0.90
- **WHEN** the layer is on
- **THEN** three cells are drawn with three different steps and only the 0.90 cell carries the hatch

#### Scenario: Cell at or below the hot-spot share
- **GIVEN** a top-ten cell with wrong-aisle share 0.20
- **WHEN** the layer is on
- **THEN** the cell appears in the text list and is not drawn

#### Scenario: Critical beacon
- **GIVEN** `criticalBeacons` containing minor 7 and a draft beacon with minor 7
- **WHEN** the layer is on
- **THEN** a ring is drawn around that beacon and the list offers "Beacon 7 auswählen", which selects the element

#### Scenario: Critical beacon missing in the draft
- **GIVEN** `criticalBeacons` containing minor 9 and no draft beacon with minor 9
- **WHEN** the list is shown
- **THEN** the entry for beacon 9 is disabled and reads "Beacon nicht im Entwurf"

#### Scenario: Cell outside the draft grid
- **GIVEN** a hot cell at x = 45 and a draft grid width of 40
- **WHEN** the layer is on
- **THEN** the cell is not drawn and the match line counts it

#### Scenario: Keyboard and screen reader
- **WHEN** the operator uses only the keyboard
- **THEN** every list entry is reachable and operable, and the status text announces the number of listed hot cells

