## 0. Preconditions

- [x] 0.1 No other change edits `backend/indooro_server/src/main/java/at/htl/service/OpenSearchService.java` or `backend/indooro_server/src/main/resources/opensearch/products-index.json` at the same time (EP-21 `add-catalog-stable-product-key` adds `productKey` to both). Check: `gh pr list --search "OpenSearchService in:files" --state open` or `git log origin/eng/integration -5 -- backend/indooro_server/src/main/java/at/htl/service/OpenSearchService.java`. If EP-21 is in progress, wait or rebase after it merges.
- [x] 0.2 The lane `backend-shopper` exists in `docs/engineering/backlog.yaml` (`grep -n "backend-shopper:" docs/engineering/backlog.yaml`, added by EP-38). If it is missing after merging `origin/eng/integration`, do not define it here; stop and report.
- [x] 0.3 Read `SearchQualityTest`, `queries.csv`, `OpenSearchSearchQueryTest`, `ProductIndexDefinitionTest` and `docs/pilot-readiness/operations/SEARCH_REINDEX.md`; confirm `searchProducts` still has the eight `should` clauses described in `design.md` and `SearchQualityTest` still reads `SEARCH_QUALITY_PORT`; adjust names if not.
- [x] 0.4 `cd backend/indooro_server && ./mvnw -q test -Dtest='OpenSearchSearchQueryTest,ProductIndexDefinitionTest'` passes before any change.

## 1. Metrics, data check and gate wiring (tests first, no production code)

- [x] 1.1 Write `SearchQualityMetricsTest` (`backend/indooro_server/src/test/java/at/htl/service/SearchQualityMetricsTest.java`) with hand-computed values: hit@3 true/false, strict precision@3 (2 relevant ids, one in top 3 gives 0.5), MRR with first relevant at rank 3 is 1/3 and absent gives 0, `top1` hit and miss, per-kind aggregation, empty result.
- [x] 1.2 Create `backend/indooro_server/src/test/java/at/htl/service/SearchQualityMetrics.java` (pure, no CDI) and use it in `SearchQualityTest` instead of the inline arithmetic; the report keeps its current lines and adds MRR and `top1` per kind.
- [x] 1.3 Extend the CSV loader of `SearchQualityTest` to accept an optional 4th column `top1` (3-column rows keep working); write a data check test `SearchQualityDataTest` (no OpenSearch): all ids exist in `demoproducts.ndjson` or `search-quality/extra-products.ndjson`, at least 5 queries per kind, 3 and 4 column rows parse.
- [x] 1.4 Port and CI rule in `SearchQualityTest`: `configuredPort()` falls back to `STORE_ISOLATION_OPENSEARCH_PORT`; `requireOpenSearch()` fails when `CI=true` and OpenSearch is unreachable; add a small unit test for the port resolution (extract a static `resolvePort(Map<String,String> env)`).
- [x] 1.5 Verify: `cd backend/indooro_server && ./mvnw -q test -Dtest='SearchQualityMetricsTest,SearchQualityDataTest'`.

## 2. Harder queries and the baseline (no search behavior change)

- [x] 2.1 Create `backend/indooro_server/src/test/resources/search-quality/extra-products.ndjson` (invented German products, ids from 9001, codes from `app/assets/data/categories.json`; for example "Schokolade Vollmilch 100g", "Mineralwasser still 1,5L", "Spaghetti 500g" under `430/...`, a "Zahnpasta" under a layout code of category 430 to test "category alone does not add results") and load it after the demo catalogue in `SearchQualityTest.loadCatalog`.
- [x] 2.2 Append about 30 queries to `queries.csv` with kinds `compound-query`, `category`, `synonym-multi`, `typo-first`, `ranking` (at least 5 each; `ranking` rows carry `top1`). Do not edit the 83 existing rows.
- [x] 2.3 Start OpenSearch as in `SEARCH_REINDEX.md` (OpenSearch 2.9.0 on 9201) and run `./mvnw -q test -Dtest=SearchQualityTest`; the test writes the measured per-kind values to `target/search-quality-baseline-candidate.json` when `baseline.json` has no values yet and fails with the instruction to commit it. Copy it to `src/test/resources/search-quality/baseline.json` with `tolerance` 0.02. If Docker is not available in the session, `(Lokal: Docker mit OpenSearch)` run this task on a machine with Docker, or take the numbers from the first CI run of the branch; never invent baseline values.
- [ ] 2.4 Record the per-kind table and the queries without a relevant product in the top 3 in the PR description as "misses to fix" (input for groups 3 to 5).
- [x] 2.5 Verify: `./mvnw -q test -Dtest=SearchQualityTest` passes against the committed baseline; `grep -n "STORE_ISOLATION" backend/indooro_server/src/test/java/at/htl/service/SearchQualityTest.java` finds the fallback.

## 3. Fixes from measured misses: synonyms and typos

- [x] 3.1 For each miss of kind `synonym-multi` or `austrian` add a group to `backend/indooro_server/src/main/resources/opensearch/synonyms_de.txt` (same format; one quality query per new group) and extend `ProductIndexDefinitionTest.mandatorySynonymGroupsArePresentInNormalizedForm`-style assertions for the new groups.
- [x] 3.2 For each miss of kind `typo` or `typo-first`: change a fuzziness parameter in `OpenSearchService.searchProducts` clause 5 only if a quality query fails because of it; otherwise record "accepted limitation" in the PR description (for example a first-letter error). Update `OpenSearchSearchQueryTest.shouldClausesContainSixGermanClausesRelaxedClauseAndLayoutCode` if a parameter changes.
- [x] 3.3 Re-run: `./mvnw -q test -Dtest='ProductIndexDefinitionTest,OpenSearchSearchQueryTest,SearchQualityTest'`; raise `baseline.json` for improved kinds in the same commit.

## 4. Compound words

- [x] 4.1 Tests first in `ProductIndexDefinitionTest`: filter `de_decompound` of type `dictionary_decompounder` exists, analyzers `de_compound_index` and `de_compound_search` resolve all referenced filters, mapping has `name.compound` with those analyzers, `compound_words_de.txt` parses (comments, blanks ignored, umlauts folded to `kase`), injected list replaces the empty `word_list`.
- [x] 4.2 Create `backend/indooro_server/src/main/resources/opensearch/compound_words_de.txt` (header rule: add a word only with a quality query that needs it; start with the words needed by kind `compound-query`), add `de_decompound`, `de_compound_index`, `de_compound_search` and subfield `name.compound` to `backend/indooro_server/src/main/resources/opensearch/products-index.json`, and add `parseCompoundWords`/`injectCompoundWords` to `ProductIndexDefinition.java` (called from `json()`).
- [x] 4.3 Tests first in `OpenSearchSearchQueryTest`: with a mapping that has `name.compound` the query contains a `match` on `name.compound`, operator `And`, boost 2; with `legacyMapping()` and with a mapping that has `name.prefix`/`name.parts` but not `name.compound` the clause is absent and the other clauses are identical and in the same order. Update `shouldClausesContainSixGermanClausesRelaxedClauseAndLayoutCode`, `storeFilterStaysInFilterClausesAndQueryKeepsShouldPart` and `legacyMappingWithoutSubfieldsDropsOnlyPrefixAndPartsClauses` for the new count.
- [x] 4.4 Implement in `OpenSearchService.java`: extend the mapping probe (`nameSubfieldsAvailable`, `hasNameSubfields`, `NameSubfieldSupport`) so it reports the compound subfield separately (keep `nameSubfieldsAvailable()` behavior for the other two), add clause 6c after the `name.parts` clause.
- [x] 4.5 Run the quality test; fix `compound_words_de.txt` or drop clause 6c if kind `compound-query` does not improve and another kind falls below baseline (record the decision in the PR description). Raise the baseline for improved kinds.
- [x] 4.6 Verify: `./mvnw -q test -Dtest='ProductIndexDefinitionTest,OpenSearchSearchQueryTest,SearchQualityTest'`.

## 5. Category hint

- [ ] 5.1 Tests first: `SearchCategoryHintsTest` (`backend/indooro_server/src/test/java/at/htl/service/search/`): `match("nudeln", [430 "Teigwaren & Nudeln", 310 "Obst & Gemüse"])` is `[430]`; `"nudel"` matches `430`; `"obst"` matches `310`; `"gemuse"` matches `310` (umlaut folding); `"und"` and 2-letter words match nothing; at most 2 codes; reading throws `IOException` then empty list and a second call within the TTL does not read again; after the TTL it reads again (inject a clock).
- [ ] 5.2 Create `backend/indooro_server/src/main/java/at/htl/service/SearchCategoryHints.java` per `design.md` D4 (`CategoryRepository.findAll(1000)`, TTL 300 s, fail open, pure static `match`).
- [ ] 5.3 Tests first in `OpenSearchSearchQueryTest`: with hint code 430 the root query is a `bool` whose `must` is one inner `bool` holding the eight (nine) text clauses with `minimumShouldMatch` "1", whose `should` holds the prefix and term clauses on `layoutCode` (`430/` and `430`, boost 2), and whose `filter` holds the store terms; without a hint no category clause; hint source throwing gives the same query as without a hint. Update every existing assertion that reads `capturedQuery().bool().should()` to read the inner bool (helper `textClauses()`).
- [ ] 5.4 Implement in `OpenSearchService.searchProducts`: inject `SearchCategoryHints`, build inner text bool, outer bool with `must`, category `should` via `addCategoryShoulds(bool, code, 2f)`, store scope via `applyReadScope` on the outer bool. `AdminProductResource` and `buildAdminProductQuery` stay untouched.
- [ ] 5.5 Add to `SearchQualityTest` (or a sibling test class using the same index set-up) the two scenarios "Shelf-mates of the category rank higher" and "Category alone does not add results" (products added to `extra-products.ndjson` and a category list provided to the service in the test, for example through a test profile bean for `CategoryRepository` or a direct `SearchCategoryHints` constructor). Run it and raise the baseline for kind `category`.
- [ ] 5.6 Verify: `./mvnw -q test -Dtest='SearchCategoryHintsTest,OpenSearchSearchQueryTest,SearchQualityTest'`.

## 6. Contract and regression checks

- [ ] 6.1 Run the existing search and scope tests: `./mvnw -q test -Dtest='ProductStoreReadTest,ProductSizeClampTest,ProductDefaultStoreTest,StoreIsolationOpenSearchIntegrationTest,AdminIndexResourceTest,OpenSearchStartupTest'`.
- [ ] 6.2 Confirm no contract change: `git diff --stat origin/eng/integration -- openspec/specs/shared-api api` is empty.

## 7. Docs and rollout note

- [ ] 7.1 Extend `docs/pilot-readiness/operations/SEARCH_REINDEX.md` (its section on `SearchQualityTest`; the gate text "hit@3 >= 0,85" is replaced by the per-kind baseline): how to add a query, how to read the per-kind table, how to update the baseline, the reindex and activate steps from `design.md` D6, rollback by re-activating the previous version.
- [ ] 7.2 `(Mensch: Team)` Answer the open questions in `design.md` (real shopper queries, ownership of the word lists, category boost).
- [ ] 7.3 `(Mensch: Betrieb)` Run reindex and activate on the pilot system after merge; not part of this change's verification.

## 8. Final verification

- [ ] 8.1 `cd backend/indooro_server && ./mvnw -q verify` green with OpenSearch available (as CI `backend-test`), and `./mvnw -q test` green without OpenSearch (quality test skipped).
- [ ] 8.2 `npx -y @fission-ai/openspec@1.3.1 validate improve-product-search-relevance --strict` green.
- [ ] 8.3 Update the status of EP-42 in `docs/engineering/backlog.yaml` in the PR that merges this change; the PR description carries the per-kind table before and after and says explicitly that the numbers come from self-written queries on a demo catalogue.
