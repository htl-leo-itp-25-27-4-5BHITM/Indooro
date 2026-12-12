## Why

EP-96 (`improve-search-compound-query-matching`) makes a query term that splits completely into compound-list words require every part (clause 6d in `OpenSearchService.searchProducts`). The split fails when punctuation is attached to the term, so the one-part-suffices defect of clause 6c returns.

Reproduced 2026-12-07 (scratch `main` compiled against the repository sources and `~/.m2` jars, word list `opensearch/compound_words_de.txt`, class `CompoundQuerySplitter`):

| input to `split` | result |
|---|---|
| `Erdbeerjoghurt` | `[erdbeer, joghurt]` |
| `  Erdbeerjoghurt  ` | `[erdbeer, joghurt]` (`strip()` already) |
| `Erdbeerjoghurt,` `!` `.` `?` `;` `:` | `[]` |
| `(Erdbeerjoghurt)`, `"Erdbeerjoghurt"`, `'Erdbeerjoghurt'` | `[]` |

Cause: `split` normalises with `String.strip()` only, so the punctuation counts as a letter of the term; no dictionary part covers it and the cover search finds nothing (all or nothing). `OpenSearchService.compoundUnits` (line 269) tokenises the query only on `[\s\-]+` and hands each term over unchanged. For "Erdbeerjoghurt, 500g" no term splits, `compoundUnits` is empty and the search keeps clause 6c, where the index shares `erdbeer`, `joghurt` on one position and one part alone is enough (EP-96 proposal, D1). The result list is less precise; nothing fails. Low severity. Source: queue row EP-172 (bug hunt 2026-12-07).

Verified against the index definition (`products-index.json`): the search analyzers `de_compound_search`, `de_name_search` and `de_parts_search` use the `standard` tokenizer, which drops punctuation at term edges (Unicode text segmentation). The query side therefore lags behind what the index does to the same text.

Checked for overlap: `openspec/changes/*` for `CompoundQuerySplitter`, `compoundUnits`: only EP-96 (introduces both) and EP-110 (word list, no code). Both are merged on `eng/integration`; this change adds no capability.

## What Changes

- `CompoundQuerySplitter`: new package-private pure helper `stripEdgePunctuation(String)` removing leading and trailing characters that are neither letter nor digit (`Character.isLetterOrDigit`, Unicode), returning `""` when nothing remains. `split(term, words)` applies it right after the null checks, in place of the bare `strip()` (it also removes whitespace). Interior characters are untouched.
- `OpenSearchService.compoundUnits`: each term from the whitespace/hyphen split is stripped with the same helper; a term that becomes empty is dropped (existing `isEmpty()` skip); the stripped term is what is passed to the splitter and what becomes an unsplit unit.
- Unit tests first (`CompoundQuerySplitterTest`, `OpenSearchSearchQueryTest`); the OpenSearch-backed ranking scenario goes in the existing `CompoundQueryScenarioRankingTest` (CI only).
- No change to the query text `q` used by clauses 1 to 6b and 7, to the analyzers, the index, the word list or `queries.csv` / `baseline.json` (design D4).

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `product-catalog-search`: one ADDED requirement ("Punctuation at the edge of a query term does not prevent compound matching"). The EP-96 requirement is still only a delta in `improve-search-compound-query-matching` (not archived, not in `openspec/specs/product-catalog-search/spec.md`), so it is not edited here.

## Impact

- Files: `backend/indooro_server/src/main/java/at/htl/service/CompoundQuerySplitter.java`, `.../service/OpenSearchService.java` (method `compoundUnits` only); tests `.../service/CompoundQuerySplitterTest.java`, `OpenSearchSearchQueryTest.java`, `CompoundQueryScenarioRankingTest.java`.
- Not touched: `products-index.json`, analyzers, `compound_words_de.txt`, `search-quality/queries.csv`, `search-quality/baseline.json`, `perf/budgets.json`, REST API, OpenAPI, Flyway, dependencies, workflows. No reindex.
- Depends on: EP-96 and EP-110 (merged). Soft: any change editing `OpenSearchService.java` (`compoundUnits` is a 25-line method; keep both on a textual conflict). Contract: none (`git diff origin/eng/integration -- openspec/specs/shared-api api` stays empty).
- Shared gates: the search-quality gate (`SearchQualityTest`, `baseline.json`) is shared and unchanged here; it must stay green. OpenSearch-backed tests run only in CI (service container `opensearch` 2.9.0 in `.github/workflows/ci.yaml`, port 9200): `CompoundQueryScenarioRankingTest`, `SearchQualityTest`. Everything else of this change runs on Linux without Docker.
- Cloud class: 1. Size: about 80 to 150 changed lines including tests.
- Not in this change: interior punctuation (`Erdbeer.Joghurt`, which the standard tokenizer keeps as one token), normalising `q` for the other clauses, hyphen handling (`Erdbeer-Joghurt` is already two terms), Fugen-s, new words, a quality query row.
