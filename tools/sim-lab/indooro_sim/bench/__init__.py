"""Positioning benchmark harness (EP-09, capability `positioning-benchmark`).

Runs the real `indooro-replay` binary on blind recordings and computes the AD-1 metrics. The package contains no
estimator. Every number it produces carries an `origin` (`simulated`, `external`, `measured`) and is never mixed
across origins. The replay adapter (`replay_adapter.py`) is the only module that knows the `indooro-replay` flags.
"""
from __future__ import annotations

RESULT_SCHEMA = "indooro-benchmark-result/1"
ORIGINS = ("simulated", "external", "measured")
LABELS = {
    "simulated": "SIMULATED: model prediction on synthetic recordings, not a measurement of the real system.",
    "external": "EXTERNAL: public third-party dataset, not a measurement by the Indooro team.",
    "measured": "MEASURED: recorded by the Indooro team with real devices.",
}
