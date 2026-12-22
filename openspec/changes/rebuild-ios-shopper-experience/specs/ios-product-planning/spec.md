# ios-product-planning delta

## RENAMED Requirements

- FROM: `### Requirement: Planning tab structure is fixed`
- TO: `### Requirement: Search tab structure is fixed`
- FROM: `### Requirement: Category shortcuts browse by layout-code prefix`
- TO: `### Requirement: Categories come from the shelves of the active floor plan`

## MODIFIED Requirements

### Requirement: Search tab structure is fixed
The „Suchen“ tab SHALL show the store name as header (tapping it opens the store picker), the title „Suchen“ and the search field „Was möchtest du kaufen?“ with a clear button. Below them it SHALL show: the hint „Gib mindestens 3 Zeichen ein.“ WHILE the trimmed text has one or two characters; the search results WHILE it has more; the open category WHILE the field is empty and a category is selected; otherwise the list „Kategorien“. WHEN the active store changes, the text and the category SHALL be cleared.

#### Scenario: Tab opens without discovery
- **GIVEN** no search text and no selected category
- **WHEN** the „Suchen“ tab is shown
- **THEN** the categories of the active floor plan are listed

#### Scenario: Floor plan without categories
- **GIVEN** no shelf of the floor plan has a label and a category
- **WHEN** the „Suchen“ tab is shown
- **THEN** it shows „Suche nach einem Produkt, zum Beispiel Milch.“

### Requirement: Free-text product search starts after three characters
WHEN the trimmed search text in the „Suchen“ tab has more than two characters, the iOS app SHALL clear any selected category and request `GET /products/search` with `size=80` and the active store. WHEN the trimmed text has two or fewer characters and no category is selected, the app SHALL clear the results. Submitting the field SHALL only dismiss the keyboard.

#### Scenario: Customer types „mi“
- **GIVEN** the search field is empty
- **WHEN** the customer types „mi“
- **THEN** no request is sent and „Gib mindestens 3 Zeichen ein.“ is shown

#### Scenario: Customer types „milch“
- **GIVEN** a category is selected
- **WHEN** the customer types „milch“
- **THEN** the category selection is cleared and a search with `q=milch&size=80` is sent

### Requirement: Search results are sorted and actionable
The results SHALL be sorted by product name using localized case-insensitive comparison and headed „1 Treffer“ or „<n> Treffer“. Each row SHALL show the product name, the location in the store (see `ios-store-map-experience`, „Shelf location is described in customer words“) or „ohne Standort im Markt“, and the price in EUR formatted for `de_AT`. Tapping the row SHALL show the product on the map. The row SHALL offer „Einplanen“ WHILE the product is not an open item of the selected list and otherwise „Eins weniger“, the planned quantity and „Noch eins“. WHILE a request is running the tab SHALL show „Produkte werden gesucht …“, WHEN the request failed „Suche nicht möglich“ with the error message and „Erneut versuchen“, and WHEN no products match „Keine Treffer für „<text>““ or, in a category, „Keine Produkte in diesem Bereich“.

#### Scenario: Product is already planned
- **GIVEN** „Vollmilch“ is an open item of the selected list with quantity 2
- **WHEN** it appears in the results
- **THEN** the row shows „Eins weniger“, 2 and „Noch eins“

#### Scenario: Customer navigates to a result
- **GIVEN** a result row is visible
- **WHEN** the customer taps it
- **THEN** the map shows the product and the search text and results remain in the „Suchen“ tab

#### Scenario: Backend returns an error
- **GIVEN** `GET /products/search` returns HTTP 500
- **WHEN** the customer searches „milch“
- **THEN** the tab shows „Suche nicht möglich“ and „Erneut versuchen“ instead of „Keine Treffer“

#### Scenario: Retry after failure
- **GIVEN** „Suche nicht möglich“ is shown
- **WHEN** the customer taps „Erneut versuchen“
- **THEN** the same search is sent again

### Requirement: Categories come from the shelves of the active floor plan
The category list SHALL contain one entry per product area of the shelves of the active floor plan that have a category code, sorted by name. WHEN a category is selected, the app SHALL request `GET /products?size=500` with the active store, SHALL keep only products whose `layoutCode` equals one of the category codes of that area or starts with `<code>/`, and SHALL offer „Alle Kategorien“ to go back.

#### Scenario: Customer selects a category
- **GIVEN** the area „Milchprodukte“ has the shelf codes `520/1` and `520/2` and the catalog contains `520/1/1/1` and `310/1/1/1`
- **WHEN** the customer selects „Milchprodukte“
- **THEN** only the product with `520/1/1/1` is listed

#### Scenario: Customer goes back
- **GIVEN** a category is open
- **WHEN** the customer taps „Alle Kategorien“
- **THEN** the category list is shown again

### Requirement: Certification filter applies to category browsing
WHILE a category is open, the „Suchen“ tab SHALL filter its results with the picker „Kennzeichnung“ offering „Alle“ (default), „Bio“ (names containing „bio“) and „Demeter“ (names containing „demeter“), using case- and diacritic-insensitive matching. The filter SHALL return to „Alle“ when the category changes and SHALL NOT apply to free-text search results.

#### Scenario: Bio filter selected
- **GIVEN** category results contain „Bio Joghurt“ and „Joghurt Natur“
- **WHEN** the customer selects „Bio“
- **THEN** only „Bio Joghurt“ is listed

## REMOVED Requirements

### Requirement: Contextual quick searches depend on the selected category

**Reason**: The static „Passt gut dazu“ chips were deliberately removed from the search screen.

**Migration**: The customer types into the search field or opens a category of the store.

### Requirement: Planned items preview the selected list

**Reason**: The „Schon geplant“ preview was deliberately removed from the search screen.

**Migration**: The selected list is the „Einkauf“ tab; search results show the planned quantity of each product.
