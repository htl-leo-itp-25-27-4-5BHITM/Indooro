# benchmark-documentation-claims Specification

## Purpose
Defines the check that benchmark documents carry no unlabelled latency, throughput or capacity quantity and keep their disclaimer words. Implemented in `scripts/docs/check-benchmark-claims.mjs` with configuration `scripts/docs/benchmark-claims-check.json`, run by `.github/workflows/docs-check.yaml`.
## Requirements
### Requirement: Benchmark documents carry no unlabelled performance quantity
Every document selected by the `include` globs of `scripts/docs/benchmark-claims-check.json` SHALL NOT contain, outside fenced code, inline code, link targets and URLs, a number directly followed by a latency, throughput or capacity unit (`ms`, `msec`, `milliseconds`, `µs`, `ns`, `s`, `sec`, `seconds`, `minutes`, `req/s`, `<word> per second`, `qps`, `ops/s`, `users`, `concurrent <word>`; case-insensitive) unless the same paragraph contains `synthetic`, `simulated`, `synthetisch` or `simuliert` (case-insensitive) or the line is covered by an allow-list entry.

#### Scenario: Unlabelled latency claim
- **GIVEN** an included document with the paragraph "Search answers in 40 ms."
- **WHEN** `node scripts/docs/check-benchmark-claims.mjs` runs
- **THEN** it prints `<doc>:<line>: UNLABELLED_QUANTITY "40 ms"` and exits with code 1

#### Scenario: Labelled quantity in the same paragraph
- **GIVEN** an included document with the paragraph "On synthetic input the simulated run takes 40 ms."
- **WHEN** the checker runs
- **THEN** no finding is printed for it and the exit code is 0

#### Scenario: Label in another paragraph does not count
- **GIVEN** an included document whose first paragraph says "All inputs are synthetic." and whose second paragraph, after a blank line, says "Search answers in 40 ms."
- **WHEN** the checker runs
- **THEN** it prints `<doc>:<line>: UNLABELLED_QUANTITY "40 ms"` for the second paragraph and exits with code 1

#### Scenario: Reasoned allow entry suppresses a finding
- **GIVEN** an included document with the line "10 users of the admin UI reviewed the layout." and an allow entry whose `doc` and `text` ("users of the admin UI") match it and whose `reason` has at least 20 characters
- **WHEN** the checker runs
- **THEN** no finding is printed for that line, no `STALE_ALLOW` is printed and the exit code is 0

#### Scenario: Counts and code are not claims
- **GIVEN** an included document with "1000 cells per side", a table cell `moveEvaluations` and a fenced block containing `took 5 ms`
- **WHEN** the checker runs
- **THEN** no finding is printed

#### Scenario: Negative control on the real README
- **GIVEN** a copy of `backend/indooro_server/src/test/resources/perf/README.md` with one appended paragraph "Throughput is 500 req/s."
- **WHEN** the checker runs on the copy with the real configuration
- **THEN** it exits with code 1 and names the appended line

### Requirement: Disclaimer words cannot disappear
Each include entry SHALL list `requireMention` words; the checker SHALL report `MISSING_MENTION <word>` for a word absent from any file the glob matches.

#### Scenario: Disclaimer paragraph deleted
- **GIVEN** the perf README with the word `production` removed everywhere
- **WHEN** the checker runs
- **THEN** it prints `MISSING_MENTION production` for that file and exits with code 1

### Requirement: Exceptions are reasoned and cannot go stale
An allow-list entry SHALL have `doc`, `text` and a `reason` of at least 20 characters. The checker SHALL exit 2 for a shorter reason and report `STALE_ALLOW` (exit 1) for an entry whose `text` matches no offending line. A glob that matches no file SHALL exit 2.

#### Scenario: Allow entry that no longer matches
- **GIVEN** an allow entry whose `text` occurs in no line of its document
- **WHEN** the checker runs
- **THEN** it prints `STALE_ALLOW` with the entry text and exits with code 1

#### Scenario: Reason too short
- **GIVEN** an allow entry with `reason` "ok"
- **WHEN** the checker runs
- **THEN** it exits with code 2 naming the entry

### Requirement: The check runs in the Docs check workflow
`.github/workflows/docs-check.yaml` SHALL run the checker on pull requests, and its `pull_request` and `push` path filters SHALL include `backend/indooro_server/src/test/resources/perf/**`. The corpus README is already covered by the existing filter line `tools/**`.

#### Scenario: README-only pull request
- **GIVEN** a pull request that changes only `backend/indooro_server/src/test/resources/perf/README.md`
- **WHEN** the workflow file is read (the test of task 1.4 parses its text; the run itself is observed in task 3.5)
- **THEN** the `Docs check` workflow runs and its step `Benchmark documents` executes the checker

