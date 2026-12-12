## Context

Verified state (worktree of `eng/integration`):

- `tools/sim-lab/` today contains only `indooro_sim/{estimators,layout,metrics,signal,walker}.py` and `experiments/`; there is no CLI, `pyproject.toml` or `tests/`. All of that is created by `add-simulation-lab-core` (EP-08; console script `simlab`, packages pinned in `constraints.txt`, tests under `tools/sim-lab/tests`, workflow `.github/workflows/sim-lab.yaml` with paths `tools/sim-lab/**`). This change therefore codes against the EP-08 and EP-09 designs and verifies the names in task group 0.
- EP-09 (`add-positioning-benchmark-harness`) defines: result `indooro-benchmark-result/1` with `schema`, `origin`, `label`, `suite`, `corpus {version, sha256}`, `simlab {version}`, `replay {binary, version}`, `strategies[]`, `cells[] {..., family, runs[] {seed, metrics, noFix, recovered}, summary{metric: {value, ci95[2], n}}}`, `aggregates[]`, `audit {checks[]}`, `warnings[]` (D7); metric definitions D4 including the aisle partition `aisleCorrect | wrongAisle | aisleUndecided | aisleFailed`; `compute_run_metrics` returning per-epoch records (`t`, truth cell, truth aisle id, estimate aisle id, outcome class, error) in memory only; `--keep-replay DIR` keeping per run the original recording with truth, the replay layout and the `indooro-position-comparison/2` output under one base name; a separate `run.json` for timing; Markdown report in D10. Exit codes 0, 2, 3, 4, 5.
- `tools/beacon-lab/src/report/renderHtml.ts` (`escapeHtml`, `sanitizeSvg`, print `@page` CSS) and `reportModel.ts` (`ORIGIN_TEXT` with only `real` and `synthetic`) are the existing HTML report of the Lab; they stay as they are.
- AD-1: aisle correctness is the primary metric and the four shares are always shown together. AD-6 anti-circularity rule: "every report states 'simulated'".

## Goals / Non-Goals

Goals:
- One HTML file that a reviewer can open offline and that answers: which strategy is better where, how sure is that, what is the error distribution, and what kind of data is this.
- A provenance label that cannot be separated from any figure or table, enforced by code and test, not by convention.
- No new metric and no new statistics: everything shown is read from the result or recomputed with EP-09's public functions.

Non-goals: verdicts and thresholds, baseline diff (the gate is EP-09 `simlab benchmark check`; EP-61 was dropped as covered by EP-09), sensitivity and plan reports (EP-26, EP-17), Lab UI (EP-11), JavaScript interactivity, PDF, translation.

## Decisions

### D1 Command, inputs, exit codes
`simlab benchmark html --result FILE [--replay-dir DIR] [--run-json FILE] --out FILE.html [--title TEXT]`. Module `indooro_sim/bench/htmlreport/cli.py` registers the subcommand in the EP-09 `benchmark` group; all logic lives in the package so `build_report(result, replay_dir, run_json) -> str` is testable without the CLI. Exit codes follow EP-09: 0 written; 2 invalid input (schema, unknown `schema` value, mixed origins, inconsistency with `--replay-dir`, unreadable file); 3 the self-check of D7 failed on the produced HTML (a bug, nothing is written). Alternative rejected: `--format html` on the existing `simlab benchmark report`. It would change an EP-09 requirement and make this change a MODIFIED delta on a capability that is not yet in `openspec/specs/`; a separate subcommand keeps the two reports independent.

### D2 Input validation and origin rule
The result is validated against `benchmark/schema/indooro-benchmark-result-1.schema.json` (EP-09). `origin` must be one of `simulated`, `external`, `measured`. Every cell and run that carries its own `origin` must equal the top-level one, otherwise exit 2 ("mixed origins"). A report never takes two results. Strategies are listed in the order of `strategies[]`; colour and marker per strategy come from the index in the sorted id list so the same strategy has the same look across reports.

### D3 Epoch-level data (CDF, zones)
With `--replay-dir`, for each run of the result that has files in the directory (common base name per run, files `<base>.jsonl` truth recording, `<base>.layout.json`, `<base>.comparison.json` as EP-09 tasks 4.1 and the spec "keep-replay" define; how a result run maps to a base name is not fixed by EP-09 and is confirmed in task 0.2, only `epochs.py` knows it), the module loads the truth recording, the layout and the comparison output, calls `compute_run_metrics` and keeps the per-epoch records. Consistency check: the recomputed run metrics (`aisleCorrect`, `wrongAisle`, `failureRate`, `p90`) must equal the values in the result within 1e-9 for the same run after rounding both to six decimals (the result file stores six decimals); `--replay-dir` also takes `--corpus FILE` (corpus manifest of the run, default `benchmark/corpus.json`) because the metric settings and scenarios are needed to recompute, otherwise exit 2 with the run id (the picture would show numbers that do not belong to the table). Runs missing in the directory are listed in a warning and excluded from the epoch-level figures only; if more than half of the runs are missing the epoch-level figures are replaced by the fallback below. Without `--replay-dir`: CDF and zone sections show a notice ("needs `simlab benchmark run --keep-replay`") and the percentile markers of D4 F2b. Alternative rejected: extend the result schema with sampled error vectors. That is an EP-09 change, makes results large and would need a schema version bump; the kept-replay route already exists.

### D4 Figures
All figures are inline SVG written by `svg.py` (standard library, fixed viewBox, fixed decimals, no randomness). Every figure also has its data table in a `<details open>` block right below; tables are the contract, figures the reading aid.
- F1 headline: per strategy and family (`matched`, `mismatched`), a stacked bar of the four aisle shares (always all four, fixed order and fixed hatch patterns so it works without colour), the share count `n` seeds, and beside it failure rate and P90 as dot with 95 percent interval from `aggregates[]`.
- F2a error CDF per strategy from the pooled epoch errors (non-failed epochs; failed epochs reported as a count and as the CDF's plateau note "x percent of epochs have no estimate and are not in this curve"). Step function, x axis 0 to the 99th percentile of the pooled errors, rounded up.
- F2b fallback: markers for P50, P75, P90, P95 per strategy with their intervals; no line between the markers (four points do not define a CDF).
- F3 per zone: for each layout in the result, per strategy median and P90 error per zone, where zone is the truth aisle segment id from the epoch record (0 = open area, labelled "open area"). A zone with fewer than 30 epochs is drawn as "insufficient data (n)" and never as zero. Values are pooled over seeds, scenarios and worlds of that layout; no interval is drawn because epochs of one walk are strongly autocorrelated, and the report says so under the figure. Zone ids are only comparable inside one layout, so there is one panel per layout.
- F4 paired differences: forest plot of strategy A minus strategy B for `aisleCorrect`, `wrongAisle`, `p90`, with the interval from the result; a difference whose interval contains zero is drawn hollow and described as "no clear difference" in the table (text, not colour).
- F5 calibration: reliability points (mean reported probability against observed correctness per 0.1 bin) with `n` per bin; bins with `n` below 30 are hollow. Skipped with a notice when the result has no calibration data.
Not drawn: heat maps over the store and error-over-time (they need layout rendering; EP-17 draws hot-spot SVG, EP-11 shows single runs in the Lab).

### D5 Provenance (the core rule)
`provenance.py` holds one table origin to text:
- `simulated`: "SIMULATED: model prediction on synthetic recordings, not a measurement of the real system." (identical to EP-09 D8) and the short German form "Modellprognose, keine Messung" (identical to EP-17).
- `external`: "EXTERNAL: public dataset (name from the result), not recorded by the team."
- `measured`: "MEASURED: as declared in the input file; this tool does not verify how the data was recorded."
The label text from `result.label` is shown in the banner next to the table text; if they differ the report prints both and adds a warning. `figure(svg_builder, caption, provenance)` and `table(rows, caption, provenance)` are the only functions that emit `<figure>` and `<table>`; both take a `Provenance` and raise `MissingProvenance` without one. The label appears (a) as a text element at the bottom of the SVG viewBox with the short form "SIMULATED | corpus abcd1234 | scoring" (origin, first 8 hex chars of `corpus.sha256`, suite), so a screenshot or an exported SVG keeps it; (b) in the `<figcaption>` badge (text plus a shape icon, not colour alone); (c) in `<title>` and `aria-label`; (d) as `data-origin` on `<figure>` and `<table>`. Repeating the label on 5 to 8 figures is intended.
Self-check (`check_provenance(html)`, parses with `html.parser` from the standard library): every `<figure>`, `<svg>` and `<table>` has `data-origin` equal to the result origin and the SVG contains the bottom text; any other origin string anywhere is an error. The CLI runs it before writing (exit 3).

### D6 Determinism and safety
No timestamps, host names or random values in the HTML; timing and binary identity come from `--run-json` and the result (printed under "Run identity"; without `--run-json` the section says "not provided"). Floats are formatted with fixed rules (`f"{x:.4f}"` for shares, `.2f` for metres). Every string from the input files goes through `html.escape(..., quote=True)`; no input text is ever placed unescaped in an attribute, CSS or SVG attribute. A `<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'">` is included. No `<script>`, no `http://` or `https://` string, no `<img>`, no font import (system font stack). Print stylesheet for A4 (`@page`), figures avoid page breaks.

### D7 Layout of the page
1. Banner: origin text (D5), audit status (`audit.checks[]`; a failed check is shown in the banner as "AUDIT FAILED: <check id>", the report is still written because a reader should see why), suite, corpus version and hash, simulator version, replay binary identity, seeds per cell range, and the sentence "This report shows one run. It contains no pass or fail verdict."
2. Headline (F1) and per-scenario table with all four aisle shares together and `n` seeds.
3. Strategy differences (F4).
4. Error distribution (F2a or F2b) and per zone (F3).
5. Calibration (F5).
6. Exploratory cells (`n < 10`) list; warnings of the result.
7. Run identity; "What this report does not show" (fixed text: no real-store statement, circularity of simulator and estimators, zones are per layout, epoch autocorrelation, tuning versus scoring suite status).
Section 7 text states whether the suite was `scoring`, `tuning` or `smoke`; for `smoke` the banner adds "smoke suite: not a score".

### D8 Where the code lives
Package `indooro_sim/bench/htmlreport/` (new directory, no existing file edited except the subcommand registration). `provenance.py` and `svg.py` import nothing from `bench`, so another report (EP-26, EP-17) can adopt them later without a dependency cycle; this change does not migrate those reports.

## Data shapes
Internal only: `Provenance {origin, labelText, shortText, datasetName|None, corpusSha8, suite}`, `EpochRecord` as returned by EP-09 (read only), `ZoneStat {layout, zoneId, strategy, n, median, p90, insufficient}`. No new file format is introduced; the HTML file is the only output.

## Error cases
Unknown or newer `schema` value: exit 2 with the value. Result without `aggregates`: exit 2. Replay directory with a recording whose metrics disagree: exit 2 naming the run. Strategy with all epochs failed: CDF omitted for it with the text "no estimate in any epoch". Empty zone list: notice. Very long strategy ids: truncated in SVG text with the full id in `<title>`.

## Risks
- The EP-09 result field names used here (`aggregates[]`, `summary`, calibration fields) follow its design, not merged code; task 0 verifies them and the loader is the only place that knows them (`load.py`).
- Epoch-level figures can disagree with the table if EP-09 changes the metric definition; the consistency check turns that into an error instead of a silent mismatch.
- Many labels can look noisy; mitigated by a small, fixed label strip.
- Reports from a `tuning` suite can be mistaken for scores; the banner states the suite and its status.

## Migration
None. New command and new files only.

## Open questions for the team
- Language: the report is English like the EP-09 report; the German short label is added only for `simulated`. Should the whole report be German like `tools/beacon-lab/src/report`?
- Should a result of origin `external` be rendered side by side with a `simulated` result (EP-09 `external-cross-check`)? This change refuses to combine origins; a two-result page would need its own rules.
- Zone definition: aisle segment versus store area (entrance, checkout, fresh); the second needs a layout annotation that does not exist today.
