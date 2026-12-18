## Context

Two components read `opensearch/compound_words_de.txt`:

1. Index side: `ProductIndexDefinition.json()` calls `injectCompoundWords(parseCompoundWords(readResource(COMPOUND_WORDS_RESOURCE)))` and writes the words into `settings.analysis.filter.de_decompound.word_list` of the created index. Filter `dictionary_decompounder`, `min_word_size` 8, `min_subword_size` 4, `max_subword_size` 15, `only_longest_match` false: for every token of 8 or more letters it emits the token and every dictionary word (4 to 15 letters) found anywhere inside it, at the position of the token. Used by `de_compound_index` (whitespace tokenizer, `lowercase, de_wdg, german_normalization, de_fold, de_decompound, de_stem`) and `de_compound_search` for the subfield `name.compound`.
2. Query side (EP-96): `CompoundQuerySplitter.split(term)` reads the same file once, splits a term of 8 to 40 letters into 2 to 4 parts by dynamic programming, all or nothing.

Today the file has 10 words. `wasser` finds `Mineralwasser` only through `name.parts` (n-grams 3 to 12 of the edge-free `de_parts_index`). Lucene's filter matches substrings, not word boundaries, so adding a word can also create accidental sub-tokens inside unrelated names (a listed `kern` would sit in "Kernseife"). That is the over-splitting risk and the reason the extension needs a guard, not just more words.

## Goals / Non-Goals

Goals:
- Common product parts that occur as parts of compounds in the committed catalogue are in the list, so part queries and compound queries reach `name.compound`.
- Every listed word is justified by a reviewed fixture line; no accidental sub-token is emitted for any committed catalogue name.
- The search-quality floors do not fall; the perf budgets are raised only deliberately.
- Reproducible: another person gets the same candidate list from the same two committed files with one command.

Non-goals: external dictionaries, automatic list generation without review, Fugen/inflection rules, index mapping changes, changing the limits, real pilot names.

## Decisions

### D1. Verify first (tasks 1.x), numbers from this planning session

Reproduce with: `python3 scripts/search/derive_compound_candidates.py` (task 2.1) or, before it exists, count tokens of 8 or more letters of `demoproducts.ndjson` and `extra-products.ndjson` after lowercase and umlaut folding: 63 tokens, about 37 genuine compounds. A Python model of the filter over those names with the current list gives 4 emitted sub-words in total; with a candidate list of 59 parts it gives 125. Parts that are the whole query of an existing `queries.csv` row and the products they would newly reach through `name.compound`: `milch` adds 9001 (Vollmilchschokolade, not in the row's `relevantIds`), `apfel` adds 5, 6, 83 (Apfelmus, Apfelsaft), `banane` adds 64, 65, `wasser` adds 9003; `hafer`, `chips`, `pizza`, `tomaten`, `spinat`, `orange`, `obers` add only relevant ids. All of these products already match through `name.parts`, so the expected change is in ranking, not in recall; this is a model, not a measurement, and the gate in task 3.2 decides.

### D2. Evidence rule instead of "a query needs it"

A word may be in the list only if (a) it is a listed part of a line in `compound-parts.csv`, (b) that line's token occurs in the committed catalogue (`demoproducts.ndjson`, `extra-products.ndjson`) or is a `compound-query` row of `queries.csv`, (c) the concatenation of the line's parts equals the folded token, (d) the Java model of the filter emits for no committed catalogue token a sub-word that is not a part of that token's fixture line. Rule (d) is the over-splitting guard: a new accidental substring fails the test with the token and the sub-word. A person decides each split (the fixture), the test proves consistency. The old rule is kept as a special case: the 10 existing words are in the fixture with `source=query` or `catalogue`.

Changed assertion, stated openly: `CompoundQuerySplitterTest.doesNotSplitWhatTheListCannotCoverCompletely` asserts today that `Mineralwasser` is not split ("mineral and wasser are not in the list"). That assertion documents the old list, not a requirement. The ADDED requirement of this change makes the opposite true, so the assertion is moved (not deleted) into the split test, and the no-split intent of the test stays through `Erdbeerxyz`, `xyzerdbeer`, `Joghurt`, `Schokolade` and a new real term whose part is shorter than 4 letters. The PR body lists this edit under "Spec-driven test changes".

Alternatives: (1) keep the "a query needs it" rule and add rows to `queries.csv` for each word: rejected, the gate then grows with the list and each part query needs a hand-judged relevant set; (2) generate the list from the catalogue automatically (longest-common-substring or frequency): rejected, produces wrong splits ("tomatenmark" as "mat"+...) and no human decision; (3) a Lucene `hyphenation_decompounder`: rejected in EP-42 D3 (external XML asset, licence); (4) a pretrained German word list or a dictionary file: forbidden (no external dataset, CLOUD-ROUTINE section 0).

### D3. Data shapes

`compound-parts.csv` (UTF-8, `;` separated because parts are joined by `|`, header line `token;parts;source`, `#` comments allowed):

```
mineralwasser;mineral|wasser;catalogue
toilettenpapier;toiletten|papier;catalogue
tomatenmark;tomaten|mark;catalogue
erdbeerjoghurt;erdbeer|joghurt;query
```

`token` and parts are folded like the index (`ProductIndexDefinition.normalizeRule`: lowercase, umlauts resolved, `ß` to `ss`, so `küchenrolle` is `kuchenrolle`, `frischkäse` is `frischkase`). Fugen letters stay inside the part (`toiletten`, `sonnenblumen`, `tomaten`, `orangen`). Words as parts that are themselves complete products ("schokolade", "pizza") are allowed; the filter never splits a token into itself (it requires the sub-word to differ from the whole token).

`compound_words_de.txt` = header comment plus the sorted unique union of all parts. The file stays the single source for index and splitter; the fixture is test-only.

First proposal for the allow-list (a guess to be confirmed in task 2.3 by a person reading each line, derived from the committed names; not all of these may survive the over-split check): mineral, wasser, apfel, saft, frisch, milch, frucht, hafer, drink, flocken, kuchen, papier, rolle, hand, tucher, mull, beutel, nudel, sauce, oliven, orangen, sonnenblumen, tiefkuhl, pizza, toiletten, tomaten, mark, wasch, mittel, weich, spuler, zahn, pasta, beeren, bananen, chips, dusch, rahm, spinat, schlag, obers, fisch, stabchen, fertig, gericht, feucht, allzweck, reiniger, multivitamin, plus the 10 existing words. Excluded by size: "gel", "oel", "mix", "tee". Questionable and to be checked by the guard: `kuchen` (also a food word: "Küchenrolle" is Küche+n+rolle, a different word after folding; the folded fixture token `kuchenrolle` would give part `kuchen`, which also matches the cake; default: NOT listed. The routine leaves `kuchen`, `hand`, `mark`, `weich`, `frisch`, `mittel`, `fertig` out; the team may add them after answering open question 3, task 5.5), `hand`, `mark`, `weich`, `frisch`, `mittel`, `fertig` (short, common, risk of false sub-tokens in names outside the demo catalogue; the guard sees only committed names).

Implementation refinement (found while writing the guard): a fixture line also carries the segments that are NOT listed, marked with the prefix `~` (`apfelmus;apfel|~mus;catalogue`, `kuchenrolle;~kuchen|rolle;catalogue`). The listed pieces are the parts (4 to 15 letters, must be in the word list); a `~` piece is a left-out segment (shorter than 4 letters, ambiguous, or dropped to fit the budget) that must NOT be in the word list; all pieces concatenate to the token (rule D2 c unchanged). Reason: a listed word is also emitted inside tokens whose remainder is no listed word (`apfel` in `apfelmus`, `joghurt` in the catenated `biojoghurt` of "Bio-Joghurt", `erdbeer` in `erdbeeren`), and rule D2 d needs a fixture line for every such token. Tokens are the tokens of the real index chain, including the catenation of `word_delimiter_graph` (`Bio-Äpfel` gives `bioapfel`), which the gated test checks against `_analyze`. The ambiguous words of the default are therefore documented in the fixture as `~kuchen`, `~hand`, `~mittel`, `~weich`, and the test fails if one of them is listed. After the budget trim (D8) the list has 30 words (the full list of 48 measured 830 for `tokens.compound`, the trimmed 798).

### D4. The Java model and the Lucene check

`DictionaryDecompounderModel` (test code): for a folded token of at least 8 letters, emit every `s[i..i+L)` with `4 <= L <= 15` that is in the word set and is not the whole token (Lucene's `DictionaryCompoundWordTokenFilter` behaviour with `only_longest_match=false`). It is intentionally tiny and is NOT the authority: it gives the fast, Linux-without-Docker feedback. The authority is the real Lucene filter through `_analyze`. Because the model can drift (for example in how Lucene treats a sub-word equal to the whole token, or overlapping words), the gated test `CompoundWordListAnalysisTest` builds the index from `ProductIndexDefinition.json()` and compares `_analyze` of `name.compound` for every fixture token with the model, after removing the stem step (compare through `de_decompound` only: a temporary analyze request with an explicit filter chain `lowercase, german_normalization, de_fold, de_decompound` using the settings of the created index, or by comparing stemmed forms on both sides if the explicit chain is not allowed; implementation chooses and states which in the PR). The gated test also asserts the over-splitting rule (D2 d) on the real filter: for every catalogue token of 8 or more letters, the `_analyze` sub-tokens through `de_decompound` are a subset of that token's fixture parts, so a model that under-reports cannot hide an accidental sub-word. If the real filter and the model differ, the model is fixed, never the assertion. Token count effect: `tokens.compound` of `search.analyze.demo` rises by about 120 for the full list (model estimate, a guess); the real value is measured in task 4.1 and decides the list size (D8).

### D5. Search-quality gate

No floor is lowered. `SearchQualityTest` is run before the change (task 0.2) and after each of: list extended (3.1), rows added (3.3). Per kind (`compound`, `compound-query`, `plain`, `partial`, `ranking`, `category`, ...) and global the new value must be at least the committed floor minus tolerance 0.02 for every metric; the aim is no loss at all. If a kind falls: first drop the questionable part lines (D3), then re-measure; do not edit `baseline.json` downwards and do not raise `tolerance`. Improvements are copied from `target/search-quality-baseline-candidate.json` only (measured values), as the test message and `SEARCH_REINDEX.md` section "Anfrage hinzufügen" prescribe. New rows: at most 6, appended, existing rows unchanged, relevant ids hand-checked in the catalogue.

### D6. Reindex and rollout

The word list is in the index settings, so an existing `products` / `products_vN` index keeps the old list. After merge and backend release: (Mensch: Betrieb) `POST /api/admin/index/reindex` (new `products_vN+1`), compare counts, quality check, activate the alias as in `SEARCH_REINDEX.md` steps 1 to 4; rollback as there. No data migration, no Flyway, no API change. Mixed state (backend with new list in `CompoundQuerySplitter`, index with old list): for a split query term, clause 6d requires each part as a sub-token of `name.compound`; on the old index the part tokens do not exist for `Mineralwasser`, so 6d does not match, but clauses 1 to 5 and the parts clause still find it. The shopper sees the result list as before, only the new ranking benefit is missing. Therefore the order "reindex, then activate" is not a precondition for correctness, only for the benefit; this is checked in task 3.2 by running `SearchQualityTest` once with an index built from the old list (git stash of the list) and the new Java list, and quoting that no floor falls.

### D8. Perf budget `search.analyze.demo.tokens.compound`: stay within it

The budget (recorded 725, max 798, `perf/budgets.json`, owner EP-70) is a gate. Raising it to let this change through would weaken it (CLOUD-ROUTINE sections 3d/3e), so the routine does not raise it. Design: measure first (task 4.1: `SearchIndexWorkBenchmarkTest` against OpenSearch 2.9.0, value of `target/perf-report.json`, not the Python or Java model), then order the fixture lines by value (parts that are queries of existing quality rows or that occur in the most catalogue names first) and keep only as many as keep the measured `tokens.compound` at most 798, with the remaining lines kept in the PR body as proposed additions. Every other `search.*` metric must also stay within its `max`. If the team wants the full list it decides TD-20 `(Mensch: Budget bestätigen)`: raise `max` in a separate commit with `revision` incremented, `changeReason`, the measured value, the command and the date named, within the `headroomPercent` rule of `PerfBudgetsTest`.

### D7. Reproducible derivation script

`scripts/search/derive_compound_candidates.py`: arguments none (reads `demoproducts.ndjson`, `backend/indooro_server/src/test/resources/search-quality/extra-products.ndjson`, `compound-parts.csv`, `compound_words_de.txt` relative to the repository root, found from the script path). Output (stdout, deterministic, sorted): tokens of 8 or more folded letters that have no fixture line, each with the sub-words the current list already emits; second section: fixture lines whose token no longer exists in the catalogue. Exit code 0 always (a report, not a gate; the gate is `CompoundWordListTest`). Python standard library only, no network. A Python test is not added (the script is a helper; its output is checked by the pure Java test indirectly through the fixture).

## Error cases

- A fixture line with a part shorter than 4 or longer than 15 letters: `CompoundWordListTest` fails with the line.
- The file lists a word no fixture line uses: fails with the word.
- The model emits a sub-word outside the fixture parts for a committed name: fails with `token -> subword`; remedy: remove the word from the list or add it deliberately to that token's fixture line.
- Missing resource: `ProductIndexDefinition` already throws `IllegalStateException` at index creation; the splitter fails open. Unchanged.

## Risks

- A listed short part (`hand`, `mark`, `frisch`) creates sub-tokens in names that are not in the demo catalogue (pilot catalogue unknown). Mitigation: guard on committed names only; open question 1 (run the derivation on pilot names, locally, commit only reviewed parts).
- Query splitting side effect: longer parts lists make `CompoundQuerySplitter` split more query terms (for example `Toilettenpapier` into `toiletten`, `papier`); the all-parts `must` list could miss a product whose name spells the compound differently ("Klopapier" has no listed part). Measured by rows in task 3.3; other clauses remain.
- The perf budget is a gate and is not raised here (D8); the cost is a smaller first list.
- The Java model may drift from Lucene: gated analyze test (D4).
- Words are German-only and demo-catalogue-biased; retailer terms differ (EP-42 open question 2 stays open).

## Migration

Reindex on the pilot (D6), (Mensch: Betrieb). No schema or contract migration.

## Open questions for the team

1. May the pilot product names be exported, parts reviewed locally and only the reviewed parts committed? (The names stay out of the repository.)
2. Who owns `compound_words_de.txt` and `compound-parts.csv` after the pilot (EP-42 question 2, EP-96 question 2)?
3. Should the ambiguous part `kuchen` (cake) / `Küche` (kitchen) ambiguity be resolved by listing neither?
4. May the budget `tokens.compound` be raised to admit the full list (TD-20)? Until answered the list is trimmed to fit 798.
