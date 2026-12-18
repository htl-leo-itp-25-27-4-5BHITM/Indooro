## ADDED Requirements

### Requirement: Product documents may carry a stable product key
A product document SHALL support an optional `productKey` that identifies the product within its store across imports, independent of the integer product id. The key SHALL be either a GTIN of 8, 12, 13 or 14 digits with a valid GS1 check digit, stored in its canonical 14-digit form, or a retailer article number of 1 to 40 characters from letters, digits, `.`, `_`, `/` and `-`, stored in upper case. The product id SHALL remain the primary identifier and the document id.

#### Scenario: GTIN is canonicalised
- **GIVEN** a product row with key `4006381333931` (valid EAN-13)
- **WHEN** the product is stored
- **THEN** the document carries `productKey` `04006381333931` and the product id is unchanged

#### Scenario: UPC-A and EAN-13 spellings are the same key
- **GIVEN** a stored product with key `4006381333931`
- **WHEN** another row names `04006381333931`
- **THEN** both spellings normalise to the same canonical key

#### Scenario: Wrong check digit
- **GIVEN** a row with the 13-digit key `4006381333932`
- **WHEN** the key is validated
- **THEN** the row is rejected with reason `KEY_CHECKDIGIT` and nothing is stored

#### Scenario: Retailer article number keeps leading zeros
- **GIVEN** a row with the 6-digit key `001234`
- **WHEN** the key is validated
- **THEN** it is accepted as a retailer key and stored as `001234`

#### Scenario: Products without key keep working
- **GIVEN** an existing product document without `productKey`
- **WHEN** it is read, searched or shown in the app
- **THEN** behaviour is unchanged

### Requirement: Product keys are unique within a store
The system SHALL allow at most one product per store for a given canonical `productKey`. The same key MAY exist in different stores. Writes that would give a second product of the same store the same key SHALL be refused with reason `KEY_CONFLICT`.

#### Scenario: Same key in two stores
- **GIVEN** store A holds product 1 with key `04006381333931`
- **WHEN** store B saves product 1 or 7 with the same key
- **THEN** the write succeeds

#### Scenario: Second product with the same key in one store
- **GIVEN** store A holds product 1 with key `04006381333931`
- **WHEN** an admin saves product 2 of store A with the same key
- **THEN** the single upsert answers 409 `KEY_CONFLICT` and in a bulk request the row is `failed` with that reason, while other rows are written

#### Scenario: Key attribute is searchable only by exact match
- **GIVEN** the product index mapping
- **WHEN** the mapping is inspected
- **THEN** `productKey` is a `keyword` field
