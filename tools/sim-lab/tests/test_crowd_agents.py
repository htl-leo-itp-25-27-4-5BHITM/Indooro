"""Crowd agents (EP-59 design D9 tests 2 to 4): walkability, speed, pauses, count, common random numbers, snapshot probability."""
from __future__ import annotations

import json
import math

import numpy as np
import pytest

from conftest import DEMO, ROOM, REPO_ROOT
from indooro_sim import crowd, scenario
from indooro_sim.layout import StoreGrid, grid_from_layout
from indooro_sim.params import CrowdParams
from indooro_sim.scenario import BUILTIN_LAYOUTS


def grid_of(ref: str) -> StoreGrid:
    name = ref.split(":")[1]
    return grid_from_layout(json.loads(BUILTIN_LAYOUTS[name].read_text(encoding="utf-8")), name)


def open_grid(w: int, h: int) -> StoreGrid:
    return grid_from_layout({"shopName": "open", "gridSize": {"width": w, "height": h}, "elements": []}, "open")


@pytest.mark.parametrize("ref", [DEMO, ROOM])
def test_agents_stay_on_walkable_cells_and_respect_the_speed_bound(ref):
    grid, p = grid_of(ref), CrowdParams(crowd_density_per_100m2=3.0)
    agents = crowd.build_agents(grid, p, 7, 300.0)
    assert len(agents) == crowd.agent_count(len(crowd.walkable_cells(grid)), p) > 0
    times = np.arange(0.0, 301.0, 1.0)
    pos = crowd.agent_positions(agents, times)
    for a in range(len(agents)):
        for (x, y) in pos[a]:
            # on a cell centre or on the straight (axis-parallel) line between two walkable cell centres
            cx, cy = int(math.floor(x)), int(math.floor(y))
            assert grid.walkable((cx, cy)) or grid.walkable((int(math.floor(x - 0.5)), cy)) or grid.walkable((cx, int(math.floor(y - 0.5)))), (x, y)
        step = np.hypot(*np.diff(pos[a], axis=0).T)
        assert step.max() <= p.crowd_speed_max_mps * 1.0 + 1e-9
        for k in range(len(agents[a].t) - 1):          # vertex speed never above the maximum
            dt = agents[a].t[k + 1] - agents[a].t[k]
            assert np.hypot(*(agents[a].xy[k + 1] - agents[a].xy[k])) / dt <= p.crowd_speed_max_mps + 1e-9


def test_pauses_lie_in_the_configured_range_and_start_is_the_drawn_cell():
    grid, p = grid_of(DEMO), CrowdParams(crowd_density_per_100m2=3.0)
    starts = crowd.start_cells(grid, p, 7)
    agents = crowd.build_agents(grid, p, 7, 300.0)
    for a, cell in zip(agents, starts):
        assert tuple(a.xy[0]) == (cell[0] + 0.5, cell[1] + 0.5)
        assert tuple(crowd.agent_positions([a], np.array([0.0]))[0, 0]) == (cell[0] + 0.5, cell[1] + 0.5)
        pauses = [a.t[k + 1] - a.t[k] for k in range(len(a.t) - 1) if np.allclose(a.xy[k], a.xy[k + 1])]
        assert 0.0 <= pauses[0] <= p.crowd_pause_max_s                       # initial pause U(0, max)
        for d in pauses[1:]:
            assert p.crowd_pause_min_s - 1e-9 <= d <= p.crowd_pause_max_s + 1e-9


def test_agent_count_follows_density_and_area():
    p = CrowdParams(crowd_density_per_100m2=3.0)
    assert crowd.agent_count(1000, p) == 30
    assert crowd.agent_count(1000, p.with_(crowd_density_per_100m2=0.0)) == 0
    assert crowd.agent_count(104, p) == 3


def test_raising_the_density_keeps_the_earlier_agents_and_a_longer_run_only_extends():
    grid = grid_of(DEMO)
    lo = crowd.build_agents(grid, CrowdParams(crowd_density_per_100m2=1.5), 7, 120.0)
    hi = crowd.build_agents(grid, CrowdParams(crowd_density_per_100m2=3.0), 7, 120.0)
    assert 0 < len(lo) < len(hi)
    for a, b in zip(lo, hi):
        assert np.array_equal(a.t, b.t) and np.array_equal(a.xy, b.xy)
    longer = crowd.build_agents(grid, CrowdParams(crowd_density_per_100m2=1.5), 7, 240.0)
    for a, b in zip(lo, longer):
        assert np.array_equal(a.t, b.t[:len(a.t)]) and np.array_equal(a.xy, b.xy[:len(a.t)])


def test_different_seeds_give_different_agents():
    grid, p = grid_of(DEMO), CrowdParams(crowd_density_per_100m2=3.0)
    assert crowd.start_cells(grid, p, 1) != crowd.start_cells(grid, p, 2)


def test_snapshot_blocking_probability_matches_the_analytic_value():
    """channel/vectors/statistics.json entry crowd_shadow: open 40 x 30 m grid, 6 m link, 72 agents, 4000 seeds, t = 0.
    Measured once: estimate 0.30925 versus analytic 0.30295 (standard error 0.00727, tolerance 4 SE = 0.0291)."""
    entry = next(t for t in json.loads((REPO_ROOT / "channel/vectors/statistics.json").read_text(encoding="utf-8"))["terms"]
                 if t["term"] == "crowd_shadow")
    s, prm = entry["setup"], entry["params"]
    grid = open_grid(s["gridWidthM"], s["gridHeightM"])
    p = CrowdParams(crowd_density_per_100m2=prm["crowd_density_per_100m2"])
    n_agents = crowd.agent_count(len(crowd.walkable_cells(grid)), p)
    assert n_agents == s["agents"]
    rx, bc = np.array(s["receiver"]), np.array(s["beacon"])
    reach = p.crowd_body_radius_m + p.crowd_edge_m
    hits = 0
    for seed in range(s["seeds"]):
        cells = np.array(crowd.start_cells(grid, p, seed), dtype=float) + 0.5
        seg = bc - rx
        u = np.clip(((cells - rx) @ seg) / (seg @ seg), 0.0, 1.0)
        dist = np.hypot(*(cells - (rx + u[:, None] * seg)).T)
        hits += bool((dist < reach).any())
    expected = entry["checks"][0]["expected"]
    se = math.sqrt(expected * (1 - expected) / s["seeds"])
    assert abs(hits / s["seeds"] - expected) <= entry["toleranceStdErrors"] * se, (hits / s["seeds"], expected, se)


def test_open_grid_snapshot_agrees_with_the_crowd_loss_function():
    """An agent counted as blocking (inside the stadium) has a positive link loss unless it stands in the exclusion radius."""
    grid, p = open_grid(40, 30), CrowdParams(crowd_density_per_100m2=6.0)
    rx, bc = (17.0, 15.2), (23.0, 15.2)
    for seed in range(20):
        cells = [(c[0] + 0.5, c[1] + 0.5) for c in crowd.start_cells(grid, p, seed)]
        near = [c for c in cells if abs(c[1] - 15.2) < 0.5 and 17.0 <= c[0] <= 23.0]
        for c in near:
            assert crowd.link_loss(rx, bc, [c], p) > 0.0
