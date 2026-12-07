## ADDED Requirements

### Requirement: Punctuation at the edge of a query term does not prevent compound matching
The product search SHALL ignore leading and trailing characters that are neither letters nor digits (for example `, . ; : ! ? ( ) " '`) of each query term when it decides whether the term is a splittable compound, and SHALL use the term without them as the unit of the part-wise compound clause. Characters inside a term SHALL NOT be changed by this rule. A term that consists only of such characters SHALL be ignored for the compound clause. A query without edge punctuation SHALL be built exactly as before this requirement.

#### Scenario: Trailing comma
- **GIVEN** the word list contains `erdbeer` and `joghurt`
- **WHEN** a client searches for "Erdbeerjoghurt,"
- **THEN** the compound clause requires one match for `erdbeer` and one for `joghurt` (the same as for "Erdbeerjoghurt")
- **AND** the clause on `name.compound` is not the single-match fallback

#### Scenario: Other edge punctuation
- **GIVEN** the word list contains `erdbeer` and `joghurt`
- **WHEN** a client searches for "(Erdbeerjoghurt)", "\"Erdbeerjoghurt\"", "Erdbeerjoghurt?" or "Erdbeerjoghurt."
- **THEN** each query gives the units `erdbeer` and `joghurt`

#### Scenario: Compound with attached punctuation next to other words
- **GIVEN** the word list contains `erdbeer` and `joghurt`
- **WHEN** a client searches for "Erdbeerjoghurt, 500g"
- **THEN** the units are `erdbeer`, `joghurt` and `500g`, in this order

#### Scenario: Punctuation only
- **WHEN** a client searches for "Milch ... Erdbeerjoghurt"
- **THEN** the term `...` produces no unit and the units are `Milch`, `erdbeer`, `joghurt`

#### Scenario: Typographic quotes and ellipsis
- **GIVEN** the word list contains `erdbeer` and `joghurt`
- **WHEN** a client searches for "„Erdbeerjoghurt“" or "Erdbeerjoghurt…"
- **THEN** each query gives the units `erdbeer` and `joghurt`

#### Scenario: Other clauses keep the query text
- **WHEN** a client searches for "Erdbeerjoghurt,"
- **THEN** the exact-name clause on `name.keyword` and the other text clauses still use the text "Erdbeerjoghurt," unchanged

#### Scenario: Interior characters stay
- **WHEN** a client searches for "Erdbeer.Joghurt"
- **THEN** the term is not changed by this rule and, as before, is not split

#### Scenario: One part is still not enough
- **GIVEN** an index created from the repository mapping containing "S-BUDGET Joghurt Erdbeer 500g", "Erdbeeren 250g" and "S-BUDGET Joghurt 500g"
- **WHEN** a client searches for "Erdbeerjoghurt,"
- **THEN** "S-BUDGET Joghurt Erdbeer 500g" is within the first three results
