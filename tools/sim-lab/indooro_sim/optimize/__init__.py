"""Beacon placement optimisation by simulation (OpenSpec capability `beacon-placement-optimization`).

Everything produced here is a model-based proposal, never a measurement, a recommendation to buy or readiness evidence.
The package reuses the plan-evaluation and benchmark modules through their public functions and contains no estimator.
"""
from pathlib import Path

OPTIMIZE_ROOT = Path(__file__).resolve().parents[2] / "optimize"
ORIGIN = "simulated"
ADVISORY = True
PROPOSAL = True
LABEL = "Modellvorschlag, keine Messung, keine Kaufentscheidung"
LABEL_EN = "SIMULATED: model-based proposal, not a measurement, not a purchase decision"
NOTE_PREFIX = "Vorschlag (simuliert)"
NO_ESTIMATOR_NOTE = "model coverage only; no estimator run"
NO_PURCHASE_DECISION = ("Die Zahl der zu kaufenden oder zu montierenden Beacons ist eine Entscheidung des Teams. "
                        "Dieser Vorschlag ist weder ein Messergebnis noch ein Nachweis fuer eine Readiness-Stufe.")
SCHEMA = "indooro-plan-proposal/1"
MAX_BUDGET = 200
MIN_BUDGET_WALKING = 3
E_NO_CANDIDATES = "E_NO_CANDIDATES"
E_BUDGET_BELOW_FIXED = "E_BUDGET_BELOW_FIXED"
E_SEED_OVERLAP = "E_SEED_OVERLAP"
E_BUDGET_INVALID = "E_BUDGET_INVALID"
E_BUDGET_EXCEEDS_CANDIDATES = "E_BUDGET_EXCEEDS_CANDIDATES"
E_SUITE_INVALID = "E_SUITE_INVALID"
E_PLAN_OUTSIDE_LAYOUT = "E_PLAN_OUTSIDE_LAYOUT"
