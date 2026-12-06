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

## Research prototypes

`indooro_sim/estimators.py`, `indooro_sim/metrics.py` and `experiments/` are research prototypes from the sprint
report. They are not the iOS implementation and `simlab` never imports them.
