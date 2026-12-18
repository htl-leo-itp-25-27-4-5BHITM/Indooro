## Context

`OpenSearchService.searchProducts` trims the query (`q = query.trim()`), and `compoundUnits(q)` splits it on `[\s\-]+` into terms, asks `CompoundQuerySplitter.split(term)` for parts and builds the units of clause 6d: the parts of every split term plus every unsplit term as is. If no term splits, the units are empty and clause 6c is used. `split` lowercases and folds umlauts (`ProductIndexDefinition.normalizeRule`) after `strip()`, then runs a dynamic-programming cover over the string; any character that is not part of a listed word makes the cover impossible. Reproduction in the proposal.

The index side (`de_compound_search`, `de_name_search`, `de_parts_search` in `products-index.json`) uses the `standard` tokenizer: a comma, full stop, quotation mark, bracket, `?` or `!` at the edge of a word never reaches the token filters. The shopper-visible effect today: "Erdbeerjoghurt," or a pasted list item "Erdbeerjoghurt." is analysed correctly by OpenSearch but not split by the splitter.

## Goals / Non-Goals

Goals: a term with non-alphanumeric characters at its edges splits exactly as the bare term does; the term text used in units carries no such characters; no change for terms without them.

Non-goals: interior punctuation, changing `q` for the other clauses (OpenSearch analyses them correctly already), changing hyphen handling, Unicode normalisation beyond what exists, the word list.

## Decisions

1. **Strip at the edges only, by `Character.isLetterOrDigit`.** Leading and trailing characters that are not letters or digits are removed. This equals what the standard tokenizer (Unicode text segmentation) does for the cases that matter (edge `, . ; : ! ? ( ) " ' « » „ “ …` and symbols such as `+ & % €`), keeps interior `'` and `.` (the tokenizer keeps `l'oreal`, `3.5`, `dr.oetker` as one token as well, so splitting them would diverge from the index), and keeps digits (`500g`, `7up`). Two deliberate deviations, both harmless because they only affect the unit text of clause 6d and never `q`: the Lucene standard tokenizer emits an emoji as a token of its own and keeps an edge underscore inside the word (`_Erdbeerjoghurt`), while `isLetterOrDigit` strips both, so "Erdbeerjoghurt😀" and "_Erdbeerjoghurt" now split and get clause 6d (before: no split, clause 6c).
   - Alternative: regex `\p{Punct}` strip. Rejected: misses Unicode punctuation (`„`, `“`, `…`, `«`).
   - Alternative: replace all non-letters with spaces and re-split. Rejected: changes interior behaviour (`3.5`, `l'oreal`) and the unit text, a wider change than the defect.
   - Alternative: strip in `searchProducts` once and use the result as `q` everywhere. Rejected: changes the text of clauses 1 (exact name `term` on `name.keyword`, "Nutella!" must not match like "Nutella"), 2, 3 and 7, hence scoring and the EP-42 baseline; the defect is only in the split.
2. **Where.** The helper is `static String stripEdgePunctuation(String)` in `CompoundQuerySplitter` (package-private, pure, null returns `""`). `split` calls it first (so every caller and test of the splitter gets the behaviour), and `compoundUnits` calls it before the splitter so the unsplit unit also loses the punctuation. The fake splitters of the existing tests (`service.compoundSplitter = term -> ...`) then receive stripped terms; the failure-log test (`CompoundQuerySplitterFailureLogTest`) is unaffected.
3. **Empty after stripping.** A term such as `-`, `&` or `...` becomes empty and is dropped, so it is no longer a (useless) unit. If the query consists only of such terms `compoundUnits` is empty and clause 6c stays as today.
4. **Quality data.** No row in `queries.csv`: with the demo catalogue, product 95 already ranks in the top 3 for `Erdbeerjoghurt 500g` through the fallback (existing row, measured by EP-96), so a punctuation row would not discriminate before and after and would change the per-kind counts in the shared `baseline.json` (`compound-query` queries 13, tolerance 0.02) for no signal. The discriminating checks are the request-shape tests (pure) and the ranking scenario with distractors (CI). `queries.csv` is read with a plain `split(",")` (`SearchQualityData`, no quoting), so a query containing a comma can never be a row; a row would have to use another character (`Erdbeerjoghurt! 500g`). If task 3.2 shows that such a row does fail before the fix, adding it is allowed in that task, with the measured values quoted; otherwise `queries.csv` and `baseline.json` stay untouched. `baseline.json` is never lowered.
5. **Length limits.** `MIN_TERM_LENGTH` (8) and `MAX_TERM_LENGTH` (40) apply to the stripped, normalised term, so `Erdbeerjoghurt,` (15 letters plus a comma) is judged like `Erdbeerjoghurt`.

## Data shapes

`stripEdgePunctuation("Erdbeerjoghurt,") = "Erdbeerjoghurt"`, `("(Erdbeerjoghurt)") = "Erdbeerjoghurt"`, `("\"500g\"") = "500g"`, `("...") = ""`, `("Erdbeer.Joghurt") = "Erdbeer.Joghurt"`, `("l'oreal") = "l'oreal"`, `(null) = ""`.

`compoundUnits("Erdbeerjoghurt, Milch")` returns `[erdbeer, joghurt, Milch]`; `compoundUnits("Erdbeerjoghurt, 500g")` returns `[erdbeer, joghurt, 500g]`; `compoundUnits("Erdbeerjoghurt?")` returns `[erdbeer, joghurt]`; `compoundUnits("Milch,")` (nothing splits) returns `[]`.

## Error cases and risks

- Behaviour change only for queries with edge punctuation that previously fell back to 6c; they get clause 6d, which is the intended EP-96 behaviour. A shopper cannot lose results this way that the bare term would find: 6d is the same clause the bare term gets.
- The splitter keeps its all-or-nothing rule and "never throws" contract; `stripEdgePunctuation` cannot throw (`Character` methods on code points, loop bounds checked).
- Surrogate pairs: iterate by code point so an emoji at the edge is removed whole.

## Migration

None. Query side only, no reindex, no index version.

## Open questions for the team

1. Should `q` (all clauses) be edge-stripped as well, so that "Nutella!" matches the exact-name clause (clause 1, `name.keyword`, boost 10, existing before EP-96)? That changes scoring of other clauses and needs its own quality measurement; not decided here. Until then "Erdbeerjoghurt," gets clause 6d but still no exact-name boost, as today.
