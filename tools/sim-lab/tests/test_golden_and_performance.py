"""Golden digest (pins numpy and package behaviour) and the provisional performance budget."""
from __future__ import annotations

import hashlib
import time

import numpy as np
import pytest

from conftest import DEMO, ROOM
from indooro_sim import generate, scenario

# straight, seed 1, testroom. A changed digest after a numpy or package upgrade must be accepted explicitly:
# recompute with `digest()` below and update NUMPY and GOLDEN together.
NUMPY = "2.5.5"
GOLDEN = "ae0ad0ad6911a79ca7aef26c05e3200e5602446b49b3e47c43ffaa2973ef6eb7"


def digest() -> str:
    g = generate.generate("straight", 1, layout=ROOM)
    return hashlib.sha256((g.recording + g.layout + g.world).encode("utf-8")).hexdigest()


def test_golden_digest():
    if np.__version__ != NUMPY:
        pytest.fail(f"numpy {np.__version__} differs from the pinned {NUMPY}: update constraints.txt, NUMPY and GOLDEN together")
    assert digest() == GOLDEN


@pytest.mark.performance
def test_300s_with_40_beacons_within_budget(capsys):
    sc = scenario.load_scenario("straight")
    sc["walker"] = {"kind": "aisle_traverse", "untilS": 300}
    sc["durationS"] = 300
    sc["beacons"] = {"plan": "grid", "spacingM": 8, "maxCount": 40}
    t0 = time.perf_counter()
    g = generate.generate(sc, 1, layout=DEMO)
    elapsed = time.perf_counter() - t0
    with capsys.disabled():
        print(f"\n[performance] 300 s, 40 beacons: {elapsed:.2f} s (provisional budget 10 s)")
    assert g.recording.count(chr(34) + "type" + chr(34) + ":" + chr(34) + "measurement" + chr(34)) > 100
    assert elapsed < 10.0
