## Why

`docs/engineering/routine/SCENARIO-MATRIX.md` (row EP-70, "Benchmark inputs are synthetic, seeded and labelled", scenario "No production claim in text") is `partial`: `backend/indooro_server/src/test/java/at/htl/perf/PerfReportTest.java` asserts that the generated report carries `claims` = "none (no production numbers)" (lines 30 and 60), but no test reads a hand-written document. The benchmark README `backend/indooro_server/src/test/resources/perf/README.md` is the place where a sentence like "search answers in 40 ms" or "handles 500 concurrent users" would be added by a well-meaning change, and nothing would stop it. Program rule (`docs/engineering/CLOUD-ROUTINE.md` section 0): never state that something was measured by the team; simulator output is `simulated`.

Verified 2026-12-07 on `eng/integration`:

- The perf README exists (`backend/indooro_server/src/test/resources/perf/README.md`, plus `budgets.json`); it states "No production numbers exist; none are claimed here." and contains no number with a time, rate or capacity unit in prose (a probe with the unit set below finds 0 matches in it and in `tools/sim-lab/benchmark/corpus/README.md`).
- `scripts/docs/` holds three checkers with `node:test` tests (`check-doc-references.mjs`, `check-scenario-matrix.mjs`, `check-technology-study.mjs`) with JSON configuration files carrying reasons for exceptions. The workflow `.github/workflows/docs-check.yaml` runs `node --test "scripts/docs/*.test.mjs"` and the two repository checkers on pull requests; its path filter does NOT cover `backend/indooro_server/src/test/resources/**` (`backend/**/src/main/**` is the only backend line; `tools/**` is already in the filter, so the corpus README needs no new line), so an edit of the perf README alone would not trigger it.
- No other change covers this. `add-ci-gates-for-simulated-outputs` (EP-84) checks that committed generated files reproduce; `add-benchmark-report-generator` and EP-83 label generated reports; `compare-positioning-technologies-study` has its own checker for its own study (`FIGURE_RE`, tags per figure). None scans hand-written benchmark prose. A blanket scan of `tools/sim-lab/docs/*.md` is not sensible: they carry dozens of simulated-time durations ("260 s", "25 minutes"; the unit probe of design decision 2 finds 67 matches in the 9 files of `tools/sim-lab/docs/*.md`, probe of 2026-12-07) that are run lengths of the model, not claims.

## What Changes

- New checker `scripts/docs/check-benchmark-claims.mjs` (Node built-ins only) with configuration `scripts/docs/benchmark-claims-check.json`. For each document of the `include` globs it reports a number with a latency, throughput or capacity unit (`ms`, `µs`, `ns`, `msec`, `milliseconds`, `s`/`seconds`/`minutes`, `req/s`, `qps`, `ops/s`, `users`, `concurrent ...`) when neither the word `synthetic`/`simulated` (or German `synthetisch`/`simuliert`) nor an allow-list entry is in the same paragraph. Code spans, fenced code, link targets and URLs are ignored.
- Per document the checker also requires the disclaimer words listed in the configuration (`requireMention`, for the perf README: `synthetic` and `production`), so deleting the "no production numbers" paragraph fails too.
- Allow-list entries (`doc`, `text`, `reason` of at least 20 characters); an entry that matches nothing fails (`STALE_ALLOW`), like the stale-budget rule of EP-70.
- Negative control: committed fixtures `scripts/docs/fixtures/benchmark-claims/` (one document with an unlabelled "40 ms", one labelled equivalent) and a test that copies the real perf README, appends an unlabelled claim and expects exit 1.
- New step "Benchmark documents" in `docs-check.yaml` and the one missing path filter line for the perf resources (`tools/**` already covers the corpus README); scenario matrix row set to covered in the same PR.

## Capabilities

New capability `benchmark-documentation-claims` (ADDED only). Checked with `ls openspec/specs` and a grep of unarchived deltas: the name is free. Related, not modified: `backend-performance-benchmarks` (EP-70, delta not yet archived), `documentation-integrity` (EP-30 delta).

## Impact

- Files: new `scripts/docs/check-benchmark-claims.mjs`, `scripts/docs/check-benchmark-claims.test.mjs`, `scripts/docs/benchmark-claims-check.json`, `scripts/docs/fixtures/benchmark-claims/*.md`; edited `.github/workflows/docs-check.yaml` (one step, path lines; shared with other docs changes, add lines only), `docs/engineering/routine/SCENARIO-MATRIX.md` (one row, status), `.github/test-inventory.json` only if its `scripts/docs/` entry needs no change (verify, task 0.3). Estimate 250 to 400 changed lines (guess).
- No product code, no API, no migration, no dependency. Cloud class 1 (Linux, Node only, no network).
- Depends on EP-70 (merged: the README exists). Soft: EP-84 (no overlap, different artefact class). Lane `docs`.
- NOT in the change: scanning `tools/sim-lab/docs/*.md`, `docs/**` or the generated `BASELINE.md` report block; judging whether a statement is true; prose without a number; images; the generated report (already covered by `PerfReportTest`); a "measured" word list.
