## 0. Preconditions

- [ ] 0.1 Branch `eng/strip-punctuation-before-compound-split` from `eng/integration`. In `docs/engineering/backlog.yaml` no other `backend-shopper` change that edits `OpenSearchService.java` is `in-progress` (`git diff origin/eng/integration --stat -- backend/indooro_server/src/main/java/at/htl/service/OpenSearchService.java` is empty on the branch).
- [ ] 0.2 Record the start state: `cd backend/indooro_server && ./mvnw -B -q test -Dtest='CompoundQuerySplitterTest,CompoundQuerySplitterFailureLogTest,OpenSearchSearchQueryTest'` is green (these do not need OpenSearch or Docker).

## 1. Tests first (pure, run on Linux)

- [ ] 1.1 `backend/indooro_server/src/test/java/at/htl/service/CompoundQuerySplitterTest.java`: add `edgePunctuationDoesNotPreventTheSplit` asserting `[erdbeer, joghurt]` for `Erdbeerjoghurt,` `Erdbeerjoghurt.` `Erdbeerjoghurt!` `Erdbeerjoghurt?` `Erdbeerjoghurt;` `Erdbeerjoghurt:` `(Erdbeerjoghurt)` `"Erdbeerjoghurt"` `'Erdbeerjoghurt'` `„Erdbeerjoghurt“` `Erdbeerjoghurt…` and `  Erdbeerjoghurt,  `; and `edgePunctuationKeepsTheOtherRules`: `Erdbeerxyz,` gives `[]`, `Joghurt,` gives `[]` (below `MIN_TERM_LENGTH` after stripping), `Erdbeer.joghurt` gives `[]` (interior kept), `,,,` gives `[]`.
- [ ] 1.2 Same file: `stripEdgePunctuation` cases of design "Data shapes" (`"500g"` in quotes, `"..."` empty, `null` empty, `l'oreal` unchanged, an emoji at the edge removed whole).
- [ ] 1.3 `OpenSearchSearchQueryTest.java`, next to `mixedQueryGivesOneUnitPerPartAndPerUnsplitTerm`: add `trailingCommaGivesCompoundParts` (`searchProducts("Erdbeerjoghurt,", ...)`: `compoundMustTexts(textClauses(capturedQuery()).get(6))` equals `[erdbeer, joghurt]`), `punctuationNextToOtherWords` (`"Erdbeerjoghurt, 500g"` gives `[erdbeer, joghurt, 500g]`; `"Milch ... Erdbeerjoghurt"` gives `[Milch, erdbeer, joghurt]`), `punctuationOnlyTermsDoNotSplit` (`"Milch,"` still gives the 6c single `match` with boost 2 and query text `Milch,`), `interiorPunctuationIsNotChanged` (`"Erdbeer.Joghurt"` gives 6c), and `otherClausesKeepTheOriginalQueryText` (clause 1 `name.keyword` term value is `Erdbeerjoghurt,` unchanged).
- [ ] 1.4 Run `cd backend/indooro_server && ./mvnw -B -q test -Dtest='CompoundQuerySplitterTest,OpenSearchSearchQueryTest'`: the new tests of 1.1 and 1.3 fail, all older tests pass (record the failing names).

## 2. Fix

- [ ] 2.1 `CompoundQuerySplitter.java`: add `static String stripEdgePunctuation(String)` (code points, `Character.isLetterOrDigit`, null gives `""`), and in `split(String, Set)` replace `term.strip()` by `stripEdgePunctuation(term)` (keep the null/empty guards; whitespace is not a letter or digit, so it is removed too). Update the class Javadoc by one sentence.
- [ ] 2.2 `OpenSearchService.compoundUnits`: inside the loop `String stripped = CompoundQuerySplitter.stripEdgePunctuation(term); if (stripped.isEmpty()) continue;` and use `stripped` for the splitter call and for the unsplit unit. No other change in the file (`q` and all clauses stay).
- [ ] 2.3 `./mvnw -B -q test -Dtest='CompoundQuerySplitterTest,CompoundQuerySplitterFailureLogTest,OpenSearchSearchQueryTest'`: green.

## 3. OpenSearch-backed check (CI only)

- [ ] 3.1 `CompoundQueryScenarioRankingTest.java` (own index `products_ep96_scenario_test`): add `trailingCommaStillRanksTheProductWithBothPartsFirstThree`: query `Erdbeerjoghurt,` returns product 96001 within the first three (distractors 96002, 96003 are in the existing catalogue). Skipped locally without OpenSearch, fails when `CI=true`.
- [ ] 3.2 Measure whether a quality row discriminates: with OpenSearch available (CI job `backend` of `.github/workflows/ci.yaml`, or own container `opensearchproject/opensearch:2.9.0`, port via `STORE_ISOLATION_OPENSEARCH_PORT`), run `SearchQualityTest` once before and once after 2.2 with the temporary row `Erdbeerjoghurt, 500g,95,compound-query`. If the outcome is identical, do not commit the row and leave `queries.csv` and `baseline.json` untouched (design D4). If it differs, commit the row and raise only the affected `compound-query` figures in `baseline.json` to the measured values with the date, and name the shared-gate change in the PR. (Lokal: Docker/CI; no Docker in the cloud routine, so the CI run is the measurement.)

## 4. Verification

- [ ] 4.1 `cd backend/indooro_server && ./mvnw -B -q test -Dtest='CompoundQuerySplitterTest,CompoundQuerySplitterFailureLogTest,OpenSearchSearchQueryTest,SearchQueryShapeBenchmarkTest,PerfBudgetsTest'`: green; the benchmark queries contain no edge punctuation, so `perf/budgets.json` stays unchanged (if a budget moves, say so in the PR, never loosen silently).
- [ ] 4.2 CI (Docker, OpenSearch 2.9.0, Postgres): `CompoundQueryScenarioRankingTest`, `SearchQualityTest`, `SearchQualityDataTest` green; quote the per-kind table; no kind below `baseline.json` minus tolerance 0.02.
- [ ] 4.3 `git diff --stat origin/eng/integration -- api openspec/specs/shared-api backend/indooro_server/src/main/resources` is empty.
- [ ] 4.4 `npx -y @fission-ai/openspec@1.3.1 validate strip-punctuation-before-compound-split --strict` and `npx -y @fission-ai/openspec@1.3.1 validate --all --strict` pass.
