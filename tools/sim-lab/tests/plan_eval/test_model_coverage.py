"""Model coverage (spec: Model coverage is reported per world next to rule coverage)."""
from __future__ import annotations

import json
import math

import pytest

from indooro_sim import scenario as sc
from indooro_sim.layout import grid_from_layout
from indooro_sim.plan_eval import coverage as C
from indooro_sim.signal import path_loss_rssi

EMPTY10 = {"gridSize": {"width": 10, "height": 10}, "elements": []}


def _p(world):
    return C.signal_params(sc.load_world(world))


def _cov(doc, beacons, world="nominal", k=1):
    grid = grid_from_layout(doc, "t")
    return grid, C.model_coverage(C.Obstacles(grid, beacons), _p(world), k)


def test_single_beacon_matches_a_hand_calculation():
    p = _p("nominal")
    grid, res = _cov(EMPTY10, [(5.0, 5.0)])
    sums = {tuple(c): s for c, s in zip(res["cells"], res["sums"])}

    def hand(cell):
        d = math.hypot(cell[0] + 0.5 - 5.0, cell[1] + 0.5 - 5.0)
        mu = float(path_loss_rssi(d, p))
        sigma = math.sqrt(p.sigma_shadow_db ** 2 + p.sigma_fast_db ** 2)
        z = (mu - p.sensitivity_dbm) / sigma
        return 0.5 * (1 + math.erf(z / math.sqrt(2))) * (1 - p.loss_base)

    nearest, farthest = (4, 4), (0, 0)
    assert sums[nearest] > 0.8 and sums[farthest] < sums[nearest]
    for cell in (nearest, farthest, (9, 9), (2, 7)):
        assert sums[cell] == pytest.approx(hand(cell), abs=1e-6)
    assert res["sigmaTotal"] == pytest.approx(math.sqrt(25 + 3.5 ** 2))


def test_pessimistic_world_covers_less():
    doc = {"gridSize": {"width": 30, "height": 20}, "elements": [{"type": "shelf", "x": 10, "y": 5, "width": 2, "height": 10}]}
    beacons = [(3.0, 3.0), (25.0, 17.0), (15.0, 10.0)]
    _, nom = _cov(doc, beacons, "nominal", k=3)
    _, pes = _cov(doc, beacons, "pessimistic", k=3)
    assert pes["share"] <= nom["share"]
    assert sum(pes["sums"]) < sum(nom["sums"])


def test_shelf_between_beacon_and_cell_lowers_the_value():
    open_doc = EMPTY10
    shelf_doc = {"gridSize": {"width": 10, "height": 10}, "elements": [{"type": "shelf", "x": 5, "y": 0, "width": 1, "height": 10}]}
    _, a = _cov(open_doc, [(1.5, 5.0)])
    _, b = _cov(shelf_doc, [(1.5, 5.0)])
    sa = {tuple(c): s for c, s in zip(a["cells"], a["sums"])}
    sb = {tuple(c): s for c, s in zip(b["cells"], b["sums"])}
    assert sb[(8, 5)] < sa[(8, 5)]


def test_map_documents_are_labelled_and_deterministic():
    grid, res = _cov(EMPTY10, [(5.0, 5.0)])
    doc = C.model_map_doc("p", "nominal", res, 10, 10, 1, "Modellprognose, keine Messung", "SIMULATED: model prediction, not a measurement")
    assert doc["origin"] == "simulated" and doc["label"] == "Modellprognose, keine Messung" and len(doc["cells"]) == 100
    s1 = C.model_map_svg(grid, "p", "nominal", res, [(1, 5.0, 5.0)], 1, "Modellprognose, keine Messung")
    s2 = C.model_map_svg(grid, "p", "nominal", res, [(1, 5.0, 5.0)], 1, "Modellprognose, keine Messung")
    assert s1 == s2 and "Modellprognose, keine Messung" in s1 and s1.startswith("<svg")
    json.dumps(doc)
