"""The committed beacon-signal research results match the simulator registry and keep their label (EP-84).

The full regeneration (about 11 minutes) is the slow tier of scripts/ci/check_simulated_outputs.py; this test is the cheap
part: the recorded parameters equal SignalParams() and the label is the simulated one. Nothing here is a measurement.
"""
from __future__ import annotations

import json
from pathlib import Path

import pytest

from indooro_sim.signal import SignalParams


REPO_ROOT = Path(__file__).resolve().parents[3]
RESULTS = REPO_ROOT / "docs" / "engineering" / "research" / "beacon-signal" / "sprint_simulation_results.json"
LABEL = "SIMULIERT (Modell, keine eigene Messung)"


def _committed() -> dict:
    return json.loads(RESULTS.read_text(encoding="utf-8"))


@pytest.mark.xfail(strict=True, reason="stale until task 6.2 (committed on 2026-12-05 with p1m_dbm -65.0)")
def test_committed_params_equal_the_signal_registry():
    assert _committed()["params"] == SignalParams().__dict__


def test_committed_label_is_the_simulated_one():
    assert _committed()["label"] == LABEL
