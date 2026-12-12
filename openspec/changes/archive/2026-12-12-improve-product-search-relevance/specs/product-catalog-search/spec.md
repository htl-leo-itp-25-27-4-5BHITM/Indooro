## ADDED Requirements

### Requirement: Search quality is an enforced gate with per-kind floors
The system SHALL run the search quality test (demo catalogue plus the extra invented products, queries from `search-quality/queries.csv`) against a real OpenSearch index created from `products-index.json` in the backend test suite, and SHALL fail the suite when OpenSearch is unreachable and `CI` is `true`. Each query SHALL carry a kind. The test SHALL compute hit@3, strict precision@3 and mean reciprocal rank per kind, and SHALL fail when a value is lower than the committed baseline of that kind minus the stated tolerance. The query set and every report derived from it SHALL be described as self-written on a demo catalogue and SHALL NOT be presented as production relevance.

#### Scenario: A change makes a kind worse
- **GIVEN** the committed baseline for kind `synonym-multi` has hit@3 of 1.0
- **WHEN** a change to the search query or the synonym file makes one query of that kind lose its relevant product from the first three results
- **THEN** the quality test fails and names the kind, the metric and the failing query

#### Scenario: Baseline is raised deliberately
- **GIVEN** a change improves a kind
- **WHEN** the baseline file is updated in the same commit with a message explaining the improvement
- **THEN** later runs are compared with the new baseline

#### Scenario: Ranking position is pinned
- **GIVEN** a query row with a `top1` product id
- **WHEN** the query is run and a different product is ranked first
- **THEN** the query counts as a `top1` miss and lowers the MRR of its kind, even if the product is in the first three

#### Scenario: Query data is consistent
- **GIVEN** `queries.csv`, `demoproducts.ndjson` and `extra-products.ndjson`
- **WHEN** the data check runs without OpenSearch
- **THEN** every relevant id and every `top1` id exists in one of the catalogue files, every kind has at least 5 queries, and rows with three columns (old format) and four columns are both accepted

#### Scenario: OpenSearch is not reachable
- **GIVEN** no OpenSearch on the configured port
- **WHEN** the quality test runs locally
- **THEN** it is skipped, and when `CI` is `true` it fails instead of being skipped

#### Scenario: CI port is used
- **GIVEN** `SEARCH_QUALITY_PORT` is not set and `STORE_ISOLATION_OPENSEARCH_PORT` is `9200`
- **WHEN** the quality test resolves the port
- **THEN** it connects to port 9200

### Requirement: German compound words in a query match their parts
The system SHALL support matching German compound words through a curated word list (`opensearch/compound_words_de.txt`) and a separate name subfield `name.compound`, so that a compound in the query finds products that name its parts and a part in the query finds a product that names the compound. The compound clause SHALL be included in the product search only when the active index mapping contains `name.compound`, and its boost SHALL be lower than the boost of a whole-word match on `name`.

#### Scenario: Compound query finds separate words
- **GIVEN** an index created from the repository mapping containing "Schokolade Vollmilch 100g" and the word list containing `vollmilch` and `schokolade`
- **WHEN** a client searches for "Vollmilchschokolade"
- **THEN** the product is within the first three results

#### Scenario: Part query finds a compound
- **GIVEN** a product "Mineralwasser still 1,5L" and the word list containing `mineral` and `wasser`
- **WHEN** a client searches for "wasser"
- **THEN** the product is returned and ranks above a product that matches only through the character n-gram subfield `name.parts`

#### Scenario: Old index without the subfield
- **GIVEN** the active index mapping has no `name.compound`
- **WHEN** a client searches
- **THEN** the query contains no clause on `name.compound`, the search succeeds, and the other clauses are unchanged

#### Scenario: Word list entry is not normalised
- **GIVEN** `compound_words_de.txt` contains "Käse" with an umlaut
- **WHEN** the index definition is built
- **THEN** the injected word is `kase`, matching the analyzer chain, and a blank or comment line is ignored

### Requirement: Category intent reorders results but never widens them
The system SHALL derive a category hint from the query by comparing normalised query words with the words of the category names, and SHALL boost products whose `layoutCode` starts with a matched category code. The boost SHALL be added outside the set of required text matches, so a product is returned only when it also matches the text query. If categories cannot be read, the search SHALL continue without a hint.

#### Scenario: Shelf-mates of the category rank higher
- **GIVEN** category `430` named "Teigwaren & Nudeln" and two products that match the query "nudeln" with the same text score, one with layout code `430/1/1/1` and one with `310/1/1/1`
- **WHEN** a client searches for "nudeln"
- **THEN** the product with layout code `430/1/1/1` ranks first

#### Scenario: Category alone does not add results
- **GIVEN** category `430` named "Teigwaren & Nudeln" and a product "Zahnpasta" with layout code `430/9/1/1`
- **WHEN** a client searches for "nudeln"
- **THEN** "Zahnpasta" is not returned

#### Scenario: Category index fails
- **GIVEN** reading the categories throws an `IOException`
- **WHEN** a client searches for "nudeln"
- **THEN** the response is the normal text result without a category boost and the status is 200

#### Scenario: No matching category
- **GIVEN** a query word that matches no category name word
- **WHEN** the query is built
- **THEN** the query contains no category clause

#### Scenario: Store scope is unchanged
- **GIVEN** products of two stores in the index
- **WHEN** a client searches with `storeCode` of one store and the category hint matches
- **THEN** only documents of that store are returned, as before

### Requirement: Search response contract stays unchanged by relevance work
The system SHALL keep the response of `GET /api/products/search` as a list of product documents with the existing fields and the existing size clamp, whatever ranking and analysis changes are made.

#### Scenario: Response fields
- **GIVEN** a search that matches a product
- **WHEN** the response is read
- **THEN** each element has `id`, `name`, `price`, `layoutCode`, `storeId` and `storeCode` as before and no new field
