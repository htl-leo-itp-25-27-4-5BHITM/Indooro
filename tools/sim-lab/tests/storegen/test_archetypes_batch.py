"""Seeds 1 to 200 of every archetype: no findings, few redraws, values inside the archetype ranges, intended aisle
widths recovered (task 2.6; spec: Backend rules hold, Every generated store is valid under the spatial model)."""
from __future__ import annotations

import time

import pytest

from indooro_sim import spatial
from indooro_sim.storegen import archetype as A, validate as V

SEEDS = range(1, 201)
_cache: dict = {}


def _batch(aid):
    if aid not in _cache:
        arch = A.load(aid)
        _cache[aid] = (arch, [V.generate(arch, s) for s in SEEDS])
    return _cache[aid]


@pytest.mark.parametrize("aid", A.ARCHETYPE_IDS)
def test_no_finding_and_few_draws(aid):
    arch, gens = _batch(aid)
    assert sum(g.draws for g in gens) / len(gens) <= 5
    for g in gens:
        assert V.check(g.layout, arch, g.intents) == []
        assert V.validate_backend_rules(g.layout) == []


@pytest.mark.parametrize("aid", A.ARCHETYPE_IDS)
def test_values_inside_archetype_ranges(aid):
    arch, gens = _batch(aid)
    for g in gens:
        lay = g.layout
        w, h = lay["gridSize"]["width"], lay["gridSize"]["height"]
        assert arch["size"]["widthM"][0] <= w <= arch["size"]["widthM"][1]
        assert arch["size"]["heightM"][0] <= h <= arch["size"]["heightM"][1]
        shelves = [e for e in lay["elements"] if e["type"] == "shelf"]
        checkouts = [e for e in lay["elements"] if e["type"] == "checkout"]
        assert arch["shelfCount"][0] <= len(shelves) <= arch["shelfCount"][1]
        assert arch["checkouts"]["count"][0] <= len(checkouts) <= arch["checkouts"]["count"][1]


@pytest.mark.parametrize("aid", A.ARCHETYPE_IDS)
def test_reachability_and_intended_aisles(aid):
    """EP-02 model: one component, every target reachable with an access cell; the aisle at each probe has the
    intended orientation and width (spec scenarios: Reachability of all shelves, Intended aisle width recovered)."""
    _, gens = _batch(aid)
    for g in gens:
        m = g.model
        assert len(m["components"]) == 1
        assert all(t["reachable"] and t["accessCell"] is not None for t in m["targets"])
        assert all(e["cell"] is not None and e["componentId"] == "k0" for e in m["entrances"])
        by_id = {a["id"]: a for a in m["aisles"]}
        for it in g.intents:
            a = by_id[spatial.aisle_at(m, it.probe[0] + 0.5, it.probe[1] + 0.5)]
            assert a["orientation"] == it.kind
            assert a["minWidth"] <= it.width <= a["maxWidth"]


def test_fixed_width_archetype_recovers_exactly_three():
    _, gens = _batch("discounter")
    for g in gens:
        m = g.model
        by_id = {a["id"]: a for a in m["aisles"]}
        for it in g.intents:
            a = by_id[spatial.aisle_at(m, it.probe[0] + 0.5, it.probe[1] + 0.5)]
            assert a["minWidth"] == a["maxWidth"] == 3


def test_batch_runtime_is_bounded():
    start = time.perf_counter()
    for aid in A.ARCHETYPE_IDS:
        arch = A.load(aid)
        for s in range(1, 21):
            V.generate(arch, s)
    assert time.perf_counter() - start < 15   # 100 stores; the full 1000-store batch runs in about 15 s
