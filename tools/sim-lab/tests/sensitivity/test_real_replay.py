"""Integration with the real Swift `indooro-replay` (task 5.4). Skipped unless INDOORO_REPLAY_BIN is set."""
from __future__ import annotations

import json
import os

import pytest

from indooro_sim.bench import replay_adapter as R

from .conftest import run_cli, tiny_doc, write_study

pytestmark = pytest.mark.skipif(not os.environ.get("INDOORO_REPLAY_BIN"), reason="INDOORO_REPLAY_BIN is not set")


def test_density_sweep_with_the_real_strategies(tmp_path):
    doc = tiny_doc(id="real-density", seeds=[2001, 2002], base={"layouts": ["builtin:demo-supermarket"], "scenarios": ["straight"], "world": "nominal"},
                   factors=[{"id": "beaconSpacingM", "levels": [6, 8, 12], "baseLevel": 8}])
    study = write_study(tmp_path, doc)
    out = []
    for name in ("a", "b"):
        assert run_cli("sensitivity", "run", study, "--out", tmp_path / name, "--work", tmp_path / "w", "--resamples", 100, "--jobs", 2) == 0
        out.append(tmp_path / name)
    assert (out[0] / "result.json").read_bytes() == (out[1] / "result.json").read_bytes()          # deterministic
    result = json.loads((out[0] / "result.json").read_text())
    assert result["origin"] == "simulated" and result["replay"]["sha256"] == R.identity(R.discover())["sha256"]
    assert result["blindInput"]["truthLinesPassed"] == 0 and result["blindInput"]["truthLinesRemoved"] > 0
    for p in result["factors"][0]["points"]:
        for sid in ("trilateration", "weightedCentroid"):
            m = p["metrics"][sid]
            assert abs(sum(m[k]["mean"] for k in ("aisleCorrect", "wrongAisle", "aisleUndecided", "aisleFailed")) - 1.0) < 1e-6
    heard = [p["radio"]["heard3Share"]["mean"] for p in result["factors"][0]["points"]]
    assert heard == sorted(heard, reverse=True)                          # a wider spacing never hears more
