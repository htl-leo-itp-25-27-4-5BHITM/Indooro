## 0. Preconditions

- [x] 0.1 Confirm `add-simulation-lab-core` (EP-08) and `add-positioning-benchmark-harness` (EP-09) are merged: `pip install -c tools/sim-lab/constraints.txt -e "tools/sim-lab[dev]" && simlab benchmark --help` lists `run`, `check`, `baseline`, `report`, `audit`; `ls tools/sim-lab/benchmark/schema/indooro-benchmark-result-1.schema.json`.
- [x] 0.2 Read the merged result schema and `indooro_sim/bench/{metrics,stats,runner}.py`. Write down in the PR description the exact names used by this change: `aggregates[]` and `summary` fields, calibration fields, per-run `origin` (if any), the file names written by `--keep-replay` (design assumes `<base>.jsonl`, `<base>.layout.json`, `<base>.comparison.json`) and how a run in the result maps to its base name, where calibration bins and paired differences sit in the result (EP-09 D7 does not name them), the signature of `compute_run_metrics` and the record fields. Adjust `design.md` D3/D4 in this change if they differ; only `load.py` and `epochs.py` may depend on these names.
- [x] 0.3 Record the starting state: `git log -1 --format=%H`, `ls tools/sim-lab/indooro_sim/bench/htmlreport 2>&1` (expected: absent), `python3 --version`, `pytest tools/sim-lab/tests -q` passes.
- [x] 0.4 Create branch `eng/add-benchmark-report-generator`; run `npx -y @fission-ai/openspec@1.3.1 validate add-benchmark-report-generator --strict`.

## 1. Fixtures and provenance first (tests first)

- [x] 1.1 Create `tools/sim-lab/tests/htmlreport/fixtures/`: `result-simulated.json` (two strategies, two scenarios, families `matched` and `mismatched`, one exploratory cell, one failed audit variant as `result-audit-failed.json`), `result-external.json` (dataset name `fixture-dataset`, and a `_note` that it is a test fixture, not data), `result-mixed.json`, `result-bad-schema.json`, and a kept-replay directory `replay/` with two tiny runs (truth recording, layout, comparison/2 output) made by the EP-09 stub (`tests/bench/stub_replay.py`) with a fixed seed. Fixtures are hand-sized (under 50 KB together) and contain no real data.
- [x] 1.2 Write `tests/htmlreport/test_provenance.py`: label text table for the three origins (exact strings of design D5), `MissingProvenance` from the figure and table builders, `check_provenance` on good HTML, on HTML with a removed `data-origin`, on an SVG without the bottom text, on a foreign origin string; expected to fail until 2.1.
- [x] 1.3 Write `tests/htmlreport/test_svg.py`: deterministic output for fixed input (golden strings for a three-point CDF and a stacked bar), fixed decimals, no `http`, escaping of a hostile label, bottom label element present in every builder.

## 2. Building blocks

- [x] 2.1 Implement `tools/sim-lab/indooro_sim/bench/htmlreport/provenance.py` (`Provenance`, origin table, `figure()`, `table()`, `MissingProvenance`, `check_provenance`) per design D5; no import from `indooro_sim.bench`.
- [x] 2.2 Implement `svg.py`: `stacked_bar`, `dot_interval`, `step_curve`, `marker_set`, `forest`, `reliability`, axis and tick helper with fixed rounding, marker shapes and hatch patterns per strategy index, bottom label strip, `<title>` and `aria-label`; standard library only. Make 1.3 pass.
- [x] 2.3 Implement `tables.py` (rows to escaped `<table>` with caption, `n` columns, the "no clear difference" rule, "insufficient data (n)" cell text) and tests `tests/htmlreport/test_tables.py` (interval containing zero, escaping, number formatting).
- [x] 2.4 Implement `load.py`: schema validation (reuse the EP-09 schema file and loader), origin rule of design D2, strategy order and index, `Provenance` construction from `origin`, `label`, `corpus`, `suite`, dataset name; tests for bad schema, mixed origins, missing `aggregates`.

## 3. Epoch-level data

- [x] 3.1 Write `tests/htmlreport/test_epochs.py` with the fixture replay directory: pooled error samples per strategy equal a hand-computed list, zone statistics (median, P90, n, insufficient flag at 30), failed epoch counts, missing-run warning, consistency check failure when one expected metric is altered; expected to fail until 3.2.
- [x] 3.2 Implement `epochs.py`: discover runs in `--replay-dir`, call `compute_run_metrics` for each, compare the four metrics with the result within 1e-9, pool per strategy and per (layout, zone), type-7 percentiles through the EP-09 function (do not write a second percentile function). Make 3.1 pass.

## 4. Sections and page

- [x] 4.1 Write `tests/htmlreport/test_report.py`: build from `result-simulated.json` with and without the replay directory; assertions of the spec scenarios (banner text, four shares together in every aisle row, seeds count, "AUDIT FAILED" with exit 0, smoke wording, no verdict words, no `<script`/`http`/`<img`, `data-origin` on all `<figure>`, `<svg>`, `<table>`, bottom text in every SVG, byte equality of two runs, external result has no "SIMULATED" anywhere, hostile strategy id escaped, at least one table per figure); expected to fail until 4.2.
- [x] 4.2 Implement `sections.py` (banner, headline F1 with table, scenario table, differences F4, CDF F2a or markers F2b, zones F3, calibration F5, exploratory cells and warnings, run identity from the result and optional `run.json`, fixed "What this report does not show" text) and `page.py` (document skeleton, CSS with system font stack, print stylesheet, Content-Security-Policy meta, table of contents with in-page anchors only).
- [x] 4.3 Implement `cli.py` and register `simlab benchmark html` in the EP-09 `benchmark` group (one added subcommand; do not edit other subcommands); exit codes 0, 2, 3 per design D1; test with `tests/htmlreport/test_cli.py` (no output file on exit 2 or 3, file written atomically on 0, `--title` escaped).
- [x] 4.4 Run `pytest tools/sim-lab/tests/htmlreport -q` and the whole `pytest tools/sim-lab/tests -q`; fix until green. Check size: the sample report generated from the fixtures stays below 300 KB. _Review 2026-12-06: pytest 1181 passed / 8 skipped (htmlreport 71); sample report from fixtures 31-39 KB._

## 5. Documentation and sample

- [x] 5.1 Write `tools/sim-lab/docs/BENCHMARK_REPORT.md`: command, inputs, how to keep replay files (`simlab benchmark run --keep-replay DIR`), sections and what each figure shows, labelling rule per origin, what the report never shows, how to add a figure (builder must take a `Provenance`).
- [x] 5.2 Add one paragraph and one example command to `tools/sim-lab/README.md` (shared file; keep the change to one paragraph).
- [x] 5.3 Generate `tools/sim-lab/docs/samples/benchmark-report-fixture.html` from the fixtures with the command of 5.1 and commit it; add a test that regenerating gives identical bytes (guards drift of the code and the sample).
- [ ] 5.4 (Mensch: team) Read the sample report in a browser (also printed to PDF) and confirm that the label is visible and understandable on every figure; note remarks in the PR description. Not claimed by the routine.

## 6. Final verification

- [x] 6.1 `cd tools/sim-lab && pip install -c constraints.txt -e ".[dev]" && pytest tests -q` passes on Linux without network.
- [x] 6.2 With the EP-09 stub replay: `simlab benchmark run --suite smoke --keep-replay /tmp/keep --out /tmp/res` (or the documented stub invocation) followed by `simlab benchmark html --result /tmp/res/result.json --replay-dir /tmp/keep --out /tmp/report.html` exits 0; `grep -c 'data-origin' /tmp/report.html` is greater than the number of figures plus tables counted by the test helper.
- [x] 6.3 `grep -R -n -E "https?://|<script" tools/sim-lab/indooro_sim/bench/htmlreport tools/sim-lab/docs/samples` shows no match inside generated markup (documentation links excluded).
- [x] 6.4 `git diff --stat origin/eng/integration` shows changes only under `tools/sim-lab/` (and this change's OpenSpec files); no workflow, product code or Lab file.
- [x] 6.5 `npx -y @fission-ai/openspec@1.3.1 validate add-benchmark-report-generator --strict` passes.
