"""Positioning benchmark harness (OpenSpec capability `positioning-benchmark`).

Runs the real Swift estimators (headless `indooro-replay`) on simulated recordings and computes the AD-1 metrics.
Every number produced here is SIMULATED: a model prediction on synthetic recordings, not a measurement.
The package contains no estimator and never imports `indooro_sim.estimators` or `indooro_sim.metrics`.
"""
from pathlib import Path

BENCH_ROOT = Path(__file__).resolve().parents[2] / "benchmark"
ORIGIN = "simulated"
LABEL = "SIMULATED: model prediction on synthetic recordings, not a measurement of the real system."
