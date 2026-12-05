## Why

`add-positioning-benchmark-harness` (EP-09) decides what the program knows about positioning quality (AD-1, AD-6), but the only human-readable output it specifies is a Markdown report (`simlab benchmark report`, requirement "Reports are generated, labelled and complete"). That is not enough to read a strategy comparison:

- The headline question of AD-1 is a distribution, not a mean: how far off is the estimate, how often is it in the wrong aisle, where in the store. EP-09 keeps per-epoch records only in memory (`compute_run_metrics`, design D4: "they are not written into result files (size)"), and its Markdown has tables only. There is no error CDF, no per-zone view and no picture that shows four aisle shares together.
- Results exist in three origins (`simulated`, `external`, `measured`; EP-03 provenance, EP-09 D8, EP-10). A picture is the thing that gets copied into a slide or a chat message without its caption. AD-6 says "every report states simulated"; a figure that is separated from its banner loses that statement. Today nothing enforces a label on the figure itself.
- The existing report tools do not fit: `tools/beacon-lab/src/report/*` (`renderHtml.ts`, `reportModel.ts`) renders German field-campaign reports from Lab data (`ORIGIN_TEXT: Record<DataOrigin, string>` knows only `real` and `synthetic`, `reportModel.ts:108`) and is TypeScript in the browser app; `add-positioning-lab` / `extend-positioning-lab-for-benchmarks` (EP-11) import benchmark results into the Lab UI. A CI artefact or an attachment to a pull request has to be a single file produced by `tools/sim-lab` without a browser.
- `add-simulation-sensitivity-studies` (EP-26) and `evaluate-beacon-plans-by-simulation` (EP-17) write their own Markdown/CSV/SVG and explicitly leave "an HTML report" and benchmark-run rendering to this change (EP-26 proposal, "Boundary to the later add-benchmark-report-generator (EP-62)").

## What Changes

- New command `simlab benchmark html --result result.json [--replay-dir DIR] [--run-json run.json] --out report.html` in `tools/sim-lab`, one self-contained HTML file (inline CSS and inline SVG, no script, no external resource), deterministic bytes for equal inputs.
- Report contents: banner with origin label and audit status; headline comparison of strategies (aisle four-way partition always together, failure rate, P50/P90/P95 error, jump rate) with the intervals from the result; error CDF per strategy; error per zone (aisle segment or open area, per layout); paired strategy differences with intervals; calibration bins; exploratory cells; run identity; a fixed "What this report does not show" section; every figure's data repeated as a table.
- Provenance on every figure: a single `provenance` module turns the result's `origin` into the label text, and the figure and table builders refuse to emit anything without it. The label is drawn inside each SVG (so a copied picture keeps it), in the caption badge and in `aria-label`/`<title>`, plus `data-origin` attributes. A self-check parses the finished HTML and fails when any `<figure>`, `<svg>` or `<table>` lacks the label.
- Epoch-level figures (CDF, per-zone) are computed from the files `simlab benchmark run --keep-replay` already keeps (EP-09 D7), using EP-09's `compute_run_metrics`, and are cross-checked against the run metrics in the result. Without `--replay-dir` the report shows percentile markers from the aggregates and states that the full CDF and the zone view are not available. No change to the EP-09 result schema.
- Results of different origins are never combined in one report (EP-09 D8); an `external` or `measured` result is rendered with its own label text.
- Documentation `tools/sim-lab/docs/BENCHMARK_REPORT.md`, sample report generated from a committed stub result.

## Capabilities

### New Capabilities
- `benchmark-html-report`: HTML report from benchmark results: inputs, sections, figure and table rules, provenance labelling, epoch-level inputs and their consistency check, determinism, self-containment and exit codes.

### Modified Capabilities
- none. `positioning-benchmark` (EP-09) is used only through its result file, its kept-replay files and the public function `compute_run_metrics`; no requirement of it is changed. The Markdown report of EP-09 stays.

## Impact

- New files only, under `tools/sim-lab/`: `indooro_sim/bench/htmlreport/{__init__,provenance,svg,tables,load,epochs,sections,page,cli}.py`, `tests/htmlreport/*`, `tests/htmlreport/fixtures/*`, `docs/BENCHMARK_REPORT.md`. One small registration of the `html` subcommand in the `benchmark` group of the CLI that EP-09 creates; one paragraph in `tools/sim-lab/README.md`. No product code, backend, admin-ui, Swift, Lab (`tools/beacon-lab`) or workflow change.
- Depends on `add-positioning-benchmark-harness` (EP-09: result schema `indooro-benchmark-result/1`, `--keep-replay`, `bench.metrics.compute_run_metrics`, `bench.stats`). Transitively on EP-08 (simulator), EP-03 (origin field) and EP-05 (replay output). No dependency on EP-26, EP-17 or EP-11.
- Boundary to `add-simulation-sensitivity-studies` (EP-26): that change writes Markdown and CSV for sweeps and stays untouched; this change does not read `indooro-sensitivity-result/1`. The `provenance` and `svg` modules are written so that a later change can reuse them for sensitivity or plan reports; this change does not do that rework.
- Boundary to `tools/beacon-lab/src/report/*` and EP-11: the Lab renders field campaigns in German from browser data and shows imported benchmark results in its UI; this change renders offline from files, in English, with the EP-09 label text. No code is shared (different language and runtime); the conventions are borrowed (self-contained HTML, escaping of all data, print stylesheet).
- Boundary to the regression gate: EP-61 (`add-benchmark-regression-gate`) was dropped because the gate lives in EP-09 (`simlab benchmark check`, `regression-rule.json`, `.github/workflows/benchmark.yaml`, exit 4/5). That gate decides pass or fail in CI; this report shows one result and never a verdict, never a baseline comparison. The EP-09 workflow may attach the HTML as an artefact later (an EP-09 change, not this one).
- Shared files that can conflict: `tools/sim-lab/indooro_sim/cli.py` or the `benchmark` CLI module of EP-09 (one added subcommand), `tools/sim-lab/README.md` (one paragraph). Lane `simlab` (one writing session at a time; the lane already exists in `backlog.yaml`).
- Cloud class 1: implementable and testable on Linux with the EP-09 stub replay and committed fixtures. No Flyway migration. No new runtime dependency (standard library only: `html`, `json`, `math`; `jsonschema` is already in the `dev` extra of EP-08). No matplotlib.
- Out of scope: any verdict, target or "pass" statement, baseline or regression comparison, tuning, changes to the result schema or to metric definitions, Lab UI, German translation, interactive (JavaScript) charts, PDF export, sensitivity and plan reports, anything about the real store.
