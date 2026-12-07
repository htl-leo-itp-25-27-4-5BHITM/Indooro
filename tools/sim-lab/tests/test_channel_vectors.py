"""Conformance of the sim-lab signal model with channel/vectors/mean-model.json (EP-25).

The vectors are the cross-tool definition of the deterministic channel terms (channel/README.md). Every case runs
through the real sim-lab functions with random terms switched off. Cases whose result differs are listed in
DECLARED_DIVERGENCES (and in channel/README.md); the test asserts that each of them really differs, so that the
declaration cannot go stale, and that every other case passes. `signal.py` and `observation.py` are not changed by
this capability.
"""
from __future__ import annotations

import json
import math
from pathlib import Path

import pytest

from conftest import REPO_ROOT
from indooro_sim.observation import aggregate
from indooro_sim.params import SignalParams
from indooro_sim.signal import Beacon, SignalSimulator

VECTORS = json.loads((REPO_ROOT / "channel/vectors/mean-model.json").read_text(encoding="utf-8"))
TOL = VECTORS["toleranceDb"]
CASES = VECTORS["cases"]

# Terms the sim-lab modelled (all of the registry); nothing is skipped.
MODELLED = {"log_distance", "obstacle_per_metre", "obstacle_count", "obstacle_cap", "body_loss", "offsets",
            "received", "quantize"}

# The sim-lab aggregates a ranging window with `round_half_up` (observation.py, documented in MODEL.md), the
# normative rule of channel/README.md is round half to even. Ties that lie between an even upper and an odd lower
# neighbour differ. Declared, not changed here (design D5, open question 4).
DECLARED_DIVERGENCES = {"quantize-minus-71-5", "quantize-minus-69-5"}


class _Grid:
    """Grid stub returning the length or crossing count of the case."""

    def __init__(self, length_m: float = 0.0, crossings: int = 0):
        self.length_m, self.n = length_m, crossings

    def blocked_length(self, _a, _b):
        return self.length_m, [0]

    def crossings(self, _a, _b):
        return self.n


def _signal_params(case) -> SignalParams:
    p = dict(case["params"])
    p.setdefault("obstacle_model", "none")
    p.update(sigma_shadow_db=0.0, sigma_fast_db=0.0, beacon_offset_sigma_db=0.0, shelf_loss_var_db=0.0,
             loss_base=0.0, sigma_people_db=0.0)
    return SignalParams(**p)


def _run(case) -> object:
    inp, p = case["input"], case["params"]
    if inp["kind"] == "meanRssi":
        params = _signal_params(case)
        d = inp["distanceM"]
        grid = _Grid(inp.get("shelfLengthM", 0.0), inp.get("crossings", 0))
        delta = inp.get("bodyDeltaDeg")
        beacon = Beacon("B", d * math.cos(math.radians(delta or 0.0)), d * math.sin(math.radians(delta or 0.0)),
                        extra_offset_db=sum(inp.get("offsetsDb", ())))
        sim = SignalSimulator([beacon], params, 1, grid=grid)
        return sim.mean_rssi(beacon, (0.0, 0.0), None if delta is None else 0.0)
    if inp["kind"] == "received":
        params = SignalParams(p1m_dbm=inp["rssiDbm"], path_loss_n=2.0, d0_m=0.3, sigma_shadow_db=0.0,
                              sigma_fast_db=0.0, beacon_offset_sigma_db=0.0, loss_base=0.0, body_loss_db=0.0,
                              obstacle_model="none", sensitivity_dbm=p["sensitivity_dbm"])
        sim = SignalSimulator([Beacon("B", 1.0, 0.0)], params, 1)  # 1 m: mean RSSI is exactly p1m_dbm
        packets = sim.packets(lambda _t: ((0.0, 0.0), None), 0.0, 5.0)
        return bool(packets)
    if inp["kind"] == "quantize":
        return aggregate([(0.1, "B", inp["value"])], 0.0, 1.0)[0][2]  # the expression of ios_ranging
    raise AssertionError(inp["kind"])


def _agrees(case) -> bool:
    got, exp = _run(case), case["expected"]
    kind = case["input"]["kind"]
    if kind == "meanRssi":
        return abs(got - exp["rssiDbm"]) <= TOL
    return got == (exp["received"] if kind == "received" else exp["int"])


def test_vector_file_is_the_expected_one():
    assert VECTORS["schema"] == "indooro-channel-vectors/1"
    assert len(CASES) >= 20
    assert DECLARED_DIVERGENCES <= {c["id"] for c in CASES}


def test_no_case_is_skipped():
    skipped = [c["id"] for c in CASES if not set(c["terms"]) <= MODELLED]
    assert skipped == []


@pytest.mark.parametrize("case", [c for c in CASES if c["id"] not in DECLARED_DIVERGENCES], ids=lambda c: c["id"])
def test_case_passes(case):
    assert _agrees(case), (case["id"], _run(case), case["expected"])


@pytest.mark.parametrize("case", [c for c in CASES if c["id"] in DECLARED_DIVERGENCES], ids=lambda c: c["id"])
def test_declared_divergence_is_real(case):
    assert not _agrees(case), f"{case['id']} now agrees: remove it from DECLARED_DIVERGENCES and channel/README.md"


def test_divergences_are_listed_in_the_readme():
    text = (REPO_ROOT / "channel/README.md").read_text(encoding="utf-8")
    for cid in DECLARED_DIVERGENCES:
        assert cid in text
