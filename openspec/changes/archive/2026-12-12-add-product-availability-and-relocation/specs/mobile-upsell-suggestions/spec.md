## ADDED Requirements

### Requirement: Unavailable products are not suggested
The backend SHALL NOT return a product with `availability` `UNAVAILABLE` as an upsell suggestion, in single-product suggestions and in shopping-session plans, and SHALL NOT pass it to AI ranking. A `RELOCATED` product MAY be suggested and SHALL be returned with its current place as `layoutCode`. A checked product that is unavailable SHALL still be resolved as the trigger of a suggestion.

#### Scenario: Out-of-stock candidate
- **GIVEN** the best-ranked candidate of a store is `UNAVAILABLE`
- **WHEN** suggestions are requested
- **THEN** the candidate is absent from the candidate set and from the response

#### Scenario: Relocated candidate
- **GIVEN** a candidate is `RELOCATED` to `520/2/3/1`
- **WHEN** it is suggested
- **THEN** the suggestion carries `layoutCode` `520/2/3/1`

#### Scenario: Checked product is unavailable
- **GIVEN** the shopper just completed product 12 which is now `UNAVAILABLE`
- **WHEN** suggestions are requested for it
- **THEN** the request is processed as for an available product and product 12 is not in the suggestions
