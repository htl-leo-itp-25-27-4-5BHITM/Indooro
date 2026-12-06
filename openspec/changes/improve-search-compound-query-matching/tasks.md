## 0. Preconditions

- [x] 0.1 Confirm EP-42 is on the base: `git log --oneline -1 -- backend/indooro_server/src/main/resources/opensearch/compound_words_de.txt` shows a commit, and `grep -n "name.compound" backend/indooro_server/src/main/java/at/htl/service/OpenSearchService.java` finds clause 6c. If not, stop.
- [x] 0.2 Record the starting state: start OpenSearch 2.9.0 (`docker run -d -p 9200:9200 -e discovery.type=single-node -e DISABLE_SECURITY_PLUGIN=true opensearchproject/opensearch:2.9.0`, or the port of `STORE_ISOLATION_OPENSEARCH_PORT`) and Postgres as in CI, then `cd backend/indooro_server && ./mvnw -B test -Dtest='SearchQualityTest,SearchQualityDataTest,OpenSearchSearchQueryTest,ProductIndexDefinitionTest'`. Quote the per-kind table; `compound-query` must show hit@3 0.833.
- [x] 0.3 Check that `improve-product-search-relevance` and `add-product-availability-and-relocation` (EP-44) are not editing `searchProducts` at the same time: `gh api repos/htl-leo-itp-25-27-4-5BHITM/Indooro/pulls?state=open -q '.[].title'` and `git diff origin/eng/integration --stat -- backend/indooro_server/src/main/java/at/htl/service/OpenSearchService.java`. Rebase on whichever merges first.
- [x] 0.4 Create branch `eng/improve-search-compound-query-matching` from `eng/integration`.

## 1. Reproduce first

- [x] 1.1 Create an index from the repository mapping (the existing `SearchQualityTest` setup, or `ProductIndexDefinition.createIndexRequest`) and call `_analyze` with `{"field":"name.compound","text":"Erdbeerjoghurt"}`. Expect tokens `erdbeerjoghurt`, `erdbeer`, `joghurt` with the same `position`. Quote the output in the PR.
- [x] 1.2 Run `_explain` for product 91 ("S-BUDGET Joghurt 500g") against the `Erdbeerjoghurt` request of the current code and quote that clause 6c matches although only `joghurt` is present. If the cause differs from design D1, stop and report in the PR; do not continue with section 2.

## 2. Tests first, then the splitter

- [x] 2.1 Write `backend/indooro_server/src/test/java/at/htl/service/CompoundQuerySplitterTest.java` with the cases of design D5 (split, no split, umlaut spelling, length limits, null and empty, at most 4 parts, determinism, fewest parts preferred, `loadWords` with a throwing reader, and the index-constants test: read `min_word_size`, `min_subword_size`, `max_subword_size` of `de_decompound` from `ProductIndexDefinition.json()` and assert the splitter constants are equal). Expect failure (class missing).
- [x] 2.2 Add to `OpenSearchSearchQueryTest.java` the five structure cases of design D5 (split term, no split term, old index, mixed query, throwing `compoundSplitter`) using the existing capture helper (`SearchRequestCapture`); the existing assertions on clause 6c stay unchanged. Expect failure.
- [ ] 2.3 Add `backend/indooro_server/src/main/java/at/htl/service/CompoundQuerySplitter.java` per design D2 (pure, package `at.htl.service`, word list from `ProductIndexDefinition.COMPOUND_WORDS_RESOURCE` through `parseCompoundWords`, cached, fail open with one warning, `loadWords` seam of design D2). Run `./mvnw -B test -Dtest=CompoundQuerySplitterTest`.
- [ ] 2.4 Run `./mvnw -B test -Dtest=CompoundQuerySplitterTest` again: the index-constants test of 2.1 must be green (failing means the splitter limits drifted from `products-index.json`).
- [ ] 2.5 Edit `OpenSearchService.searchProducts`: split the trimmed query on `[\s\-]+`, call the splitter, build clause 6d (design D2) instead of 6c when at least one term is split and `withCompound`; catch `RuntimeException` and fall back to 6c; add the package-private `compoundSplitter` field of design D2. Run `./mvnw -B test -Dtest='OpenSearchSearchQueryTest,CompoundQuerySplitterTest'`.

## 3. Quality rows and floors

- [ ] 3.1 Measure candidate rows before choosing them: run the quality test with temporary candidates from design "Data shapes" and keep only rows that a shopper would type and whose expected id exists. Append at most 5 rows to `backend/indooro_server/src/test/resources/search-quality/queries.csv` (kind `compound-query`, one with a `top1` column); do not change existing rows. `./mvnw -B test -Dtest=SearchQualityDataTest`.
- [ ] 3.2 Run `./mvnw -B test -Dtest=SearchQualityTest` (OpenSearch needed; `CI=true` makes a missing OpenSearch a failure). Quote the per-kind table before and after. No kind may get worse than the committed `baseline.json` minus tolerance 0.02; `compound-query` `Erdbeerjoghurt` must be in the top 3.
- [ ] 3.3 Boost: run 3.2 with 6d boost 2 and 3, keep the lowest passing value, record both tables with date in the PR (numbers: measured on the test set, self-written queries). Copy the candidate values of `target/search-quality-baseline-candidate.json` for `compound-query` and the global block into `search-quality/baseline.json` (tolerance unchanged), only values that improved.

## 4. Gates that read the request shape

- [ ] 4.1 `./mvnw -B test -Dtest='SearchQueryShapeBenchmarkTest,SearchIndexWorkBenchmarkTest,PerfBudgetsTest'`. The budgets in `src/test/resources/perf/budgets.json` (`search.queryShape.*` `clauses` max 9) must stay green without edit, because the benchmark queries contain no splittable term (`Vollmilch` and `Schokolade` in the 12-word query are single words of the list, not splittable; check with `CompoundQuerySplitterTest` or a quick `jshell` call). `maxDepth` and `jsonBytes` budgets are also unchanged for the same reason. If a benchmark query is split, do not loosen a budget silently: raise `revision`, set `changeReason` and say so in the PR.
- [ ] 4.2 Confirm no contract change: `git diff origin/eng/integration -- openspec/specs/shared-api api` is empty.

## 5. Docs and final verification

- [ ] 5.1 `docs/pilot-readiness/operations/SEARCH_REINDEX.md`: in the `name.compound` bullet add one sentence that compound query terms are split in Java with the same word list and need no reindex, and that a changed word list still needs one.
- [ ] 5.2 `cd backend/indooro_server && ./mvnw -B verify` (Docker, OpenSearch, Postgres as in 0.2). Quote test counts and failures; failures from sandbox ports or missing Postgres are named as such.
- [ ] 5.3 `npx -y @fission-ai/openspec@1.3.1 validate improve-search-compound-query-matching --strict` and `npx -y @fission-ai/openspec@1.3.1 validate --all --strict`.
- [ ] 5.4 (Mensch: Team) Answer the open questions of `design.md` (real shopper queries, ownership of the word list, Fugen elements, strictness).
- [ ] 5.5 (Mensch: Betrieb) No reindex is needed for this change; after merge, spot check "Erdbeerjoghurt" on the pilot system.
