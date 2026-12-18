## ADDED Requirements

### Requirement: Compound word list parts come from reviewed catalogue evidence

The compound word list `opensearch/compound_words_de.txt` SHALL contain exactly the union of the parts of the reviewed fixture `search-quality/compound-parts.csv`, every part SHALL be a normalised word of 4 to 15 letters, every fixture token SHALL occur in the committed demo catalogue, the invented extra products or the `compound-query` rows of `queries.csv`, and for every committed catalogue name the index decompounder SHALL NOT emit a sub-word that is not a part of that token's fixture line. The list SHALL NOT be built from or contain an external dictionary.

#### Scenario: Listed word without evidence
- **GIVEN** `compound_words_de.txt` contains a word that is a part of no fixture line
- **WHEN** the word list test runs
- **THEN** the test fails and names the word

#### Scenario: Accidental sub-word in a product name
- **GIVEN** a listed word that occurs inside a catalogue name token of 8 or more letters but is not a part of that token's fixture line
- **WHEN** the over-splitting test runs
- **THEN** the test fails and names the token and the sub-word

#### Scenario: Fixture token missing from the catalogue
- **GIVEN** a fixture line whose token is neither a catalogue name token nor a `compound-query` row
- **WHEN** the word list test runs
- **THEN** the test fails and names the line

### Requirement: Common product compounds are found by their parts

For compounds of the committed demo catalogue whose parts are in the word list, a query consisting of one part SHALL match the product through the subfield `name.compound`, and a query consisting of the compound SHALL be split by `CompoundQuerySplitter` into the same parts as the index. A word list change SHALL NOT lower any per-kind floor of `search-quality/baseline.json` and SHALL take effect on an index only after that index is created (reindex).

#### Scenario: Part query reaches name.compound
- **GIVEN** an index created from the repository mapping and the product "SPAR Mineralwasser still 0,5L"
- **WHEN** `_analyze` is called on `name.compound` for the text "Mineralwasser"
- **THEN** the tokens include `mineral` and `wasser` (after folding and stemming)

#### Scenario: Compound query is split like the index
- **GIVEN** the committed word list
- **WHEN** `CompoundQuerySplitter.split("Mineralwasser")` is called
- **THEN** the result is `mineral`, `wasser`

#### Scenario: Quality floors hold
- **GIVEN** the committed `baseline.json` and the extended word list
- **WHEN** `SearchQualityTest` runs against OpenSearch
- **THEN** no metric of any kind or of the global block is below its floor minus tolerance, and the existing rows `wasser`, `mineralwasser`, `Erdbeerjoghurt` keep their relevant products in the top 3

#### Scenario: Existing index keeps the old list
- **GIVEN** an index created before the change
- **WHEN** the word list file changes
- **THEN** that index is unchanged until a new index version is created and activated

#### Scenario: Perf gate is not loosened
- **GIVEN** the committed `perf/budgets.json` with `search.analyze.demo.tokens.compound` max 798
- **WHEN** the extended word list is indexed and `SearchIndexWorkBenchmarkTest` runs against OpenSearch
- **THEN** the measured value is at most 798 and `budgets.json` is unchanged by this change

#### Scenario: Previously unsplittable compound is split
- **GIVEN** the extended word list
- **WHEN** `CompoundQuerySplitterTest` runs
- **THEN** `Mineralwasser` is asserted as split and a real term with a part shorter than 4 letters is still asserted as not split
