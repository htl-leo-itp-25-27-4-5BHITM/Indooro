# Indooro simulation lab (`tools/sim-lab`)

Deterministic BLE signal simulator for the Indooro positioning programme. It turns a layout, a beacon plan, a
virtual shopper and a radio "world" into `indooro-recording/3` files that the real replay pipeline can read.

**Everything this package produces is simulated** (`origin: simulated` in every recording). It is never a
measurement and never an accuracy claim. Model equations, parameters with source class, and the limits are in
[`docs/MODEL.md`](docs/MODEL.md).

## Install

```bash
python3 -m venv .venv && .venv/bin/pip install -c constraints.txt -e ".[dev]"      # from tools/sim-lab
pytest tools/sim-lab/tests -q                                                       # from the repository root
```

Python 3.11 or newer. Extras: `proto` (scipy, research estimators), `experiments` (scipy, pandas, matplotlib).
No network access is needed or used.

## Quick start

```bash
simlab describe scenarios                       # the 21 catalogue scenarios
simlab generate straight --seed 1 --out /tmp/x  # writes straight-seed1.jsonl, .layout.json, .world.json
simlab generate pause --seed 2 --out /tmp/y --layout builtin:testroom --world pessimistic
simlab describe params --markdown               # parameter registry with source class
simlab generate motion-straight --seed 1 --out /tmp/x  # adds step and heading lines (nominal motion profile)
simlab generate straight --seed 1 --out /tmp/z --motion pessimistic   # motion for any scenario; --motion off disables it
simlab generate crowd-busy --seed 1 --out /tmp/x   # opt-in bystander crowd; all crowd data is simulated, every parameter except the single-body loss is an assumption
simlab validate my-scenario.json                # exit 2 with the JSON path of an invalid key
```

Exit codes: 0 ok, 2 invalid input, 3 generation error. The same arguments always give byte-identical files.
`<id>-seed<N>.jsonl` is an `indooro-recording/3` file (`origin: simulated`), `.layout.json` the replay layout with the
declared beacon positions, `.world.json` the actual positions and resolved parameters (debugging, never an estimator
input). Running estimators and computing accuracy is the job of the follow-up change `add-positioning-benchmark-harness`.

Outputs are simulated and are not an accuracy claim. All motion data (`step`, `heading`) is `simulated` and every motion
parameter is an assumption (`docs/MODEL.md` section 7). The limits are listed in `docs/MODEL.md`.

Crowd and carry shadowing (opt-in, `--crowd light|normal|busy|off`, `--carry hand|pocket`): [`docs/MODEL.md`](docs/MODEL.md) section 8. All crowd data is `simulated` and every crowd parameter except the single-body loss is an `assumption`.

Synthetic store layouts (`simlab storegen`, all output is synthetic): [`docs/STOREGEN.md`](docs/STOREGEN.md).

## Positioning benchmark

`simlab benchmark run|check|baseline|report|audit` runs the real Swift estimators (headless `indooro-replay`) on simulated
recordings, computes the AD-1 metrics with uncertainty and gates a committed baseline; `simlab layoutgen` generates the
scoring layouts. Everything it writes is labelled SIMULATED. Commands, suites, metrics, baseline protocol and the
anti-circularity checklist: [`docs/BENCHMARK.md`](docs/BENCHMARK.md).

```bash
export INDOORO_REPLAY_BIN=/path/to/indooro-replay            # build: see docs/BENCHMARK.md
simlab benchmark run --suite smoke --out out/smoke && simlab benchmark check --result out/smoke/result.json
```

The binary states which source it was built from (`indooro-replay --version`); sim-lab compares that with the checkout
(`--replay-provenance warn|require|off`, default `warn`, CI sets `require`). To build a stamped binary locally:
`sh scripts/ci/stamp-replay-build.sh && swift build -c release --product indooro-replay` in `swift/indooro-EinkaeuferFinal/Packages/IndooroKit`,
then reset the stamp with `git checkout -- swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroReplayCLI/BuildStamp.swift`.
The SHA-256 is not reproducible; compare trees. Details: the "replay provenance" section of [`docs/BENCHMARK.md`](docs/BENCHMARK.md).

`simlab benchmark html --result result.json [--replay-dir DIR] --out report.html` renders one result as a single self-contained HTML file
(inline CSS and SVG, no script, no verdict). Every figure and table carries the origin of the result (`simulated`, `external` or `measured`); with the
files of `simlab benchmark run --keep-replay DIR` it adds the error CDF and the error per zone. See [`docs/BENCHMARK_REPORT.md`](docs/BENCHMARK_REPORT.md).

The suite `store-families` runs the benchmark on eight committed generated stores (`simlab benchmark corpus build-families|verify-families`, report per archetype); see the "Store families" section of [`docs/BENCHMARK.md`](docs/BENCHMARK.md).

## Beacon plan evaluation

`simlab plan-eval` compares candidate beacon plans (planner CSV, Lab export or layout beacon elements) by walking virtual shoppers through the store under
varied radio worlds with the real estimators, and writes `plan-report.json` / `plan-report.md`, wrong-aisle and model-coverage maps and a comparison table. Every
output is labelled "Modellprognose, keine Messung" (simulated, advisory, never a field verification). Inputs, how to read the tables and maps, limits and the
evidence envelope for staged readiness: [`docs/PLAN_EVALUATION.md`](docs/PLAN_EVALUATION.md).

```bash
simlab plan-eval --layout L.json --plan beacons-plan.csv --plan variant.csv --suite quick --out out/eval       # needs INDOORO_REPLAY_BIN
simlab plan-eval --layout L.json --plan beacons-plan.csv --no-replay --out out/coverage                        # geometry and coverage only
```

## Beacon placement proposal

`simlab plan-optimize --budget N [N2 ...]` proposes N beacon positions (the planner's admissible mounting positions) with a model-only surrogate and a local search on the
real estimators over reserved design seeds (3001 to 3999), then compares the proposal with the planner's plan and a uniform grid of the same size on the held-out runs of
the plan evaluation. Every output is labelled "Modellvorschlag, keine Messung, keine Kaufentscheidung" (simulated, advisory, a proposal, never readiness evidence or a purchase
decision). Method, outputs, runtime and limits: [`docs/PLAN_OPTIMIZATION.md`](docs/PLAN_OPTIMIZATION.md).

```bash
simlab plan-optimize --layout L.json --budget 20 --suite quick --out out/proposal       # needs INDOORO_REPLAY_BIN
simlab plan-optimize --layout L.json --budget 16 24 --no-replay --out out/model-only    # stage 1 only: model coverage, no estimator run
```

## Sensitivity studies

`simlab sensitivity list|validate|run|report` varies one design or hardware parameter (beacon density, transmit power, advertising interval, shadowing and fading noise) over a
range, or two on a grid, through the benchmark's blind pipeline, and writes `result.json`, `levels.csv` and a Markdown report. Every output is labelled "SIMULATED sensitivity study:
model prediction on synthetic recordings, not a measurement"; it shows a local response around a base point, never a target or a recommendation. Study seeds are reserved (2001 to 2999) and the
command never touches `benchmark/baseline.json`. Factors, ranges, assumptions and how to read the report: [`docs/SENSITIVITY.md`](docs/SENSITIVITY.md).

```bash
simlab sensitivity validate studies/*.json
simlab sensitivity run studies/density.json --no-replay --out out/density && simlab sensitivity report out/density          # radio-only, no Swift
simlab sensitivity run studies/density.json --replay-bin "$INDOORO_REPLAY_BIN" --jobs 2 --out out/density-replay             # real estimators
```

## External datasets

`simlab dataset list|fetch|verify|convert|calibrate <id>` handles three public BLE datasets (UJI library, Pascacio Subset A,
UCI Waldo). Everything derived from them is `origin: external`, never a measurement by the Indooro team, and nothing under
`research-data/` is ever committed. Licences, citations and limits: [`docs/DATASETS.md`](docs/DATASETS.md), usage and the leakage
rule: [`docs/EXTERNAL_DATA.md`](docs/EXTERNAL_DATA.md). Dataset tests need no data and no network (`pytest tools/sim-lab/tests/datasets`);
tests marked `dataset` run only when the files exist locally. With the converted UJI evaluation units and `indooro-replay`,
`simlab benchmark run --suite external-static --dataset uji-ble-db --out DIR` writes an `origin: external` static-point result.

## Generated outputs and the regeneration gate

Every committed file that a generator writes is registered in [`generated-outputs.json`](generated-outputs.json) as `pr`
(regenerated and compared on pull requests: the corpus layouts `gen-a/b/c` and their planner plans), `slow` (the beacon-signal
research run, about 11 minutes, nightly and on research changes; the JSON is compared, the figures are `excluded` because font rendering differs between machines), `covered` (an existing test regenerates and compares it) or
`excluded` (needs external data or the Swift binary, with a reason). Workflow: `.github/workflows/simulated-outputs.yaml`. To
reproduce a failure locally, in the pinned environment (`pip install -c tools/sim-lab/constraints.txt -e "tools/sim-lab[dev,experiments]"`):
`python scripts/ci/check_simulated_outputs.py --tier pr` (or `--tier slow`, `--check-register`, `--list`); it never rewrites a
committed file, and `--regenerate <id>` is for a human who then reviews the diff. Every output named there is **simulated**
(or `external`); none is a measurement by the Indooro team.

## Research prototypes

`indooro_sim/estimators.py`, `indooro_sim/metrics.py` and `experiments/` are research prototypes from the sprint
report. They are not the iOS implementation and `simlab` never imports them. `indooro_sim/metrics.py` is superseded by
`indooro_sim/bench/metrics.py`.
`experiments/make_gridbayes_vectors.py` writes the cross-check vectors of the Swift `GridBayesEstimator` from
`OffsetGridBayesFilter` (`python -I experiments/make_gridbayes_vectors.py --out <dir>`, see `swift/indooro-EinkaeuferFinal/TESTING.md`);
`tests/test_gridbayes_vectors.py` fails when the committed vectors no longer equal a fresh run.

## Dependency licences

All runtime and test dependencies are pinned in `constraints.txt` and permissively licensed: numpy, scipy, pandas (BSD-3-Clause), jsonschema, pytest (MIT), matplotlib (PSF-based matplotlib licence). `experiments` extras are research-only.
