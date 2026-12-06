"""Simulation sensitivity studies (OpenSpec capability `simulation-sensitivity-studies`).

One-factor and two-factor sweeps of design and hardware parameters through the benchmark's blind pipeline. Every number
produced here is SIMULATED: a model prediction on synthetic recordings, a local response around a stated base point,
never a measurement. The package imports `indooro_sim.bench` read-only and never the regression gate or the baseline.
"""
from pathlib import Path

STUDIES_ROOT = Path(__file__).resolve().parents[2] / "studies"
ORIGIN = "simulated"
KIND = "sensitivity-study"
LABEL = "SIMULATED sensitivity study: model prediction on synthetic recordings, not a measurement of the real system or of a real store."
LOCAL_RESPONSE = "Local response around the base point, not a forecast."
SINGLE_LAYOUT = "This study covers one layout: it is a sensitivity study only, and conclusions need several layouts."
STUDY_SCHEMA = "indooro-sensitivity-study/1"
RESULT_SCHEMA = "indooro-sensitivity-result/1"
SEED_MIN, SEED_MAX = 2001, 2999
DEFAULT_BOOTSTRAP_SEED = 20261205
DEFAULT_MAX_RUNS = 2000
