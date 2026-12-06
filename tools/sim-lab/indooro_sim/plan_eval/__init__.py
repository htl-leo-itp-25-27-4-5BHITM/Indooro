"""Beacon plan evaluation by simulation (OpenSpec capability `beacon-plan-evaluation`).

Everything produced here is a model prediction: `origin: simulated`, advisory, never a measurement and never a
field verification. The package reuses the benchmark modules read-only and contains no estimator.
"""
from pathlib import Path

PLAN_EVAL_ROOT = Path(__file__).resolve().parents[2] / "plan_eval"
ORIGIN = "simulated"
ADVISORY = True
LABEL = "Modellprognose, keine Messung"
LABEL_EN = "SIMULATED: model prediction, not a measurement"
SCHEMA = "indooro-plan-evaluation/1"
