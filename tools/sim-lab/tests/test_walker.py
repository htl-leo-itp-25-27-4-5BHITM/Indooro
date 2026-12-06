from __future__ import annotations

import numpy as np
import pytest

from conftest import DEMO, ROOM
from indooro_sim import scenario, walker
from indooro_sim.generate import build_walk
from indooro_sim.layout import load_layout

LAYOUTS = {"demo": scenario.BUILTIN_LAYOUTS["demo-supermarket"], "room": scenario.BUILTIN_LAYOUTS["testroom"]}


@pytest.fixture(params=["demo", "room"])
def grid(request):
    return load_layout(LAYOUTS[request.param])


def _plan(grid, n=6):
    pts = [(f"SIM{i:02d}", x, y) for i, (_, x, y) in enumerate(__import__("indooro_sim.layout", fromlist=["x"]).plan_beacons_grid(grid, 7.0), 1)]
    return pts or [("SIM01", 2.0, 2.0)]


def _walks(grid):
    return {
        "stand": walker.stand(grid), "aisle_traverse": walker.aisle_traverse(grid), "aisle_change": walker.aisle_change(grid),
        "u_turn": walker.u_turn(grid), "pause_tour": walker.pause_tour(grid),
        "pass_beacon": walker.pass_beacon(grid, _plan(grid)),
        "random_tour": walker.random_tour(grid, np.random.default_rng(3), 4),
        "sparse": walker.sparse_area_walk(grid, _plan(grid)[:1], 2),
    }


def test_every_truth_point_is_walkable_and_speed_in_range(grid):
    for name, w in _walks(grid).items():
        ts = np.arange(0, w.duration, 0.25)
        xy, _ = w.pose_many(ts)
        for x, y in xy:
            assert grid.walkable((int(x), int(y))), (name, x, y)
        speeds = [w.speed(t) for t in ts]
        assert max(speeds) <= 1.4 + 1e-9, name


def test_generation_is_deterministic(grid):
    a, b = _walks(grid), _walks(grid)
    for k in a:
        assert np.array_equal(a[k].t, b[k].t) and np.array_equal(a[k].xy, b[k].xy), k


def test_pose_many_matches_pose(grid):
    w = walker.pause_tour(grid)
    ts = np.linspace(0, w.duration, 57)
    xy, heading = w.pose_many(ts)
    for t, p, h in zip(ts, xy, heading):
        (x, y), hh = w.pose(float(t))
        assert (x, y) == pytest.approx(tuple(p), abs=1e-9)
        if hh is None:
            assert np.isnan(h)
        else:
            assert h == pytest.approx(hh, abs=1e-9)


def test_u_turn_reverses_heading(grid):
    w = walker.u_turn(grid)
    _, h = w.pose_many(np.array([w.t[1] + 0.5, w.duration - 0.5]))
    delta = abs((h[1] - h[0] + np.pi) % (2 * np.pi) - np.pi)
    assert delta == pytest.approx(np.pi, abs=1e-6)


def test_pass_beacon_gets_close_to_the_beacon():
    g = load_layout(LAYOUTS["demo"])
    plan = _plan(g)
    w = walker.pass_beacon(g, plan)  # "auto": the beacon a walker can get closest to
    bid = next(b for b in plan if b[0] == w.label.split(":")[1])
    xy, _ = w.pose_many(np.arange(0, w.duration, 0.25))
    assert np.hypot(xy[:, 0] - bid[1], xy[:, 1] - bid[2]).min() <= 1.0 + 1e-9


def test_sparse_area_walk_starts_where_few_beacons_are_audible():
    g = load_layout(LAYOUTS["demo"])
    plan = _plan(g)
    w = walker.sparse_area_walk(g, plan, 2, 10.0)
    for pos in (w.xy[0], w.xy[-1]):
        near = sum(1 for _, x, y in plan if np.hypot(x - pos[0], y - pos[1]) <= 10.0)
        assert near <= 2


def test_unreachable_waypoint_is_an_error_with_code():
    g = load_layout(LAYOUTS["demo"])
    shelf = next(e for e in g.elements if e.get("type") == "shelf")
    cell = (int(shelf["x"]), int(shelf["y"]))
    with pytest.raises(walker.WalkError, match="E_WALK_NOT_WALKABLE"):
        walker.route(g, [g.walkable_cells()[0], cell])


def test_unreachable_target_via_cli(tmp_path):
    import json, subprocess, sys
    g = load_layout(LAYOUTS["demo"])
    shelf = next(e for e in g.elements if e.get("type") == "shelf")
    doc = scenario.load_scenario("straight")
    doc["id"] = "bad-target"
    doc["walker"] = {"kind": "route", "waypoints": [list(g.walkable_cells()[0]), [int(shelf["x"]), int(shelf["y"])]]}
    f = tmp_path / "s.json"
    f.write_text(json.dumps(doc))
    r = subprocess.run([sys.executable, "-m", "indooro_sim.cli", "generate", str(f), "--seed", "1", "--out", str(tmp_path / "o")],
                       capture_output=True, text=True)
    assert r.returncode == 3 and "E_WALK_NOT_WALKABLE" in r.stderr


def test_build_walk_for_all_catalogue_scenarios_is_deterministic():
    from indooro_sim.scenario import resolve, load_scenario, catalogue_ids
    for sid in catalogue_ids():
        r = resolve(load_scenario(sid), layout=ROOM)
        a, b = build_walk(r, 1), build_walk(r, 1)
        assert np.array_equal(a.xy, b.xy)
