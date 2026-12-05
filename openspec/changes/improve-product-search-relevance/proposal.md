## Why

The public product search (`GET /api/products/search`, `OpenSearchService.searchProducts`) already has much of what the idea "synonyms, typo tolerance, compound words, category boost" asks for. Verified in the code:

- Synonyms: `backend/indooro_server/src/main/resources/opensearch/synonyms_de.txt` (about 60 groups, Austrian terms included) is injected into the `de_synonyms` `synonym_graph` filter by `ProductIndexDefinition.injectSynonyms`; the search analyzer `de_name_search` uses it.
- Typo tolerance: `searchProducts` clause 5, `match` on `name` with `fuzziness AUTO`, `prefixLength 1`, `maxExpansions 50`, boost 1.5.
- Compound words, partly: subfield `name.parts` (analyzer `de_parts_index`, `ngram` 3 to 12 characters), boost 1; relaxed `75%` clause for "frische milch" against "Frischmilch".
- Prefix while typing: `name.prefix` (`edge_ngram`).
- Tests: `OpenSearchSearchQueryTest` (query structure with a mocked client), `ProductIndexDefinitionTest` (analyzer chains, synonym file), `StoreIsolationOpenSearchIntegrationTest` (real OpenSearch, store scope only).

- Quality measurement, partly: `SearchQualityTest` (`backend/indooro_server/src/test/java/at/htl/service/SearchQualityTest.java`) runs 83 queries from `src/test/resources/search-quality/queries.csv` (columns `query,relevantIds,kind`) against a real OpenSearch with the demo catalogue `demoproducts.ndjson` (153 products) and reports hit@3 and strict precision@3 per kind. The archived change `openspec/changes/archive/2026-10-18-improve-product-search-quality/design.md` records the iterations (0.783 to 1.000).

What is really missing:

1. **The measurement is not a gate and is saturated.** In CI the test is skipped without a message: it reads `SEARCH_QUALITY_PORT` (default 9201) while the CI OpenSearch service listens on 9200 and CI only sets `STORE_ISOLATION_OPENSEARCH_PORT` (`.github/workflows/ci.yaml`, step "Test with Maven"); the threshold `SEARCH_QUALITY_MIN_HIT` is read from the environment only and CI sets none. The query set was written before the analyzers existed and the last iteration reached hit@3 of 1.000, so it can no longer show a regression of ranking or a gain. It has no ranking metric (first position), no per-kind floor, and no kinds for the three open topics below.
2. **Compound words only work one way.** `name.parts` indexes character n-grams of the product name, so the query "wasser" finds "Mineralwasser" (boost 1, ranked behind weak word matches). A compound in the query does not find the parts in the product: "Vollmilchschokolade" does not find "Schokolade Vollmilch", because `de_parts_search` does not n-gram the query token (19 characters, the n-gram filter stops at 12).
3. **Categories are not used.** The product document has no category field; the category is the first segment of `layoutCode` (documented in `product-catalog-search`, "Layout code format is documented"). Category names live in a separate index (`CategoryRepository`, `Category.categoryName`, seed `app/assets/data/categories.json`, for example `310` "Obst & Gemüse", `430` "Teigwaren & Nudeln"). A query "nudeln" ranks products on the shelf of "Teigwaren & Nudeln" no higher than other weak matches. `addCategoryShoulds` (prefix and term on `layoutCode`) exists but is used only for upsell candidates.

Synonyms and typo tolerance are therefore not rebuilt. They are measured on a harder query set, and changed only where that set shows a miss.

## What Changes

- **Make the existing quality test a gate and harder.** `SearchQualityTest` gets: port fallback to `STORE_ISOLATION_OPENSEARCH_PORT` (so CI runs it), failure instead of skip when `CI=true` and OpenSearch is unreachable (same rule as `StoreIsolationOpenSearchIntegrationTest`), MRR next to hit@3 and strict precision@3, a committed per-kind floor file `search-quality/baseline.json` instead of the environment-only threshold (the environment variable keeps working as an additional global minimum), and an optional 4th CSV column `top1` (product id that must be first). New harder queries are added to `queries.csv` with new kinds `compound-query`, `category`, `synonym-multi`, `typo-first`, `ranking`; about 30 queries, at least 5 per kind. Extra invented products they need go into a new `search-quality/extra-products.ndjson` (ids from 9001), because `demoproducts.ndjson` is shared with ops scripts and docs and stays untouched.
- **German compound words in the query.** New curated word list `opensearch/compound_words_de.txt` (own list, no third-party dictionary) feeding a `dictionary_decompounder` filter in a new analyzer pair and a new subfield `name.compound`; one new `should` clause on that subfield, present only when the mapping has it (same guard pattern as `name.prefix` and `name.parts`). Takes effect after a reindex with the existing admin endpoints.
- **Category hint.** A small service reads the category names (cached, fail open), matches normalised query words to category-name words, and adds a boost for products whose `layoutCode` starts with the matched category code. The hint never adds results: it only reorders products that already match the text query. This needs the text clauses in an inner `bool` that is a `must` of the outer one; `OpenSearchSearchQueryTest` is updated for that structure.
- **Synonym and typo fixes only where measured.** Missing synonym groups (Austrian and colloquial terms) and fuzziness parameters change only when the harder query set shows a miss, each change with its query.
- Docs: extend `docs/pilot-readiness/operations/SEARCH_REINDEX.md` (it already documents `SearchQualityTest`) with how to add a query, read the per-kind table, update the baseline and roll out the new index version.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `product-catalog-search`: ADDED requirements for an enforced quality gate with per-kind floors, German compound matching, and a category hint that cannot widen the result set. The existing requirement "Search quality improvements remain compatible with the catalog contract" stays as it is and is the guard rail (response shape unchanged).

## Impact

- Backend main: `service/OpenSearchService.java` (`searchProducts` only; new compound clause; outer/inner bool; mapping probe also reports `name.compound`), `service/ProductIndexDefinition.java` (inject compound words), `resources/opensearch/products-index.json` (new filter `de_decompound`, analyzers `de_compound_index` and `de_compound_search`, subfield `name.compound`), new `resources/opensearch/compound_words_de.txt`, extended `synonyms_de.txt`, new `service/SearchCategoryHints.java` (uses `CategoryRepository.findAll`).
- Backend test: changed `SearchQualityTest`, `src/test/resources/search-quality/queries.csv`; new `src/test/resources/search-quality/{baseline.json,extra-products.ndjson}`, new `SearchQualityMetrics` (pure) with test, new `SearchCategoryHintsTest`; changed `OpenSearchSearchQueryTest` and `ProductIndexDefinitionTest`. `.github/workflows/ci.yaml` is not changed (the test reads the port variable CI already sets); `demoproducts.ndjson` is not changed.
- API: none. `GET /api/products/search` keeps path, parameters and response shape (`Product` list). No change to `openspec/specs/shared-api/openapi.yaml`, no generated types.
- Migrations: no Flyway. The index mapping changes (new analyzers and subfield), so a rollout is a new index version: `POST /api/admin/index/reindex`, then `POST /api/admin/index/activate` (`AdminResource`). Until then the compound clause stays out of the query.
- Lane: `backend-shopper` (shopper-facing search). The lane is defined by EP-38 (`optimize-shopping-route-order`) on branch `eng/plan-optimize-shopping-route-order`; this change does not redefine it. One writing change at a time in the lane.
- Dependencies: none hard. Soft: the archived `improve-product-search-quality` (done, source of the existing test). EP-21 `add-catalog-stable-product-key` edits `OpenSearchService.java`, `Product.java` and `products-index.json` (new `productKey` keyword field); both are additive in different places, but they must not run in parallel (second one rebases). EP-15 (`catalog-import-sessions`) owns `ProductBulkService`, untouched here. EP-70 (`add-routing-and-search-performance-benchmarks`) may reuse the catalogue and queries.
- Cloud class 1: metric code and query-structure tests run without OpenSearch; the quality test needs the OpenSearch 2.9.0 service container that CI already starts (`.github/workflows/ci.yaml`, job `backend-test`, `STORE_ISOLATION_OPENSEARCH_PORT=9200`).
- NOT in this change: semantic or vector search, learning-to-rank, click logs or any real user data, personalisation, language detection, English synonyms, a new product field "category" (the category stays derived from `layoutCode`), changes to the admin product search (`buildAdminProductQuery`), a hosted or paid search service, changes to the iOS client or the web customer app, any claim about production relevance (demo catalogue and self-written queries), and a new parallel judgement format (the existing CSV is extended).
