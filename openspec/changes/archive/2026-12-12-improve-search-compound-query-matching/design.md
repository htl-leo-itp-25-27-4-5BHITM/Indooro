## Context

`OpenSearchService.searchProducts(query, size, storeId, storeCode)` builds one `bool` of `should` clauses 1 to 7 inside an inner text `bool` (EP-42). Clause 6c matches `name.compound`. The analyzer pair is `de_compound_index` (whitespace tokenizer, `lowercase, de_wdg, german_normalization, de_fold, de_decompound, de_stem`) and `de_compound_search` (standard tokenizer, same filters without `de_wdg`), see `products-index.json`. `de_decompound` is `dictionary_decompounder` (`min_word_size` 8, `min_subword_size` 4, `max_subword_size` 15, `only_longest_match` false) with the word list from `compound_words_de.txt` injected by `ProductIndexDefinition.injectCompoundWords`.

The decompounder keeps the original token and adds sub-words with position increment 0. Lucene's query parser for `match` groups tokens with the same position into one slot (a synonym-style disjunction); with operator `And` the slots are required, the tokens inside a slot are alternatives. For the single query term `Erdbeerjoghurt` there is one slot, so one matching part is enough.

Reproduction status: not reproduced in this planning session (no OpenSearch available to the planner; the claim rests on code reading and on the committed miss in `queries.csv` / `baseline.json`, `compound-query` 5 of 6). Task 1.2 reproduces it first (`_analyze` on `name.compound` plus `_explain`), before any code is written, and stops the change if the cause differs.

## Goals / Non-Goals

Goals:
- A compound query term that the word list can split finds products that contain all parts, ranks them above products with only one part, and never fails the request.
- `Erdbeerjoghurt` reaches hit@3 in the quality test; no kind gets worse.
- No index change, no reindex, no API change.

Non-goals: words, inflection and Fugen-s, a hyphenation decompounder, index-side changes, a shopper-facing change in ranking of non-compound queries.

## Decisions

### D1. Verify the cause before building (task 1.2)
`POST /<index>/_analyze {"field":"name.compound","text":"Erdbeerjoghurt"}` must show `erdbeerjoghurt`, `erdbeer`, `joghurt` with equal `position`; `_explain` for product 91 against the query must show clause 6c matching. Only then the fix below is justified. If positions differ, stop and report.

### D2. Java-side split into an `And` of parts (chosen)
`CompoundQuerySplitter.split(String normalizedTerm, Set<String> words)` returns `List<String>` parts or an empty list.

Algorithm (dynamic programming over character positions, O(n * maxWordLen)):
1. Normalise the term with `ProductIndexDefinition.normalizeRule` (lowercase, umlauts and ß, the same chain as the index; `normalizeRule` is package-private in `at.htl.service`, the splitter lives in the same package).
2. Skip the term (no split) if its length is below 8 (equals `min_word_size` of `products-index.json`) or above 40 (guess: bounds the work, no real catalogue word is longer), or if it is itself in the word list and no split into two or more words exists.
3. `best[i]` = fewest parts that cover `term[0..i)` with words from the list, each part of length 4 to 15; tie: prefer the longest first part. Reconstruct. Require at least two parts and full coverage, at most 4 parts (guess: keeps the `must` list short; the 10-word list cannot produce more than 3 parts of 4 letters anyway).
4. Return the parts in their order; the caller analyses each part by sending it as `match` query text (the analyzer folds and stems it).

Word list source: `ProductIndexDefinition.parseCompoundWords(resource text)`, read once and cached in the splitter (`static` holder, same resource `COMPOUND_WORDS_RESOURCE`). Failing to read: the splitter returns no split (fail open) and logs a warning once. Test seam: package-private `static Set<String> loadWords(Callable<String> reader)` (returns the empty set and logs on exception; the production holder calls it with the resource reader), and `OpenSearchService` keeps a package-private, non-final field `Function<String, List<String>> compoundSplitter` (default: the splitter with the cached list) that a test replaces by a throwing function.

Query terms: the trimmed query is split on whitespace and hyphen (`[\s\-]+`); the unit list is built per term.

Clause 6d (replaces 6c when at least one term was split):
```
bool { must: [ match(name.compound, unit_1), ..., match(name.compound, unit_n) ], boost: 3 }
```
Units: each part of a split term, each unsplit term unchanged (it still passes through the analyzer, so an unsplit long word like `Mineralwasser` is decompounded as before inside its own slot). Operator `And` semantics come from `must`.

Why replace and not add: with 6c kept, products with one part still collect 6c's 2 points. Replacing it makes the all-parts requirement actually separate the products. Non-split queries keep 6c unchanged, so every existing quality query without a split term is bit-identical.

Alternatives:
- Graph decompounder / `synonym_graph`-style handling at query time (rejected: `dictionary_decompounder` cannot emit a graph; a custom plugin is a new binary dependency on the OpenSearch image).
- Hyphenation decompounder (rejected in EP-42: needs a hyphenation XML asset).
- Query-side `de_decompound` with `only_longest_match true` or a different `min_word_size` (rejected: still same-position tokens).
- Phrase / `slop` over the parts (rejected: order of parts differs between "Erdbeerjoghurt" and "Joghurt Erdbeer").
- `minimum_should_match` on the original match (rejected: positions are the problem, not the count).
- Splitting in the admin or at index time (rejected: index change, reindex, EP-42 already owns that route).

### D3. Boost
6d boost 3 equals the prefix clause (3) and stays below the whole-word match (4) and above the n-gram `name.parts` (1). Value is a guess (EP-42 chose 2 for 6c without a measurement of its own); task 3.3 measures the quality table with 2 and 3 and keeps the lowest value that passes; the constraint "below 4" is a requirement, the number is not.

### D4. Failure behaviour
Any `RuntimeException` in the splitter: log at WARN once per cause, build the query with clause 6c as today. A query term with no match in the list: unchanged behaviour.

### D5. Where tests live
- `CompoundQuerySplitterTest` (pure): `erdbeerjoghurt` splits into `erdbeer`, `joghurt`; `Kräuterfrischkäse` into `krauter`, `frischkase`; `Paprikachips`; `Vollmilchschokolade` into `vollmilch`, `schokolade`; no split: `Mineralwasser` (`mineral` and `wasser` are not in the list), `Joghurt` (short), a term only partly covered (`erdbeerxyz`), an over-long term (41 letters), umlaut spelling `Kraeuterfrischkaese`; empty and null input; `loadWords` with a throwing reader returns the empty set; determinism; at most 4 parts.
- `OpenSearchSearchQueryTest` (mocked client, existing style with `SearchRequestCapture`): split term produces 6d with two `must` matches on `name.compound` and no 6c; no split term keeps 6c (existing assertions unchanged); old index without `name.compound` has neither; mixed query `milka vollmilchschokolade` gives three units; a `compoundSplitter` that throws gives clause 6c and no exception.
- `SearchQualityTest` against real OpenSearch: the quality rows below.

## Data shapes

No persisted data. Query rows appended to `queries.csv` (format `query,relevantIds,kind[,top1]`): `Erdbeerjoghurt 500g,95,compound-query,95`, `Joghurt Erdbeer,95,compound-query` is NOT added (not a compound query). Candidates to measure first (task 3.1): `Vanillejoghurt 500g`, `Paprikachips 140g`, `Bio Erdbeerjoghurt`. Only rows that make sense as a shopper would type them and whose expected product exists; ids come from `belegplan.json` or `extra-products.ndjson`.

## Risks / Trade-offs

- Stricter match for split queries: a product named "Erdbeeren Joghurt-Dessert" matches (both parts present) but "Joghurt mit Früchten" does not; shoppers typing `Erdbeerjoghurt` may expect it. The relaxed clauses (fuzzy, parts n-grams, 6b) still return it lower. Accepted.
- The splitter and the index filter share one list but two implementations (Java vs Lucene). A word list change needs no Java change; a different `min_subword_size` in `products-index.json` would. Task 2.4 adds a test that reads `min_word_size`, `min_subword_size`, `max_subword_size` from `products-index.json` and asserts the splitter constants equal them.
- The list has 10 words today, so the effect is small until the team grows it (open question 2).
- Merge conflict with EP-44 in `OpenSearchService.java`.

## Migration

None. Deploy backend; works on the existing index version that has `name.compound`. On an index without it, no compound clause at all (unchanged).

## Open questions for the team

1. Real shopper queries with compound words (not self-written ones): without them the numbers are on a self-written set.
2. Who grows `compound_words_de.txt` after the pilot (EP-42 question 2, still open), and may it be extended without a quality row?
3. Should Fugen elements (`Schokoladensorte`, `Erdbeeren` as plural) be handled by the splitter (a small suffix list) or stay out?
4. Is strictness acceptable (one-part products ranked lower for a compound query), or do shoppers expect them near the top?
