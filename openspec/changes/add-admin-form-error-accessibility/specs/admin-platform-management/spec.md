## ADDED Requirements

### Requirement: Beacon, product and category form errors are tied to their field
When a save of the beacon form, the product form or the category form fails with field-specific errors, each affected input SHALL carry `aria-invalid="true"` and `aria-describedby` pointing at the element that holds its message, fields without an error SHALL carry neither attribute, the per-field messages SHALL NOT be live regions, the form SHALL show exactly one live region (its summary), and keyboard focus SHALL move to the first invalid field in document order. An error that concerns several fields together (beacon UUID, Major and Minor identity) SHALL be referenced by all fields it concerns. A server field error whose key matches no field of the form SHALL appear in the summary text. The category form SHALL validate its code and name per field and SHALL NOT rely on the browser's native validation bubble.

#### Scenario: Beacon code missing
- **GIVEN** the beacon form with an empty Beacon-Code and a valid UUID
- **WHEN** the person submits
- **THEN** the Beacon-Code input has `aria-invalid="true"` and `aria-describedby` naming the element with "Beacon-Code ist erforderlich.", it has focus, and the UUID input has neither attribute

#### Scenario: Identity error concerns three fields
- **GIVEN** the beacon form with Major filled and Minor empty
- **WHEN** the person submits
- **THEN** the UUID, Major and Minor inputs each have `aria-invalid="true"` and an `aria-describedby` that contains the id of the element with "Major und Minor müssen gemeinsam gesetzt oder leer sein.", and the first of them in document order has focus

#### Scenario: Exactly one live region
- **GIVEN** the beacon form with three invalid fields
- **WHEN** the person submits
- **THEN** exactly one element with role `alert` is inside the form section and its text is "Bitte 3 Felder prüfen."

#### Scenario: Server rejects a product field
- **GIVEN** the product form and a server answer with a field error on `name`
- **WHEN** the save fails
- **THEN** the Name input has `aria-invalid="true"`, its `aria-describedby` target contains the server message, the Name input has focus and the other inputs have neither attribute

#### Scenario: Unknown server field key
- **GIVEN** the product form and a server answer with field errors on `name` and on `storeId`, and no input for `storeId`
- **WHEN** the save fails
- **THEN** the summary text contains the `storeId` message and the Name input is marked invalid

#### Scenario: Category code out of range
- **GIVEN** the category form with code 1000 and a name
- **WHEN** the person submits
- **THEN** no request is sent, the code input has `aria-invalid="true"` with the message "Kategorie-Code muss eine ganze Zahl von 1 bis 999 sein.", the name input has neither attribute and no browser validation bubble is needed

#### Scenario: Category code already exists
- **GIVEN** the category form for a new category and an existing category with code 310
- **WHEN** the person submits code 310
- **THEN** the code input is marked invalid with the existing "existiert bereits" text, the summary shows the same text and the name input keeps its value

#### Scenario: Server error without a field
- **GIVEN** any of the three forms and a 503 answer
- **WHEN** the save fails
- **THEN** the summary shows the existing server message, no input is marked invalid and focus is not moved

#### Scenario: No second focus steal
- **GIVEN** the first invalid field has focus and the person moves to another field
- **WHEN** the form re-renders without a new submit
- **THEN** focus stays where the person put it
