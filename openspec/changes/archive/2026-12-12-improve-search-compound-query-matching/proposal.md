## Why

EP-42 (`improve-product-search-relevance`) added German compound handling to the query: subfield `name.compound` with the Lucene `dictionary_decompounder` (`de_decompound`, word list `backend/indooro_server/src/main/resources/opensearch/compound_words_de.txt`) and clause 6c in `OpenSearchService.searchProducts` (`match` on `name.compound`, operator `And`, boost 2). It fixes `Vollmilchschokolade` (quality kind `compound-query`: hit@3 0.000 to 0.833, measured by the EP-42 implementing session on the test set, see PR 380) but one of the six queries still misses the top 3: `Erdbeerjoghurt` (expected product 95 "S-BUDGET Joghurt Erdbeer 500g"). PR 380, "Found, not fixed", names the cause as an accepted limitation.

Verified against the code (reasoned, not reproduced, see design D1):

- `de_decompound` is a `dictionary_decompounder` with `only_longest_match: false` (`products-index.json`). It emits the original token and its sub-words at the same token position.
- The query `Erdbeerjoghurt` therefore becomes one position with the alternatives `erdbeerjoghurt`, `erdbeer`, `joghurt`. A `match` query with operator `And` treats tokens of one position as alternatives (one synonym-like slot), so clause 6c is satisfied by a product that contains only one of the parts.
- In the demo catalogue (`app/assets/data/belegplan.json`) "Erdbeeren 250g" (id 9), "S-BUDGET Erdbeeren 250g" (11), "Naturpur Bio-Joghurt 500g" (90), "S-BUDGET Joghurt 500g" (91) and "Joghurt Vanille 500g" (94) each contain one part and score as well as product 95 on this clause; shorter names also score higher by field length. So the product that contains both parts is not reliably first. `queries.csv` row `Erdbeerjoghurt,95,compound-query` and `baseline.json` (`compound-query` hitAt3 0.833, 5 of 6) record the miss.
- The same weakness exists in principle for `Vanillejoghurt`, `Paprikachips`, `Kräuterfrischkäse`; they pass today (committed `baseline.json`), most likely because a product with both parts collects more term frequency than a one-part product (reasoned, not measured; task 1.2 can check it with `_explain`). A retailer catalogue will have such distractors.

The idea is sensible, not covered elsewhere: no other change touches query construction for compounds (checked `openspec/changes/*` for `OpenSearchService`, `compound_words_de.txt`, `queries.csv`: EP-42 only; EP-70 reads the request shape, EP-21 and EP-44 touch other parts of the same files).

## What Changes

- New pure class `at.htl.service.CompoundQuerySplitter` (backend, no OpenSearch): splits a query term into dictionary parts using the same word list as the index (`compound_words_de.txt` through `ProductIndexDefinition.parseCompoundWords`), with the same normalisation (`normalizeRule`) and the same limits as the filter (term length at least 8, part length at least 4). All-or-nothing: a term is split only if the parts cover it completely and there are at least two. Deterministic, bounded, never throws.
- `OpenSearchService.searchProducts`: when at least one query term is split and the mapping has `name.compound`, clause 6c is replaced by clause 6d, an inner `bool` with one `match` on `name.compound` per unit (each part of a split term, each unsplit term as is) as `must`. Every part must be present, in any order and any position. Without a split term, or on any splitter error, clause 6c stays exactly as today. Old index without `name.compound`: no clause, as today.
- Quality data: append rows to `search-quality/queries.csv` (kind `compound-query`, at most 5 rows, one with `top1`), then raise the `compound-query` floors in `baseline.json` to the measured values. Existing rows are not changed.
- Unit tests (`CompoundQuerySplitterTest`), request-structure tests (`OpenSearchSearchQueryTest`), the quality test as gate.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `product-catalog-search`: one ADDED requirement ("Compound query terms must match all of their parts"). The EP-42 requirement "German compound words in a query match their parts" is still only a delta in `improve-product-search-relevance` (not archived, so not in `openspec/specs/product-catalog-search/spec.md`); this change adds a separate requirement and does not edit it.

## Impact

- Files: new `backend/indooro_server/src/main/java/at/htl/service/CompoundQuerySplitter.java`; `.../service/OpenSearchService.java` (method `searchProducts`, clause 6c/6d); tests `.../service/CompoundQuerySplitterTest.java`, `OpenSearchSearchQueryTest.java`; `src/test/resources/search-quality/queries.csv`, `baseline.json`; `docs/pilot-readiness/operations/SEARCH_REINDEX.md` (two sentences, see task 5.1).
- Not touched: `products-index.json` and the analyzers (no new index version, no reindex needed: the change is query-side; it needs the existing `name.compound` subfield of EP-42), `compound_words_de.txt` (a new word only with a quality query that needs it; this change adds none), REST API, OpenAPI, Flyway, dependencies, workflows.
- Contract: no API change. Contract ledger (`openspec/specs/shared-api`) and `api/` stay untouched; verify with `git diff origin/eng/integration -- openspec/specs/shared-api api` empty.
- Depends on: EP-42 (merged into `eng/integration`; its quality gate and subfield are the base). Soft: EP-44 (`add-product-availability-and-relocation`, in progress, edits `OpenSearchService.java` and `products-index.json`; textual conflict possible near `searchProducts`, keep both), EP-70 (`add-routing-and-search-performance-benchmarks`, `perf/budgets.json` pins `clauses` 9 for the query shape benchmarks; the new clause only appears for split queries, task 4.2 checks the benchmark queries), EP-21 (`productKey`, merged). Shares `OpenSearchService.java` with EP-44: do not run in parallel with a session that edits `searchProducts`.
- Shared gates: `cd backend/indooro_server && ./mvnw -B verify` needs Docker and an OpenSearch 2.9.0 (CI service container, or own container; port via `STORE_ISOLATION_OPENSEARCH_PORT`) and Postgres (backend tests need it; see EP-86/EP-92). `SearchQualityTest` fails instead of skipping when `CI=true`. Relevance numbers: the current `compound-query` values (hit@3 0.833, MRR 0.875) come from the committed `baseline.json`, written by EP-42 on the test set (demo catalogue plus 18 invented products, self-written queries; not production relevance, not user metrics). Every new threshold of this change is "guess" until task 3.3 measures it with the command named there and records date and value.
- Cloud class: 1 (everything runs on Linux with Docker). Size: about 350 to 550 changed lines (guess, by comparison with EP-42 tasks), one session.
- Out of scope: new words in the word list, Fugen-s and inflection ("Schokoladensorte"), splitting on the index side, a graph-style decompounder or a hyphenation decompounder (rejected, design D2), category hints, fuzziness, real shopper queries (team task), reindex.
