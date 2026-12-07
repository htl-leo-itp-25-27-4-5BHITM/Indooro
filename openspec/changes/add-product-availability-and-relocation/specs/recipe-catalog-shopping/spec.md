## ADDED Requirements

### Requirement: Recipe mappings respect product availability
The mobile recipe mapping response SHALL report an ingredient whose only resolved product is `UNAVAILABLE` with the existing status `UNAVAILABLE_IN_STORE`, no product and a German message, and SHALL drop `UNAVAILABLE` products from candidate lists before choosing between `MAPPED` and `MULTIPLE_CANDIDATES`. A `RELOCATED` mapped product SHALL be returned with its current place as `layoutCode`. No new status value SHALL be introduced.

#### Scenario: Mapped product is out of stock
- **GIVEN** an ingredient maps to product 12 which is `UNAVAILABLE`
- **WHEN** the mobile client loads the mapping status
- **THEN** the status is `UNAVAILABLE_IN_STORE`, the product is null and the message is "Produkt ist derzeit nicht verfügbar."

#### Scenario: One of two candidates is unavailable
- **GIVEN** an ingredient maps to products 12 (`UNAVAILABLE`) and 13 (available)
- **WHEN** the mapping status is computed
- **THEN** the status is `MAPPED` with product 13

#### Scenario: Mapped product was relocated
- **GIVEN** an ingredient maps to product 12 which is `RELOCATED` to `520/2/3/1`
- **WHEN** the mapping status is computed
- **THEN** the status is `MAPPED` and the product has `layoutCode` `520/2/3/1`
