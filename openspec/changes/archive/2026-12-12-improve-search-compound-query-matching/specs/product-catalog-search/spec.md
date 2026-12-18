## ADDED Requirements

### Requirement: Compound query terms must match all of their parts
When a query term can be split completely into at least two words of the curated compound word list (`opensearch/compound_words_de.txt`), the product search SHALL require every part to match in the product name through the subfield `name.compound`, in any order, instead of accepting a match on a single part. The part-wise clause SHALL be used only when the active index mapping contains `name.compound`, its boost SHALL be lower than the boost of a whole-word match on `name`, and splitting SHALL be deterministic and bounded. A query without a splittable term SHALL be built exactly as before this requirement. A failure of the splitter SHALL NOT fail the search.

#### Scenario: One part is not enough
- **GIVEN** an index created from the repository mapping containing "S-BUDGET Joghurt Erdbeer 500g", "Erdbeeren 250g" and "S-BUDGET Joghurt 500g", and the word list containing `erdbeer` and `joghurt`
- **WHEN** a client searches for "Erdbeerjoghurt"
- **THEN** "S-BUDGET Joghurt Erdbeer 500g" is within the first three results
- **AND** the request contains a clause on `name.compound` with one required match for `erdbeer` and one for `joghurt`

#### Scenario: Order of the parts does not matter
- **GIVEN** a product "Schokolade Vollmilch 100g" and the word list containing `vollmilch` and `schokolade`
- **WHEN** a client searches for "Vollmilchschokolade"
- **THEN** the product is within the first three results

#### Scenario: Query without a splittable term is unchanged
- **GIVEN** the query "milch 1l"
- **WHEN** the request is built
- **THEN** it contains the single `name.compound` match of boost 2 and no part-wise clause, identical to the request before this change

#### Scenario: Term only partly covered by the word list
- **GIVEN** the word list containing `erdbeer` but not `xyzquark`
- **WHEN** a client searches for "Erdbeerxyzquark"
- **THEN** the term is not split and the request is built with the single `name.compound` match

#### Scenario: Old index without the subfield
- **GIVEN** the active index mapping has no `name.compound`
- **WHEN** a client searches for "Erdbeerjoghurt"
- **THEN** the request contains no clause on `name.compound` and the search succeeds

#### Scenario: Splitter failure
- **GIVEN** the word list cannot be read
- **WHEN** a client searches for "Erdbeerjoghurt"
- **THEN** the search succeeds with the single `name.compound` match and one warning is logged
