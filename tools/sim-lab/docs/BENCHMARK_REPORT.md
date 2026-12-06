# Benchmark HTML report

`simlab benchmark html` turns one benchmark result (`indooro-benchmark-result/1`) into one HTML file that can be opened offline,
attached to a pull request or kept as a CI artefact. It is the readable counterpart of the Markdown report
(`simlab benchmark report`), which stays as it is. Every number in a report of a simulated result is `simulated`: a model prediction on
synthetic recordings, not a measurement. The report never says otherwise.

## Command

```bash
simlab benchmark run --suite smoke --keep-replay out/keep --out out/smoke        # needs INDOORO_REPLAY_BIN
simlab benchmark html --result out/smoke/result.json --replay-dir out/keep \
    --run-json out/smoke/run.json --corpus tools/sim-lab/benchmark/corpus.json --out out/smoke/report.html
```

| Option | Meaning |
|---|---|
| `--result FILE` | the result; required |
| `--replay-dir DIR` | kept replay files of the same run; adds the error CDF and the zone view |
| `--run-json FILE` | `run.json` of the same run; adds the job run time under "Run identity" |
| `--corpus FILE` | corpus manifest of the run; only with `--replay-dir` (metric settings and scenarios), default `benchmark/corpus.json` |
| `--out FILE` | output file, written atomically; nothing is written on an error |
| `--title TEXT` | report title (escaped) |

Exit codes: 0 written; 2 invalid input (unknown `schema`, mixed origins, schema violation, unreadable file, kept replay files that do not
reproduce the numbers of the result); 3 the provenance self-check failed on the finished HTML (a bug; nothing is written).
A failed audit check does not stop the report: the banner says `AUDIT FAILED: <check>` so a reader sees why.

## What the report contains

1. Banner: origin text, audit status, suite (`smoke suite: not a score`), corpus version and hash, simulator and replay binary identity,
   seeds per cell, and the sentence "It contains no pass or fail verdict".
2. Headline: the four aisle shares (`aisleCorrect`, `wrongAisle`, `aisleUndecided`, `aisleFailed`) always together per strategy and family,
   failure and jump rate, P90 and P95 error with 95 percent intervals over seeds, and a per-scenario table.
3. Strategy differences: paired differences b minus a with intervals; hollow markers and the text "no clear difference" when the interval contains zero.
4. Error distribution: with `--replay-dir` the pooled error CDF per strategy (epochs without an estimate are counted in the table, not in the curve)
   and the median and P90 error per zone, one panel per layout (zone = truth aisle segment, "open area" = none; fewer than 30 epochs is shown as
   "insufficient data", never as zero; no interval, because epochs of a walk are autocorrelated). Without `--replay-dir`: percentile markers
   P50/P75/P90/P95 with intervals, no line, and a notice naming `--keep-replay`.
5. Calibration of the aisle probability, pooled per strategy (hollow below 30 epochs); a notice when no run reported one.
6. Exploratory cells (fewer than 10 seeds), warnings of the result, audit checks.
7. Run identity and a fixed section "What this report does not show".

Every figure is followed by a table with its data (`<details open>`), uses markers or hatch patterns in addition to colour and has
`<title>` and `aria-label`. The CSS has a dark scheme and an A4 print style.

## Labelling per origin

One table in `indooro_sim/bench/htmlreport/provenance.py` turns the `origin` of the result into text:

| origin | text |
|---|---|
| `simulated` | SIMULATED: model prediction on synthetic recordings, not a measurement of the real system. (and "Modellprognose, keine Messung") |
| `external` | EXTERNAL: public dataset NAME, not recorded by the team. |
| `measured` | MEASURED: as declared in the input file; this tool does not verify how the data was recorded. |

The label is drawn inside every SVG (`SIMULATED | corpus abcd1234 | smoke`, so a copied picture keeps it), in the caption badge, in `<title>` and
`aria-label`, and as `data-origin` on every `<figure>`, `<svg>` and `<table>`. Results of different origins are never combined; one report takes one
result. After building, the page is parsed and refused (exit 3) if any element lacks the label.

## Epoch-level files and the consistency check

`--replay-dir` expects the files that `simlab benchmark run --keep-replay DIR` writes per recording: `<base>.jsonl` (recording with truth),
`<base>.layout.json` and `<base>.comparison.json`, where `<base>` is `suite__layout__scenario__world__s<seed>`. The report recomputes every run with
`compute_run_metrics` and requires `aisleCorrect`, `wrongAisle`, `failureRate` and `p90` to equal the result (both rounded to six decimals, as the result file
is). Runs without files are listed in a warning; if more than half are missing, the report falls back to the percentile markers.

## Not shown, and why

No verdict, target or baseline comparison (`simlab benchmark check` is the gate), no statement about a real store, no heat maps (the plan evaluation draws
hot spots), no JavaScript, no PDF, no German text. Zone ids of different layouts are not comparable.

## Adding a figure

Build the SVG with a function of `svg.py` that takes a `Provenance` (it raises `MissingProvenance` without one), wrap it with `provenance.figure`,
and put its numbers in a table made with `provenance.table`. Do not write `<figure>`, `<svg>` or `<table>` anywhere else; the self-check fails the report.
`provenance.py` and `svg.py` import nothing from `indooro_sim.bench`, so other reports can adopt them.

## Sample

`docs/samples/benchmark-report-fixture.html` is generated from the committed stub result
`tests/htmlreport/fixtures/result-simulated.json` (a test fixture with synthetic calibration bins, not a benchmark result):

```bash
simlab benchmark html --result tools/sim-lab/tests/htmlreport/fixtures/result-simulated.json \
    --out tools/sim-lab/docs/samples/benchmark-report-fixture.html
```
