"""Fingerprint and distance (task 3.1; spec: Structural fingerprint and family selection)."""
from __future__ import annotations

import copy

import pytest

from indooro_sim.storegen import archetype as A, fingerprint as F
from indooro_sim.storegen.store import make_store

from .conftest import DEMO_LAYOUT, read_json
from .test_validate import base, shelf


def fp(layout):
    return F.compute(layout)


def test_equal_layouts_distance_zero_and_features_complete():
    a = fp(base())
    assert set(a) == set(F.FEATURES) and F.distance(a, fp(base())) == 0.0


def test_symmetry_and_bounds():
    stores = [make_store(A.load(a), s).fingerprint for a in A.ARCHETYPE_IDS for s in (1, 2)]
    for x in stores:
        for y in stores:
            d = F.distance(x, y)
            assert d == F.distance(y, x) and 0.0 <= d <= 1.0
        assert F.distance(x, x) == 0.0


def test_distance_is_capped_per_feature():
    a = {f: 0.0 for f in F.FEATURES}
    b = dict(a, walkableCells=1e9)
    assert F.distance(a, b) == pytest.approx(1 / len(F.FEATURES))


def _more(layout, *extra):
    lay = copy.deepcopy(layout)
    lay["elements"].extend(extra)
    return lay


def test_each_feature_moves_the_distance_the_expected_way():
    ref = base()
    a = fp(ref)
    # shelfCount and walkableCells: one more shelf
    more = fp(_more(ref, shelf(9, 0, 0, 1, 1, "510/1")))
    assert more["shelfCount"] == a["shelfCount"] + 1 and more["walkableCells"] == a["walkableCells"] - 1
    # checkoutCount
    co = fp(_more(ref, {"id": 9100000008, "type": "checkout", "x": 4, "y": 10, "width": 2, "height": 2}))
    assert co["checkoutCount"] == a["checkoutCount"] + 1
    # aspect ratio
    wide = copy.deepcopy(ref)
    wide["gridSize"]["width"] = 24
    assert fp(wide)["aspectRatio"] == 2.0 and a["aspectRatio"] == 1.0
    # distance grows with the size of the change
    d1 = F.distance(a, fp(_more(ref, shelf(9, 0, 0, 1, 1, "510/1"))))
    d2 = F.distance(a, fp(_more(ref, shelf(9, 0, 0, 1, 1, "510/1"), shelf(10, 0, 2, 1, 1, "510/2"))))
    assert 0 < d1 < d2


def test_aisle_counts_and_widths_on_hand_built_layout():
    a = fp(base())
    assert a["verticalAisles"] >= 1 and a["aisleWidthMax"] >= 2
    narrow = base()
    narrow["elements"][1]["x"] = 6        # aisle between the rows shrinks from 2 m to 1 m
    wide = base()
    wide["elements"][1]["x"] = 8          # and grows to 3 m
    assert fp(narrow) != fp(wide)
    assert F.distance(fp(narrow), fp(wide)) > 0


def test_dead_end_aisle_on_hand_built_layout():
    # two shelf rows form a vertical aisle that is closed by a shelf at the top and open at the bottom
    open_lay = {"gridSize": {"width": 12, "height": 12}, "elements": [
        shelf(1, 2, 2, 3, 8, "501/1"), shelf(2, 7, 2, 3, 8, "502/1"),
        {"id": 9, "type": "entrance", "x": 5, "y": 10, "width": 2, "height": 2}]}
    closed = copy.deepcopy(open_lay)
    closed["elements"].append(shelf(3, 5, 0, 2, 2, "503/1"))   # cap at the top end of the aisle
    assert fp(closed)["deadEndAisles"] > fp(open_lay)["deadEndAisles"]
    assert fp(closed)["deadEndAisles"] >= 1


def test_entrance_steps():
    a = fp(base())
    assert 0 < a["meanEntranceToShelfSteps"] <= a["maxEntranceToShelfSteps"]
    no_entrance = base()
    no_entrance["elements"] = [e for e in no_entrance["elements"] if e["type"] != "entrance"]
    assert fp(no_entrance)["maxEntranceToShelfSteps"] == 0


def test_demo_layout_yields_a_fingerprint():
    f = fp(read_json(DEMO_LAYOUT))
    assert f["shelfCount"] == 48 and f["checkoutCount"] == 6 and f["walkableCells"] > 0
    assert f["aspectRatio"] == 1.5


def test_fingerprint_does_not_depend_on_generator_parameters():
    s = make_store(A.load("supermarket"), 3)
    assert F.compute(s.layout) == s.fingerprint


def test_archetypes_differ_structurally():
    fps = {a: make_store(A.load(a), 1).fingerprint for a in A.ARCHETYPE_IDS}
    ids = list(fps)
    for i, x in enumerate(ids):
        for y in ids[i + 1:]:
            assert F.distance(fps[x], fps[y]) > 0.1, (x, y)
