## Context

`OpenSearchService.searchProducts(query, size, storeId, storeCode)` builds one `bool` query with eight `should` clauses and `minimumShouldMatch 1`, plus store filters from `applyReadScope`:

| # | Clause | Field | Boost |
|---|---|---|---|
| 1 | `term` exact name | `name.keyword` | 10 |
| 2 | `match_phrase` | `name` | 6 |
| 3 | `match` all words (`And`) | `name` | 4 |
| 4 | `match` all words | `name.prefix` (only if mapping has it) | 3 |
| 5 | `match` fuzzy AUTO, `prefixLength 1`, `And` | `name` | 1.5 |
| 6 | `match` all words | `name.parts` (only if mapping has it) | 1 |
| 6b | `match` `Or`, `minimumShouldMatch 75%` | `name` | 0.6 |
| 7 | `term` | `layoutCode` | 6 |

`name` is indexed with `de_name` (whitespace, lowercase, `word_delimiter_graph`, `german_normalization`, `asciifolding`, light German stemmer) and searched with `de_name_search` (standard tokenizer, lowercase, `german_normalization`, `de_synonyms`, `asciifolding`, stemmer). The guard `nameSubfieldsAvailable()` reads the live mapping (cached 60 s, `NAME_SUBFIELD_CACHE_NANOS`) so an old index without the subfields still works.

Product documents hold `id`, `name`, `price`, `layoutCode`, `storeId`, `storeCode`. The category code is the first segment of `layoutCode` (`310/1/1/1`). Category names are in the category index (`Category.categoryCode`, `Category.categoryName`), read with `CategoryRepository.findAll(size)` and `CategoryService`.

The unit tests of the query mock `OpenSearchClient`, so they cannot show a ranking. Two tests use a real index: `StoreIsolationOpenSearchIntegrationTest` (store scope, port from `STORE_ISOLATION_OPENSEARCH_PORT`, default 9201, CI 9200, skipped locally when unreachable and a failure when `CI=true`) and `SearchQualityTest` (ranking quality, own index `products_quality_test`, port from `SEARCH_QUALITY_PORT`, default 9201, always skipped when unreachable, threshold only through `SEARCH_QUALITY_MIN_HIT`). `SearchQualityTest` loads `../../demoproducts.ndjson` (153 products; the file is shared with `scripts/orchestrator.js`, `convert_to_ndjson.py`, `ProductReindexIntegrationTest` and docs) and `queries.csv`, computes hit@3 (share of queries with a relevant product in the first three), strict precision@3, and hit@3 per `kind`, and writes `target/search-quality-report.txt`. Last recorded result in the archived change: hit@3 1.000 (83/83).

## Goals / Non-Goals

Goals:
- An enforced, per-kind way to say whether a search change made results better or worse (the existing `SearchQualityTest`, made a CI gate and harder).
- Close the two measurable gaps (query-side compounds, category intent) without changing the response contract.
- Keep every change reversible by index version (old alias target stays).

Non-goals:
- A second judgement format, semantic search, learning to rank, real user logs, new product fields, English, admin search, UI changes, production relevance claims.

## Decisions

### D1. Extend the existing quality test; do not start a second format

Changes to `SearchQualityTest` and its resources, all in `backend/indooro_server/src/test/`:

- Port: `configuredPort()` reads `SEARCH_QUALITY_PORT`, then `STORE_ISOLATION_OPENSEARCH_PORT`, then 9201. CI then reaches its service container on 9200 without a workflow change.
- Unreachable OpenSearch: skip locally as today, fail when `CI=true` (copy of the rule in `StoreIsolationOpenSearchIntegrationTest.requireOpenSearch`). A guard test, `SearchQualityTest` cannot be silently skipped in CI.
- Metrics: move the arithmetic into a pure class `SearchQualityMetrics` (hit@3, strict precision@3, MRR with the first relevant product within the first 10 results, per kind), unit tested without OpenSearch. MRR: `1/rank` of the first relevant product, 0 when absent. For queries with a `top1` id, add `top1Hit` (that id is first).
- Gate: `search-quality/baseline.json`: `{"origin": "demo-catalogue, self-written queries", "tolerance": 0.02, "global": {"hitAt3": 0.0}, "kinds": {"typo": {"hitAt3": 0.0, "mrr": 0.0}}}`. Values are measured by the first run on the unchanged search (task 2.2), never typed by hand. The test fails when a kind falls below its baseline minus tolerance. `SEARCH_QUALITY_MIN_HIT` stays as an extra global minimum.
- Queries: new kinds appended to `queries.csv`, optional 4th column `top1` (existing rows keep three columns; the loader accepts 3 or 4). Kinds and what each pins (store scope stays with `StoreIsolationOpenSearchIntegrationTest`):

| kind | example | pins |
|---|---|---|
| `compound-query` | `Vollmilchschokolade` finds "Schokolade Vollmilch ..." | D3 |
| `category` | `nudeln` has a `Teigwaren & Nudeln` product first although another product also matches | D4 |
| `synonym-multi` | `haltbare milch`, `wc papier` | multi-word synonym groups |
| `typo-first` | `Mutella`, error in the first letter | records the `prefixLength 1` behavior (a miss is an accepted, documented limitation, not necessarily a fix) |
| `ranking` | `nutella` has the exact product first (`top1`) | boosts 10/6/4 stay ahead of fuzzy/parts |

  At least 5 queries per new kind, about 30 new in total. The existing 83 queries are not edited.
- Extra products: `search-quality/extra-products.ndjson`, invented German product names with ids from 9001 and `layoutCode` values using codes of `app/assets/data/categories.json`, loaded after the demo catalogue. Needed because the demo catalogue may lack compound or category cases. No real retailer file is copied.

Alternatives: (a) a second, graded judgement format with nDCG (rejected: duplicates the working CSV and loader; MRR and `top1` give the ranking signal at much lower cost); (b) mock-only query tests (status quo for structure, cannot see ranking); (c) OpenSearch `_rank_eval` API (rejected as primary, could cross-check later); (d) real retailer catalogue or shopper logs (not available, data limits).

The queries are written by the implementing session from product wording, not by shoppers. They are evidence of "does not regress", not of "is good for users". The report and the spec say so.

### D2. Index, scope, rollout of the test

`SearchQualityTest` keeps its own index `products_quality_test` (`QualityIndexProfile`) and never touches `products`. The baseline is per kind and recorded together with the number of queries per kind; a kind with fewer than 5 queries fails the data check (`SearchQualityMetricsTest` reads the CSV).

### D3. Query-side compounds with a curated decompounder in an own subfield

New filter in `products-index.json`:

```json
"de_decompound": {
  "type": "dictionary_decompounder",
  "word_list": [],
  "min_word_size": 8, "min_subword_size": 4, "max_subword_size": 15,
  "only_longest_match": false
}
```

`word_list` is injected from `opensearch/compound_words_de.txt` (one word per line, `#` comments, normalised like the synonyms: lowercase, umlauts folded) by a new `ProductIndexDefinition.injectCompoundWords`, analogous to `injectSynonyms`. New analyzers `de_compound_index` and `de_compound_search`, both: standard or whitespace tokenizer (as `de_name`/`de_name_search`), `lowercase`, `german_normalization`, `de_fold`, `de_decompound`, `de_stem`. New subfield `name.compound` (analyzer `de_compound_index`, search analyzer `de_compound_search`). New clause 6c: `match` on `name.compound`, operator `And`, boost 2.

Effect: "Mineralwasser" indexes `mineralwasser`, `mineral`, `wasser`; the query "Vollmilchschokolade" becomes `vollmilchschokolade`, `vollmilch`, `milch`, `schokolade` and finds "Schokolade Vollmilch". Sub-word tokens share the position of the compound, so with operator `And` several words in one query still all have to match (one position per word).

Why an own subfield and not the existing analyzers: the existing `de_name` chain, `name.keyword`, `name.prefix` and `name.parts` stay byte-identical, so the baseline of D1 for old behavior is a true baseline and a rollback is only "remove the clause". Boost 2 puts it between `name.parts` (1) and `name.prefix` (3): a whole-word match must stay ahead of a part match.

Alternatives: hyphenation decompounder (rejected: needs an external FOP hyphenation XML, licence and a binary asset to review); decompounder inside `de_name_search` (rejected: changes every existing clause, no clean baseline, query becomes OR-ish at one position for all clauses); larger n-gram limit on `de_parts_search` (rejected: index size grows, still no word boundaries, and it does not fix "Vollmilchschokolade" against differently ordered words).

The word list is curated by hand from the quality queries, with a rule in the file header: add a word only with a query that needs it. Open question 2.

### D4. Category hint as outer `should`, never a `must`

Add `service/SearchCategoryHints.java` (`@ApplicationScoped`, constructor takes `CategoryRepository`, clock and TTL for tests):

- `List<Integer> codesFor(String query)`: loads `categoryRepository.findAll(1000)` at most once per TTL (default 300 s; `volatile` snapshot; on `IOException` return the last snapshot or empty, log at WARN, never throw into the search).
- Matching, pure function `static List<Integer> match(String query, List<Category> categories)`: normalise query and category names like `ProductIndexDefinition.normalizeRule` (lowercase, `ß`, umlauts), split on non-letters and drop `und`, `&`, tokens shorter than 3 characters; a query word matches a category word when they are equal, or when both have at least 4 characters and one starts with the other ("nudel" with "nudeln"). At most 2 categories, ordered by number of matched words then category code.
- Query shape: `bool { must: [ bool { should: [clauses 1 to 7, 6c], minimumShouldMatch 1 } ], should: [ categoryShoulds(code) with boost 2 ... ], filter: store scope }`. The category clauses reuse `addCategoryShoulds(bool, String category, float boost)` (prefix `<code>/` and term `<code>` on `layoutCode`). Because the text bool is a `must`, a product in the category without a text match is not returned. The hint can only reorder.
- Boost 2 is below the whole-word clause (4) and the exact name (10); it mainly orders products with equal text scores and lifts shelf-mates of the intent above weak fuzzy or part matches.

Alternative: `function_score` with a filter function (same effect, harder to read in tests); a `category` field on the document (rejected: new field, reindex, owned by catalogue import changes).

Caching note: categories are global (not store-scoped), so one snapshot serves all stores. A category that exists but has no products in the store simply boosts nothing.

### D5. Synonyms and typos change only through the quality queries

Task rule: run the quality test, list the queries without a relevant product in the top 3, fix each by the cheapest means: a synonym group in `synonyms_de.txt` (the existing format and `ProductIndexDefinitionTest.mandatorySynonymGroupsArePresentInNormalizedForm` style), a compound word in `compound_words_de.txt`, or a parameter. No parameter change without a failing query. Known behavior to check, not to assume: `fuzziness AUTO` allows 0 edits for terms up to 2 characters, 1 edit for 3 to 5 and 2 edits for longer terms; `prefixLength 1` means an error in the first letter is not tolerated; `synonym_graph` with multi-word entries (`h-milch, haltbare milch, haltbarmilch`) can produce phrase effects. These are listed as queries (`typo-first`, `synonym-multi`) so the outcome is recorded either way.

### D6. Rollout

New analyzers and a new subfield need a new index version. Steps (documented, executed by a human on the pilot system, not by this change): `POST /api/admin/index/reindex`, check counts, `POST /api/admin/index/activate`. Until the active index has `name.compound`, the probe `nameSubfieldsAvailable()` (extended: returns separate flags for prefix/parts and compound, or a small record) leaves clause 6c out, so the new code is safe on the old index. Category hints work on any index.

## Data shapes

- Query file: `queries.csv` with columns `query,relevantIds,kind[,top1]`; baseline file: D1.
- `SearchQualityMetrics.KindMetrics(queries, hitAt3, precisionAt3, mrr)` per kind (test code).
- Response of `GET /api/products/search`: unchanged list of `Product`.

## Error cases

- Category index unreachable or empty: no hint, search works, WARN log once per TTL.
- Old index without `name.compound`: clause omitted.
- Compound word list empty or file missing: `IllegalStateException` at index creation (same behavior as the synonym file); `ProductIndexDefinitionTest` covers the file.
- Query empty or blank: unchanged (the resource validates it).
- Query with a relevant id that is in neither catalogue file: the existing report prints a warning; the new data check test fails with the query text.

## Risks

- Overfitting to a self-written list (the old set reached 1.000 and stopped being informative): new harder kinds, at least 5 per kind, and a team member should add shopper phrasing (open question 1).
- Stacked sub-word positions may behave differently from the sketch in D3 under `And`; the quality test decides, and the fallback is to drop clause 6c (one task, one clause).
- Restructuring to outer/inner bool changes the JSON of every search; `OpenSearchSearchQueryTest` pins the new shape.
- `OpenSearchService.java` is shared with EP-21 (`productKey`) and with the catalog lane: keep the diff inside `searchProducts` and new private helpers; second change rebases.

## Migration

No data migration. New index version via the existing endpoints (D6). Rollback: re-activate the previous index version (`activateIndex` with the old name); the query then drops clause 6c by itself.

## Open Questions (for the team)

1. Shopper wording: who adds 20 to 30 real-world queries (colloquial, Austrian, typos from the app) to `queries.csv`? Until then the set is self-written and the baseline only guards against regression.
2. Who owns `compound_words_de.txt` and `synonyms_de.txt` after the pilot (retailer terms differ per chain)?
3. Is a boost of 2 for the category hint acceptable to product owners, or should category-only queries ("nudeln") list the whole category first?
4. Should the quality floor also run in the nightly or only in `backend-test`? (Default here: in `backend-test`, because the test is fast, about 200 documents.)
