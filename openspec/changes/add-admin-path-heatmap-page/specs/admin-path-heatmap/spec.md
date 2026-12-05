## ADDED Requirements

### Requirement: Heat map page access

The admin UI SHALL provide the page `/admin/next/stores/heatmap/?storeId=<id>` for the roles `admin`, `region-manager` and `store-manager`. A `store-manager` MUST only reach it for the store of their own scope, and a request without `storeId` MUST be refused. Other roles MUST see the existing "Zugriff verweigert" state. The store detail page SHALL link to it.

#### Scenario: Store manager of the own store

- **GIVEN** a store manager whose scope store is `store-1`
- **WHEN** the path `/admin/next/stores/heatmap/` is checked with `storeId` `store-1`
- **THEN** access is `allowed`

#### Scenario: Store manager of another store or without store

- **WHEN** the path is checked for a store manager with `storeId` `store-2` (scope `store-1`) or without `storeId`
- **THEN** access is `forbidden`

#### Scenario: Region manager and admin

- **WHEN** the path is checked for `admin` or `region-manager` with any `storeId`
- **THEN** access is `allowed`; the backend still checks store access and a 403 shows the forbidden state

#### Scenario: Link from the store detail page

- **WHEN** the store detail page of a store is rendered
- **THEN** it contains a link "Laufwege" to `/admin/next/stores/heatmap/?storeId=<id>` with the id URL-encoded

### Requirement: Heat layer over the current layout

The page SHALL load the current layout of the store (`GET /api/stores/{storeId}/layout/current`) and the heat map of closed weeks (`GET /api/stores/{storeId}/path-analytics/heatmap` with `from` and `to`), and SHALL draw each published cell `[x, y]` as one unit square at `(x, y)` in the layout coordinate frame, in one of at most five sequential classes, over a light drawing of the layout elements. A cell outside the current layout grid (`x >= floor(width)` or `y >= floor(height)`) MUST NOT be drawn and MUST be counted in a visible note. Colour MUST NOT be the only carrier of the value: the legend SHALL state the numeric limits of each class and the page SHALL offer the highest cells as text with their coordinates and counts.

#### Scenario: Cells are placed in layout coordinates

- **GIVEN** a layout with grid 40 by 60 and a heat map whose `rangeCells` contain `[5, 7]` with 12
- **WHEN** the page renders
- **THEN** one square of side 1 is drawn at x 5, y 7 (covering 5 to 6 and 7 to 8) in the class of the value 12

#### Scenario: Cell outside the grid

- **GIVEN** the current layout grid is 40 by 60 and the response contains `[45, 3]`
- **WHEN** the page renders
- **THEN** that cell is not drawn and the note states that one cell lies outside the current layout

#### Scenario: Classes and legend

- **GIVEN** published cell counts from 10 to 90
- **WHEN** the page renders
- **THEN** the legend lists the class limits as numbers, every drawn cell belongs to exactly one class, and the lowest class starts at the smallest published value

#### Scenario: Text alternative

- **WHEN** the heat map has published cells
- **THEN** the page lists at most ten cells with the highest counts as a table with columns cell (x, y) and "Läufe durch diese Zelle", sorted descending, ties by y then x

#### Scenario: No layout

- **GIVEN** the layout request fails with 404 or returns a document without `gridSize`
- **WHEN** the page renders
- **THEN** it shows an error state with a retry action and draws no cells

### Requirement: Wording and the figure's meaning

The page MUST label the figure "Läufe durch diese Zelle" (walks through this cell) and MUST state in a fixed note that a count is the number of walks that touched the cell, that one device can contribute more than one walk, and that cells with too few walks are not shown. The page MUST NOT use the words "Personen", "Besucher", "Kunden", "Nutzer" or "Geräte" for a count, and MUST NOT show any figure as a number of people.

#### Scenario: Labels

- **WHEN** the page renders a heat map with published cells
- **THEN** every count label, legend title and table header uses "Läufe", and the fixed note is present

#### Scenario: Wording test

- **WHEN** the unit tests collect every user-visible string produced by `admin-ui/src/pathHeatmap.ts`
- **THEN** none contains the words "Personen", "Besucher", "Kunden", "Nutzer" or "Geräte" in a count label

### Requirement: Page never weakens the server's k-anonymity

The page SHALL display only values returned by the server for the requested range, SHALL show a week with `suppressed` true as "zu wenige Läufe für eine Anzeige" without numbers, and MUST NOT compute sums, differences or comparisons of published values, MUST NOT request or display the current open week, and MUST NOT persist, export or put counts into the URL. A range is limited to 26 closed weeks; the page SHALL compute `to` as the last closed week and MUST NOT offer a range that includes the current week.

#### Scenario: Suppressed week

- **GIVEN** a single week is selected and the response marks it `suppressed` true
- **WHEN** the page renders
- **THEN** it shows the text "zu wenige Läufe für eine Anzeige", draws no cells and shows no number

#### Scenario: Range uses the server sum

- **GIVEN** week A has cell `[5,5]` 12 and week B 4, and `rangeCells` has `[5,5]` 12
- **WHEN** the range A to B is shown
- **THEN** the cell is drawn and listed with 12, and no 16 or 4 appears anywhere on the page

#### Scenario: Closed weeks only

- **GIVEN** today is Wednesday 2026-12-09 (UTC)
- **WHEN** the page requests "last 4 weeks"
- **THEN** `to` is the Sunday 2026-12-06 or earlier and no requested date lies in the week starting 2026-12-07

#### Scenario: Nothing is stored

- **WHEN** the page has loaded a heat map and is closed
- **THEN** no counts remain in `localStorage`, `sessionStorage` or the URL

### Requirement: States and honest empty data

The page SHALL show loading, error (with retry), forbidden (403), session expired (401) and empty states, and MUST distinguish "no walks recorded or all below the threshold" from an error. The empty state SHALL NOT claim that nobody walked through the store.

#### Scenario: Empty response

- **GIVEN** the response contains no published cells for the range
- **WHEN** the page renders
- **THEN** it shows "Für diesen Zeitraum liegen keine anzeigbaren Daten vor" with the reason that either no walks were received or all cells are below the threshold, and draws only the layout

#### Scenario: Forbidden

- **WHEN** the heat map request answers 403
- **THEN** the page shows "Zugriff verweigert" and no cells

#### Scenario: Server error

- **WHEN** the heat map request answers 500
- **THEN** the page shows an error with a retry action and keeps the layout drawing without cells
