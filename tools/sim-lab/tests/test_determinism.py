from __future__ import annotations

import copy
import subprocess
import sys

import numpy as np

from conftest import DEMO, ROOM, generated, parse
from indooro_sim import generate, scenario
from indooro_sim.layout import grid_from_layout, plan_beacons_grid
from indooro_sim.signal import Beacon, SignalParams, SignalSimulator


def test_byte_identical_rerun():
    a = generate.generate("straight", 1, layout=DEMO)
    b = generate.generate("straight", 1, layout=DEMO)
    assert (a.recording, a.layout, a.world) == (b.recording, b.layout, b.world)


def test_byte_identical_via_cli(tmp_path):
    for d in ("A", "B"):
        r = subprocess.run([sys.executable, "-m", "indooro_sim.cli", "generate", "straight", "--seed", "1", "--out", str(tmp_path / d)],
                           capture_output=True, text=True)
        assert r.returncode == 0, r.stderr
    names = sorted(p.name for p in (tmp_path / "A").iterdir())
    assert len(names) == 3
    for n in names:
        assert (tmp_path / "A" / n).read_bytes() == (tmp_path / "B" / n).read_bytes()
        assert str(tmp_path).encode() not in (tmp_path / "A" / n).read_bytes()


def test_seed_changes_output_but_not_truth():
    a, b = parse(generated("straight", 1, DEMO).recording), parse(generated("straight", 2, DEMO).recording)
    ma = [l for l in a if l["type"] == "measurement"]
    mb = [l for l in b if l["type"] == "measurement"]
    assert ma != mb
    assert [l for l in a if l["type"] == "truth"] == [l for l in b if l["type"] == "truth"]


def test_random_tour_walker_depends_on_seed():
    sc = scenario.load_scenario("straight")
    sc["walker"] = {"kind": "random_tour", "nStops": 4, "pauseS": 2}
    a, b = generated(sc, 1, DEMO), generated(sc, 2, DEMO)
    ta = [l for l in parse(a.recording) if l["type"] == "truth"]
    tb = [l for l in parse(b.recording) if l["type"] == "truth"]
    assert ta != tb


def test_removing_a_beacon_leaves_other_beacons_draws_unchanged():
    g = grid_from_layout({"gridSize": {"width": 30, "height": 10}, "elements": []})
    pts = [Beacon(f"SIM{i:02d}", 3.0 * i, 5.0) for i in range(1, 9)]
    full = SignalSimulator(pts, SignalParams(), 7, grid=g)
    reduced = SignalSimulator([b for b in pts if b.name != "SIM05"], SignalParams(), 7, grid=g)

    def pose(t):
        return np.column_stack([np.full(len(t), 12.0) + 0.1 * t, np.full(len(t), 6.0)]), np.full(len(t), 0.0)
    pa = [p for p in full.packets_vec(pose, 0, 60) if p[1] != "SIM05"]
    pb = reduced.packets_vec(pose, 0, 60)
    assert pa == pb and len(pa) > 100


def test_scenario_run_without_one_beacon_keeps_other_measurements():
    sc = scenario.load_scenario("straight")
    full = parse(generated(sc, 1, DEMO).recording)
    sc2 = copy.deepcopy(sc)
    sc2["events"] = [{"kind": "beacon_dead", "beacon": "SIM05", "fromS": 0}]
    cut = parse(generated(sc2, 1, DEMO).recording)
    keep = lambda lines: [l for l in lines if l["type"] == "measurement" and l["beacon"] != "SIM05"]
    assert keep(full) == keep(cut) and keep(full)


def test_no_global_random_state_is_used():
    np.random.seed(1)
    a = generate.generate("straight", 3, layout=ROOM)
    np.random.seed(999)
    b = generate.generate("straight", 3, layout=ROOM)
    assert a.recording == b.recording
