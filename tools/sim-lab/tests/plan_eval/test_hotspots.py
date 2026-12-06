"""Wrong-aisle hot spots (spec: Wrong-aisle hot spots are mapped with a minimum-sample rule)."""
from __future__ import annotations

import json

import pytest

from indooro_sim import spatial
from indooro_sim.plan_eval import hotspots as H, sweep as W

from .conftest import MINI_LAYOUT

CFG = {"minSamples": 10, "wrongAisleShare": 0.25}


def _model():
    return spatial.build(json.loads(MINI_LAYOUT.read_text(encoding="utf-8")))


def _run(cells):
    return {"key": W.RunKey("p", "coverage-tour", "nominal", 1), "strategies": {"trilateration": {"metrics": {}, "cells": cells}}}


def _epochs(x, y, n, wrong, failed=0):
    return [[x, y, "w"]] * wrong + [[x, y, "f"]] * failed + [[x, y, "c"]] * (n - wrong - failed)


def _aisle_cells(model, count):
    ys, xs = (model.aisle_index > 0).nonzero()
    return sorted(zip(xs.tolist(), ys.tolist()), key=lambda c: (c[1], c[0]))[:count]


def test_insufficient_cell_is_marked_not_zero_and_not_listed():
    model = _model()
    (cx, cy), (dx, dy) = _aisle_cells(model, 2)
    acc = H.accumulate([_run(_epochs(cx, cy, 4, 2) + _epochs(dx, dy, 12, 6))], "trilateration")
    cells = H.build_grid(acc, model, 10)
    small = next(c for c in cells if (c["x"], c["y"]) == (cx, cy))
    assert small["insufficient"] is True and small["n"] == 4 and small["wrongAisleShare"] is None
    assert [(c["x"], c["y"]) for c in H.top_cells(cells)] == [(dx, dy)]
    svg = H.hotspot_svg("p", "trilateration", cells, model, [(1, 3.0, 2.0)], CFG)
    assert H.svg.GREY in svg and "Modellprognose, keine Messung" in svg


def test_ordering_of_the_top_list():
    model = _model()
    a, b, c = _aisle_cells(model, 3)
    runs = [_run(_epochs(*a, 30, 18) + _epochs(*b, 12, 6) + _epochs(*c, 5, 4))]
    cells = H.build_grid(H.accumulate(runs, "trilateration"), model, 10)
    top = H.top_cells(cells)
    assert [(t["x"], t["y"]) for t in top] == [a, b]
    assert [t["wrongAisleShare"] for t in top] == [0.6, 0.5]
    assert H.hotspot_count(cells, 0.25) == 2
    doc = H.hotspot_doc("p", "trilateration", cells, H.accumulate(runs, "trilateration"), CFG)
    assert doc["hotspotCells"] == 2 and doc["origin"] == "simulated" and doc["label"] == "Modellprognose, keine Messung"
    assert doc["topAisles"] and doc["topAisles"][0]["wrongAisleShare"] >= doc["topAisles"][-1]["wrongAisleShare"]


def test_shares_sum_and_failed_share():
    model = _model()
    (x, y), = _aisle_cells(model, 1)
    cells = H.build_grid(H.accumulate([_run(_epochs(x, y, 20, 5, failed=4))], "trilateration"), model, 10)
    c = next(c for c in cells if (c["x"], c["y"]) == (x, y))
    assert (c["aisleCorrectShare"], c["wrongAisleShare"], c["failedShare"]) == (0.55, 0.25, 0.2)


def test_svg_is_deterministic_and_carries_the_label():
    model = _model()
    cells_a = H.build_grid(H.accumulate([_run(_epochs(*_aisle_cells(model, 1)[0], 20, 5))], "trilateration"), model, 10)
    s1 = H.hotspot_svg("p", "trilateration", cells_a, model, [(1, 3.0, 2.0)], CFG)
    s2 = H.hotspot_svg("p", "trilateration", cells_a, model, [(1, 3.0, 2.0)], CFG)
    assert s1 == s2 and s1.rstrip().endswith("</svg>") and "<text" in s1
    footer = [l for l in s1.splitlines() if "Modellprognose, keine Messung" in l and l.startswith('<text x="4" y="')]
    assert footer
