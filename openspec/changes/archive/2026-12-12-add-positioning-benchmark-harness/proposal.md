## Why

The program cannot decide between positioning strategies (AD-2) or protect them against regressions today:

- No quality gate exists in CI. `.github/workflows/beacon-lab.yaml` and `ios.yaml` assert structure and a few loose bounds on synthetic data; there is no stored baseline and no metric threshold (audit 02 section 6, audit 04).
- The only code that runs the real iOS pipeline on recorded data is the macOS-only `compare-positioning` tool; the Lab's algorithms are independent TypeScript re-implementations that "do not mirror iOS" (audit 02 section 2.3), so Lab numbers cannot decide anything.
- The only aisle metric lives in `scripts/field/field_stats.py` on a hand-written aisle table, while AD-1 makes aisle correctness the primary acceptance metric. The prototype `tools/sim-lab/indooro_sim/metrics.py::evaluate` computes aisle-correct and wrong-aisle but counts failures inconsistently (denominator only over non-failed epochs) and uses a private aisle labelling.
- Existing synthetic tests are circular: the generator shares the solver's constants (audit 01 D9). A benchmark built on the same pattern would prove nothing.

With the Swift core buildable on Linux (`port-navigation-core-to-linux`), strategies behind one interface and a headless `indooro-replay` (`add-positioning-strategy-interface`), and a simulator that writes `indooro-recording/3` (`add-simulation-lab-core`), a benchmark harness can run the real estimators over a versioned corpus, compute the AD-1 metrics with uncertainty, store a baseline and fail CI on regressions.

## What Changes

- New CLI group `simlab benchmark run|check|baseline|report|audit` in `tools/sim-lab`.
- Versioned corpus manifest `tools/sim-lab/benchmark/corpus.json`: layouts, beacon plans, scenarios, world sets and seed lists for three suites (`smoke`, `tuning`, `scoring`); tuning and scoring suites are disjoint in layouts, seeds and swept world values (AD-6).
- Layout generator for supermarket-like layouts (aisles 2 m, shelf blocks 3 to 5 m, AD-1) used for held-out scoring layouts.
- Replay adapter that feeds each recording, with truth stripped, to `indooro-replay` for every strategy and parses the per-tick estimates.
- Metric implementation of the AD-1 set: P50/P75/P90/P95, along/cross-aisle error, the four-way aisle partition, confidence calibration, jump rate including outage recovery, standing jitter, time to first fix, failure rate, recovery time after outage; one definition, tested with shared metric vectors.
- Pooled-epoch error percentiles and run-level bootstrap intervals with paired strategy differences and an `exploratory` flag for small n.
- Result schema `indooro-benchmark-result/1` (JSON Schema, valid/invalid samples), baseline file `tools/sim-lab/benchmark/baseline.json`, regression rule file, generated Markdown report. Every artefact carries `origin` and a "SIMULATED" label.
- Anti-circularity audit (AD-6) as executable checks written into every result (blind input, parameter mismatch margins, held-out disjointness, model families, external cross-check status, labels).
- CI: workflow `.github/workflows/benchmark.yaml` (PR smoke gate against the baseline, nightly scoring run, baseline-revision check).

## Capabilities

### New Capabilities
- `positioning-benchmark`: corpus, metric definitions, aggregation, result and baseline formats, regression rule, anti-circularity rules, report, CI behaviour.

### Modified Capabilities
- none. The existing requirements "Offline comparison of the current pipeline and the positioning engine" and "Pre-registered decision rule for the positioning engine" in `mobile-positioning-navigation` are owned by `add-positioning-strategy-interface`; this change does not alter them.

## Impact

- New files under `tools/sim-lab/` (`indooro_sim/bench/*`, `benchmark/*`, tests) and `.github/workflows/benchmark.yaml`. No product code change.
- Depends on `add-simulation-lab-core` (generator, scenarios), `extend-recording-format-provenance` (format), `port-navigation-core-to-linux` (Linux build) and `add-positioning-strategy-interface` (`indooro-replay`, strategy ids, `indooro-position-comparison/2`), and on `define-spatial-store-model` for aisle segmentation (through the simulator and the replay output). `add-grid-bayes-position-estimator` later adds its strategy and estimator defaults; `extend-positioning-lab-for-benchmarks` consumes the result schema and the metric vectors; `evaluate-beacon-plans-by-simulation` reuses the runner; `import-external-ble-datasets` supplies the external cross-check input.
- Cloud class 1 once the dependencies are merged (Swift build in a `swift` container on Linux). Gate thresholds are provisional until the first baseline exists; no absolute accuracy target is set.
- Out of scope: estimator tuning, the decision rule for switching the default strategy, device runs, real recordings (the format supports them via origin `measured`, a later change feeds them), Lab UI.
- Coordination: shares `tools/sim-lab/indooro_sim/` with `add-simulation-lab-core` (new subpackage `bench/` only); `.github/workflows/` new file only; the replay adapter is the single place that knows `indooro-replay` flags, so a CLI change in `add-positioning-strategy-interface` touches one module.
