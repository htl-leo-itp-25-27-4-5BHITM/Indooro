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


# EP-27 motion golden: motion-straight, seed 1, testroom (separate from the EP-08 digest above). Same acceptance rule:
# a changed digest after a numpy or package upgrade is accepted explicitly, together with NUMPY.
MOTION_GOLDEN = "31f3941975115d35aacc5b82e68568d30e82e8e00a900329cf210acdba9b1d3d"


def motion_digest() -> str:
    g = generate.generate("motion-straight", 1, layout=ROOM)
    return hashlib.sha256((g.recording + g.layout + g.world).encode("utf-8")).hexdigest()


def test_motion_golden_digest():
    if np.__version__ != NUMPY:
        pytest.fail(f"numpy {np.__version__} differs from the pinned {NUMPY}: update constraints.txt, NUMPY and the goldens together")
    assert motion_digest() == MOTION_GOLDEN


@pytest.mark.performance
def test_600s_walk_with_motion_adds_little(capsys):
    sc = scenario.load_scenario("straight")
    sc["walker"] = {"kind": "random_tour", "nStops": 40, "pauseS": 4}
    sc["durationS"] = 600
    sc["beacons"] = {"plan": "grid", "spacingM": 8, "maxCount": 4}
    t0 = time.perf_counter()
    generate.generate(sc, 1, layout=DEMO)
    base = time.perf_counter() - t0
    t0 = time.perf_counter()
    generate.generate(sc, 1, layout=DEMO, motion="nominal")
    with_motion = time.perf_counter() - t0
    with capsys.disabled():
        print(f"\n[performance] 600 s walk: BLE only {base:.2f} s, with motion {with_motion:.2f} s, "
              f"added {with_motion - base:.2f} s (provisional budget 2 s)")
    assert with_motion - base < 2.0


# EP-59 crowd golden: crowd-busy, seed 1, testroom (separate from the EP-08 digest). Same acceptance rule as above.
CROWD_GOLDEN = "b325d1b8bc7145952dd29111a6fa8ea7c90d8ff19f791fc8f046e37b1b102e2a"


def crowd_digest() -> str:
    g = generate.generate("crowd-busy", 1, layout=ROOM)
    return hashlib.sha256((g.recording + g.layout + g.world).encode("utf-8")).hexdigest()


def test_crowd_golden_digest():
    if np.__version__ != NUMPY:
        pytest.fail(f"numpy {np.__version__} differs from the pinned {NUMPY}: update constraints.txt, NUMPY and the goldens together")
    assert crowd_digest() == CROWD_GOLDEN


@pytest.mark.performance
def test_300s_busy_crowd_with_40_beacons_within_budget(capsys):
    sc = scenario.load_scenario("crowd-busy")
    sc["walker"] = {"kind": "aisle_traverse", "untilS": 300}
    sc["durationS"] = 300
    sc["beacons"] = {"plan": "grid", "spacingM": 8, "maxCount": 40}
    t0 = time.perf_counter()
    generate.generate(sc, 1, layout=DEMO)
    with_crowd = time.perf_counter() - t0
    t0 = time.perf_counter()
    generate.generate(sc, 1, layout=DEMO, crowd="off")
    without = time.perf_counter() - t0
    with capsys.disabled():
        print(f"\n[performance] 300 s, 40 beacons, busy on demo-supermarket: {with_crowd:.2f} s (without crowd {without:.2f} s; provisional budget 15 s)")  # measured 2026-12-06 in the cloud sandbox: 1.07 s with crowd, 0.76 s without
    assert with_crowd < 15.0
