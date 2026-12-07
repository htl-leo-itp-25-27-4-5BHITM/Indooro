## Context

The perf README is short, English, uses tables and fenced code. The only sentence class that must never appear is a performance or capacity statement presented as fact. A semantic check is impossible; a lexical one can be made narrow because the README legitimately contains almost no quantities with units (counts are unit-less: `moveEvaluations`, `hitsTotal`).

## Goals / Non-goals

Goals: a failing CI step when a number with a time, rate or capacity unit appears in a benchmark document without a nearby `synthetic`/`simulated` label; disclaimer cannot be deleted silently; false positives resolved in a reviewed file with reasons; negative control proves the rule fires.
Non-goals: truth of statements; documents outside the include list; German/English grammar; the generated report (EP-70 test).

## Decisions

1. **Scope by explicit include globs**, not the whole of `docs/`: `backend/indooro_server/src/test/resources/perf/**/*.md` and `tools/sim-lab/benchmark/corpus/README.md`. Alternative "all markdown with benchmark in the name": rejected, `tools/sim-lab/docs/*.md` has simulated run lengths ("100 s") that would need dozens of allow entries and teach people to ignore the check. A glob matching no file is a configuration error (exit 2), as in `check-doc-references.mjs`.
2. **Quantity pattern** (after stripping fenced code, inline code, link targets, URLs): `(?<![\w.\-/])\d[\d.,]*\s?(UNIT)(?![\w])`, UNIT = `ms|msecs?|[µμ]s|us|ns|milliseconds?|microseconds?|nanoseconds?|s|secs?|seconds?|minutes?|mins?|req/s(ec)?|requests?/s(ec)?|\w+ per (second|minute)|qps|rps|ops/s|users?|concurrent\s+\w+|visitors?`, flags `giu` (units are case-insensitive). Fenced code and inline code are blanked with spaces of equal length (not removed), so reported line numbers stay those of the file. Probe of 2026-12-07 with this pattern: 0 matches in the perf README and in the corpus README; it flags "40 ms", "40ms", "40 msec", "2.5s", "500 req/s", "500 concurrent users", "1,200 Users" in a test file. Not units: `m`, `cm`, `%`, `percent`, `MB`, "cells", "beacons", "queries" (counts, not performance). Alternative: any number: rejected (README is full of cell counts such as 1000x1000).
3. **"Nearby" = same paragraph** (blank-line separated block; a table is one block, a heading is its own block). Simple, explainable, and a label in the table header covers the table. Alternative: N lines window: arbitrary. Alternative: per-document banner: would hide a claim in a long document.
4. **Label words**: `synthetic|simulated|synthetisch|simuliert`, case-insensitive. The word `measured` is not a label and not a trigger.
5. **requireMention** per document (`perf/README.md`: `synthetic`, `production`): keeps the disclaimer. Plain strings, case-insensitive.
6. **Allow-list** `{doc, text, reason}`: `text` is a literal substring of the offending line (the match is then suppressed); `reason` at least 20 characters; an entry that suppresses nothing fails (`STALE_ALLOW`), so the list cannot rot. Initially empty (probe: 0 findings).
7. **Exit codes** as the sibling checkers: 0 clean, 1 findings, 2 usage or configuration error. Output `<doc>:<line>: UNLABELLED_QUANTITY "<match>"`, `MISSING_MENTION <word>`, `STALE_ALLOW <text>`.

## Data shapes

```json
{ "include": [{"glob": "backend/indooro_server/src/test/resources/perf/**/*.md", "requireMention": ["synthetic", "production"]},
              {"glob": "tools/sim-lab/benchmark/corpus/README.md", "requireMention": ["synthetic"]}],
  "labels": ["synthetic","simulated","synthetisch","simuliert"],
  "allow": [{"doc": "...", "text": "...", "reason": "..."}] }
```

## Error cases

Unreadable or missing included file: exit 2. Unknown config key, allow entry with short reason: exit 2. CRLF files: split on `\r?\n`. A number in a table cell and the label in the paragraph above the table, separated by a blank line: finding (fix by moving the label or allow-listing).

## Risks

False positives: a future legitimate sentence "10 users of the admin UI reviewed the layout" would be flagged; resolve by adding `synthetic`/`simulated` if true, or an allow entry with reason. False negatives: written-out numbers ("forty milliseconds"), `ms` in a different language, a claim without a number ("very fast"). Accepted; the rule is a tripwire, not a proof. The check cannot see a claim in another document.

## Migration

None. The path filter of `docs-check.yaml` gets one line (`backend/indooro_server/src/test/resources/perf/**`; `tools/**` already covers the corpus README); the first run on the branch proves it triggers.

## Open questions for the team

- Should `tools/sim-lab/docs/BENCHMARK.md` and `BENCHMARK_REPORT.md` join the include list after an allow-list review of their simulated run lengths? (Not decided here.)
- German written-out units ("Millisekunden") are not matched; add if documents turn German.
