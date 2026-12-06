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
simlab describe scenarios                       # the 13 catalogue scenarios
simlab generate straight --seed 1 --out /tmp/x  # writes straight-seed1.jsonl, .layout.json, .world.json
simlab generate pause --seed 2 --out /tmp/y --layout builtin:testroom --world pessimistic
simlab describe params --markdown               # parameter registry with source class
simlab validate my-scenario.json                # exit 2 with the JSON path of an invalid key
```

Exit codes: 0 ok, 2 invalid input, 3 generation error. The same arguments always give byte-identical files.
`<id>-seed<N>.jsonl` is an `indooro-recording/3` file (`origin: simulated`), `.layout.json` the replay layout with the
declared beacon positions, `.world.json` the actual positions and resolved parameters (debugging, never an estimator
input). Running estimators and computing accuracy is the job of the follow-up change `add-positioning-benchmark-harness`.

Outputs are simulated and are not an accuracy claim. The limits are listed in `docs/MODEL.md`.

## External datasets

`simlab dataset list|fetch|verify|convert|calibrate <id>` handles three public BLE datasets (UJI library, Pascacio Subset A,
UCI Waldo). Everything derived from them is `origin: external`, never a measurement by the Indooro team, and nothing under
`research-data/` is ever committed. Licences, citations and limits: [`docs/DATASETS.md`](docs/DATASETS.md), usage and the leakage
rule: [`docs/EXTERNAL_DATA.md`](docs/EXTERNAL_DATA.md). Dataset tests need no data and no network (`pytest tools/sim-lab/tests/datasets`);
tests marked `dataset` run only when the files exist locally.

## Research prototypes

`indooro_sim/estimators.py`, `indooro_sim/metrics.py` and `experiments/` are research prototypes from the sprint
report. They are not the iOS implementation and `simlab` never imports them.

## Dependency licences

All runtime and test dependencies are pinned in `constraints.txt` and permissively licensed: numpy, scipy, pandas (BSD-3-Clause), jsonschema, pytest (MIT), matplotlib (PSF-based matplotlib licence). `experiments` extras are research-only.
