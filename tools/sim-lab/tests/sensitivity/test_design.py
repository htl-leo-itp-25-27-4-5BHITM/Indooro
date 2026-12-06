"""Design expansion (task 2.1): shared base point, grids, deterministic order, budget."""
from __future__ import annotations

import json

import pytest

from indooro_sim import cli
from indooro_sim.sensitivity import design as D, study as ST


def _study(factors, design=None, seeds=(2001, 2002), layouts=("builtin:demo-supermarket",), scenarios=("standing",)):
    doc = {"schema": "indooro-sensitivity-study/1", "id": "t", "description": "t",
           "base": {"layouts": list(layouts), "scenarios": list(scenarios), "world": "nominal"},
           "seeds": list(seeds), "strategies": ["trilateration"], "factors": factors, "design": design or {"kind": "oat"}}
    return ST.from_doc(doc)


FIVE = lambda lo, base, hi, fid: {"id": fid, "levels": [lo, (lo + base) / 2, base, (base + hi) / 2, hi], "baseLevel": base}


def oat3():
    return _study([FIVE(4, 8, 16, "beaconSpacingM"), FIVE(-6, 0, 6, "txPowerShiftDb"), FIVE(2, 3.5, 5, "sigmaFastDb")])


def test_oat_shares_the_base_point():
    s = oat3()
    points = D.expand(s)
    assert len(points) == (3 * 4 + 1) * 2 == 26
    assert D.count(s) == 26
    base = [p for p in points if not p.condition.varied]
    assert len(base) == 2                      # one condition x two seeds, generated once
    levels = [dict(p.condition.values)["beaconSpacingM"] for p in points if p.condition.varied == ("beaconSpacingM",)]
    assert 8.0 not in levels                   # the base level appears once, in the base point


def test_oat_unvaried_factors_sit_at_their_base_level():
    for p in D.expand(oat3()):
        v = dict(p.condition.values)
        for fid, base in (("beaconSpacingM", 8.0), ("txPowerShiftDb", 0.0), ("sigmaFastDb", 3.5)):
            if fid not in p.condition.varied:
                assert v[fid] == base


def test_pair_grid_is_the_full_product():
    s = _study([FIVE(4, 8, 16, "beaconSpacingM"), {"id": "txPowerShiftDb", "levels": [-6, 0, 6], "baseLevel": 0}],
               {"kind": "grid", "factors": ["beaconSpacingM", "txPowerShiftDb"]}, layouts=("builtin:demo-supermarket", "builtin:testroom"))
    conds = D.conditions(s)
    assert len(conds) == 5 * 3
    assert D.count(s) == 15 * 2 * 1 * 2
    assert len({c.key for c in conds}) == 15
    assert [c for c in conds if not c.varied][0].key == "beaconSpacingM=8|txPowerShiftDb=0"


def test_order_is_deterministic_and_sorted():
    s = oat3()
    a, b = D.expand(s), D.expand(s)
    assert a == b
    assert a[0].condition.varied == ()                       # base first
    varied = [p.condition.varied for p in a if p.condition.varied]
    assert varied == sorted(varied)
    first = [p for p in a if p.condition.varied == ("beaconSpacingM",)]
    keys = [(dict(p.condition.values)["beaconSpacingM"], p.layout, p.scenario, p.seed) for p in first]
    assert keys == sorted(keys)


def test_layouts_scenarios_and_seeds_multiply():
    s = _study([FIVE(4, 8, 16, "beaconSpacingM")], layouts=("builtin:demo-supermarket", "builtin:testroom"),
               scenarios=("standing", "straight", "pause"), seeds=(2001, 2002, 2003))
    assert D.count(s) == 5 * 2 * 3 * 3


def test_label_names_factor_and_level():
    s = oat3()
    labels = {c.label() for c in D.conditions(s)}
    assert any(l.startswith("base point ") for l in labels) and "txPowerShiftDb=-6" in labels


def test_budget_exceeded_exits_2_before_any_run(tmp_path, capsys, monkeypatch):
    s = oat3()
    path = tmp_path / "s.json"
    path.write_text(json.dumps(s.doc), encoding="utf-8")
    called = []
    monkeypatch.setattr("indooro_sim.sensitivity.runner.run_points", lambda *a, **k: called.append(1))
    assert cli.main(["sensitivity", "run", str(path), "--no-replay", "--out", str(tmp_path / "o"), "--max-runs", "25"]) == 2
    err = capsys.readouterr().err
    assert "26" in err and "25" in err and not called


def test_check_budget_helper():
    D.check_budget(26, 26)
    with pytest.raises(D.BudgetError) as e:
        D.check_budget(2500, 2000)
    assert "2500" in str(e.value) and "2000" in str(e.value)
