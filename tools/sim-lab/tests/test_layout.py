from __future__ import annotations

import numpy as np
import pytest

from indooro_sim.layout import grid_from_layout, load_layout, plan_beacons_grid
from conftest import REPO_ROOT

DEMO = REPO_ROOT / "backend/indooro_server/src/main/resources/default-layout.json"
ROOM = REPO_ROOT / "swift/indooro-EinkaeuferFinal/NavigationFixtures/synthetic/layout-synthetic-testraum.json"


def test_demo_supermarket_loads():
    g = load_layout(DEMO)
    assert (g.width, g.height) == (40, 60)
    assert g.blocked.shape == (60, 40)
    assert len(g.walkable_cells()) > 500
    assert g.model.model["aisles"], "the demo store has aisles"


def test_test_room_loads_with_beacons():
    g = load_layout(ROOM)
    assert (g.width, g.height) == (12, 10)
    assert len(g.beacons) > 0
    assert not g.blocked[g.obstacle_id >= 0].size == 0


def test_astar_is_deterministic_and_walkable():
    g = load_layout(DEMO)
    cells = g.walkable_cells()
    a, b = cells[0], cells[-1]
    p1, p2 = g.shortest_path(a, b), g.shortest_path(a, b)
    assert p1 == p2 and p1[0] == a and p1[-1] == b
    assert all(g.walkable(c) for c in p1)
    assert all(abs(u[0] - v[0]) + abs(u[1] - v[1]) == 1 for u, v in zip(p1, p1[1:]))


def test_blocked_length_and_crossings_vectorised():
    layout = {"gridSize": {"width": 10, "height": 3},
              "elements": [{"type": "shelf", "x": 4, "y": 0, "width": 2, "height": 3}]}
    g = grid_from_layout(layout)
    length, ids = g.blocked_length((0.5, 1.5), (9.5, 1.5))
    assert ids == (0,) and length == pytest.approx(2.0, abs=0.15)
    assert g.crossings((0.5, 1.5), (9.5, 1.5)) == 1
    assert g.blocked_length((0.5, 1.5), (3.5, 1.5)) == (0.0, ())


def test_rotated_and_cooler_elements_block():
    layout = {"gridSize": {"width": 6, "height": 6},
              "elements": [{"type": "cooler", "x": 0, "y": 0, "width": 2, "height": 1},
                           {"type": "shelf", "x": 3, "y": 2, "width": 2, "height": 1, "rotation": 90}]}
    g = grid_from_layout(layout)
    assert g.blocked[0, 0] and g.blocked[0, 1]
    assert g.blocked[1:4, 3:5].sum() >= 2  # rotated footprint is not the unrotated one only


def test_plan_beacons_grid_deterministic():
    g = load_layout(DEMO)
    assert plan_beacons_grid(g, 8.0) == plan_beacons_grid(g, 8.0)
