"""Integration with the real Swift `indooro-replay` (CI container). Skipped unless INDOORO_REPLAY_BIN is set."""
from __future__ import annotations

import json
import os
import subprocess
import sys
from pathlib import Path

import pytest

from indooro_sim import cli
from indooro_sim.optimize import cli as OC

from .conftest import MINI_LAYOUT

pytestmark = pytest.mark.skipif(not os.environ.get("INDOORO_REPLAY_BIN"), reason="INDOORO_REPLAY_BIN is not set")


def test_quick_suite_on_the_small_layout_is_schema_valid_and_deterministic(tmp_path):
    outs = []
    for name in ("a", "b"):
        out = tmp_path / name
        assert cli.main(["plan-optimize", "--layout", str(MINI_LAYOUT), "--budget", "6", "--suite", "quick", "--max-evals", "3",
                         "--jobs", "2", "--out", str(out)]) == 0
        outs.append(out)
    doc = json.loads((outs[0] / "plan-proposal.json").read_text())
    assert OC.validate_proposal(doc) == [] and doc["mode"] == "full" and doc["replayBinaryIdentity"]["sha256"]
    b = doc["budgets"][0]
    assert b["heldOut"] is not None and set(b["heldOut"]["differences"]) >= {"baseline", "uniform-grid"}
    for p in sorted(outs[0].iterdir()):
        assert p.read_bytes() == (outs[1] / p.name).read_bytes(), p.name
    r = subprocess.run([sys.executable, "-m", "indooro_sim.cli", "plan-eval", "--layout", str(MINI_LAYOUT), "--plan", str(outs[0] / "beacons-proposal.csv"),
                        "--no-replay", "--out", str(tmp_path / "pe")], capture_output=True, text=True, cwd=Path(__file__).resolve().parents[2])
    assert r.returncode == 0, r.stderr
