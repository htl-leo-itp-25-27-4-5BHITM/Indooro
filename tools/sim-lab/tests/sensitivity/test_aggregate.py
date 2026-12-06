"""Aggregation (task 3.3): statistics, bootstrap reproducibility, paired differences, monotonicity, ranking."""
from __future__ import annotations

import json
import random

import numpy as np
import pytest

from indooro_sim.sensitivity import aggregate as AG, design as D, report as RP, study as ST

from .conftest import tiny_doc

SEEDS = tuple(range(2001, 2011))


def fake_results(study, fn, strategies=("trilateration",), layouts=None):
    """Synthetic runs: fn(condition_levels: dict, layout, scenario, seed) -> {metric: value} for aisleCorrect etc."""
    out = []
    for i, p in enumerate(D.expand(study)):
        v = fn(dict(p.condition.values), p.layout, p.scenario, p.seed)
        out.append({"index": i, "point": p, "radio": {"heardMedian": v.get("heard", 3.0), "heard3Share": v.get("h3", 0.5),
                                                        "heardZeroShare": 0.0, "epochs": 10},
                    "layoutInfo": {"beaconCount": 10, "walkableCells": 1000, "beaconsPer100m2": 1.0},
                    "strategies": {s: {"aisleCorrect": v["ac"], "wrongAisle": v.get("wa", 1 - v["ac"]), "aisleUndecided": 0.0,
                                       "aisleFailed": 0.0, "failureRate": v.get("fr", 0.0), "p90": 2.0, "jumpRate": 0.0,
                                       "timeToFirstFix": 1.0, "noFix": 0.0} for s in strategies},
                    "truthLinesPassed": 0, "truthLinesRemoved": 1})
    return out


def study_of(levels, seeds=SEEDS, fid="sigmaFastDb", base=None, **extra):
    doc = tiny_doc(seeds=list(seeds), factors=[{"id": fid, "levels": levels, "baseLevel": base if base is not None else levels[len(levels) // 2]}], **extra)
    return ST.from_doc(doc)


def assemble(study, results, **k):
    return AG.assemble(study, results, ("trilateration",), None, resamples=200, **k)


def noisy(base_by_level):
    def fn(levels, layout, scenario, seed):
        rng = random.Random(seed)
        return {"ac": base_by_level[levels["sigmaFastDb"]] + rng.uniform(-0.01, 0.01)}
    return fn


def test_per_level_statistics_and_interval():
    s = study_of([2.0, 3.5, 5.0])
    r = assemble(s, fake_results(s, noisy({2.0: 0.95, 3.5: 0.90, 5.0: 0.80})))
    f = r["factors"][0]
    st = f["points"][0]["metrics"]["trilateration"]["aisleCorrect"]
    assert set(st) == {"mean", "sd", "min", "max", "n", "ci95"} and st["n"] == 10
    assert st["min"] <= st["mean"] <= st["max"] and st["ci95"][0] <= st["mean"] <= st["ci95"][1]
    assert abs(st["mean"] - 0.95) < 0.02


def test_four_aisle_shares_always_together():
    s = study_of([2.0, 3.5, 5.0])
    r = assemble(s, fake_results(s, noisy({2.0: 0.95, 3.5: 0.90, 5.0: 0.80})))
    for p in r["factors"][0]["points"]:
        assert {"aisleCorrect", "wrongAisle", "aisleUndecided", "aisleFailed"} <= set(p["metrics"]["trilateration"])


def test_bootstrap_is_reproducible_from_the_seed():
    s = study_of([2.0, 3.5, 5.0])
    res = fake_results(s, noisy({2.0: 0.95, 3.5: 0.90, 5.0: 0.80}))
    a = json.dumps(assemble(s, res), sort_keys=True)
    b = json.dumps(assemble(s, res), sort_keys=True)
    assert a == b
    s2 = ST.from_doc({**s.doc, "bootstrapSeed": 99})
    assert json.dumps(assemble(s2, res), sort_keys=True) != a


def test_paired_difference_to_base_and_base_has_none():
    s = study_of([2.0, 3.5, 5.0])
    r = assemble(s, fake_results(s, lambda lv, l, sc, seed: {"ac": 0.9 - 0.02 * (lv["sigmaFastDb"] - 3.5)}))
    pts = {p["level"]: p for p in r["factors"][0]["points"]}
    assert pts[3.5]["pairedToBase"] is None and pts[3.5]["isBase"] is True
    d = pts[5.0]["pairedToBase"]["trilateration"]["aisleCorrect"]
    assert abs(d["mean"] - (-0.03)) < 1e-9 and d["ci95"][0] <= d["mean"] <= d["ci95"][1]
    assert pts[2.0]["pairedToBase"]["radio"]["heard3Share"]["mean"] == 0.0


def test_spacing_uses_independent_bootstrap_and_is_flagged():
    s = study_of([4.0, 8.0, 16.0], fid="beaconSpacingM")
    rng = {}
    def fn(lv, l, sc, seed):
        return {"ac": 0.9 + random.Random(f"{lv['beaconSpacingM']}-{seed}").uniform(-0.05, 0.05)}
    r = assemble(s, fake_results(s, fn))
    f = r["factors"][0]
    assert f["commonRandomNumbers"] is False and all(p["pairedBootstrap"] == "independent" for p in f["points"] if not p["isBase"])
    s2 = study_of([2.0, 3.5, 5.0])
    r2 = assemble(s2, fake_results(s2, noisy({2.0: 0.9, 3.5: 0.9, 5.0: 0.9})))
    assert r2["factors"][0]["commonRandomNumbers"] is True


def test_exploratory_below_ten_seeds():
    s = study_of([2.0, 3.5, 5.0], seeds=(2001, 2002, 2003, 2004))
    r = assemble(s, fake_results(s, noisy({2.0: 0.95, 3.5: 0.90, 5.0: 0.80})))
    assert all(p["exploratory"] for p in r["factors"][0]["points"])
    assert any("exploratory" in w for w in r["warnings"])
    s10 = study_of([2.0, 3.5, 5.0])
    assert not any(p["exploratory"] for p in assemble(s10, fake_results(s10, noisy({2.0: 0.9, 3.5: 0.9, 5.0: 0.9})))["factors"][0]["points"])


@pytest.mark.parametrize("means,expect", [
    ([0.80, 0.85, 0.90], "increasing"), ([0.90, 0.85, 0.80], "decreasing"), ([0.80, 0.92, 0.85], "non-monotone"),
])
def test_monotonicity_classes(means, expect):
    assert AG.classify(means, [0.0, 0.1]) == expect


def test_flat_when_every_level_is_inside_the_base_interval():
    assert AG.classify([0.89, 0.90, 0.91], [0.88, 0.92]) == "flat"
    assert AG.classify([0.89, 0.90, 0.95], [0.88, 0.92]) == "increasing"


def test_non_monotone_response_is_kept_unsmoothed_in_the_result():
    s = study_of([2.0, 3.5, 5.0])
    r = assemble(s, fake_results(s, noisy({2.0: 0.80, 3.5: 0.92, 5.0: 0.85})))
    eff = r["factors"][0]["effects"]["trilateration"]["aisleCorrect"]
    assert eff["monotone"] == "non-monotone" and [round(x, 2) for x in eff["levelMeans"]] == [0.80, 0.92, 0.85]
    assert abs(eff["rangeEffect"] - 0.12) < 0.02


def test_flat_factor_report_says_no_effect_was_detected_within_the_swept_range():
    s = study_of([2.0, 3.5, 5.0])
    r = assemble(s, fake_results(s, noisy({2.0: 0.900, 3.5: 0.900, 5.0: 0.900})))
    assert r["factors"][0]["effects"]["trilateration"]["aisleCorrect"]["monotone"] == "flat"
    text = RP.render(r)
    assert ("aisleCorrect (trilateration): no effect was detected within the swept range (2 to 5 dB); "
            "every level mean lies inside the base interval.") in text


def test_non_monotone_report_lists_the_unsmoothed_level_means_in_level_order():
    s = study_of([2.0, 3.5, 5.0])
    r = assemble(s, fake_results(s, noisy({2.0: 0.80, 3.5: 0.92, 5.0: 0.85})))
    eff = r["factors"][0]["effects"]["trilateration"]["aisleCorrect"]
    assert eff["monotone"] == "non-monotone"
    text = RP.render(r)
    line = next(x for x in text.splitlines() if "aisleCorrect (trilateration): non-monotone response over 2 to 5 dB" in x)
    listed = line.split("(unsmoothed, in level order): ")[1].rstrip(".").split(", ")
    assert len(listed) == 3 and [round(float(x), 2) for x in listed] == [0.80, 0.92, 0.85]


def test_range_effect_and_ranking_with_ranges():
    doc = tiny_doc(seeds=list(SEEDS), factors=[{"id": "sigmaFastDb", "levels": [2.0, 3.5, 5.0], "baseLevel": 3.5},
                                               {"id": "advIntervalS", "levels": [0.1, 0.5, 0.9], "baseLevel": 0.5}])
    s = ST.from_doc(doc)
    def fn(lv, l, sc, seed):
        return {"ac": 0.95 - 0.05 * abs(lv["sigmaFastDb"] - 3.5) / 1.5 - 0.20 * abs(lv["advIntervalS"] - 0.5) / 0.4}
    r = assemble(s, fake_results(s, fn))
    rows = next(x for x in r["ranking"] if x["basis"] == "trilateration")["rows"]
    assert [x["factor"] for x in rows] == ["advIntervalS", "sigmaFastDb"]
    assert rows[0]["range"] == [0.1, 0.9] and rows[0]["unit"] == "s"
    assert rows[0]["rangeEffect"]["wrongAisle"] > rows[1]["rangeEffect"]["wrongAisle"]


def test_grid_cells_and_slices():
    doc = tiny_doc(seeds=list(SEEDS), factors=[{"id": "beaconSpacingM", "levels": [4, 8, 16], "baseLevel": 8},
                                               {"id": "txPowerShiftDb", "levels": [-6, 0, 6], "baseLevel": 0}],
                   design={"kind": "grid", "factors": ["beaconSpacingM", "txPowerShiftDb"]})
    s = ST.from_doc(doc)
    r = assemble(s, fake_results(s, lambda lv, l, sc, seed: {"ac": 0.5 + 0.01 * lv["txPowerShiftDb"] - 0.01 * lv["beaconSpacingM"]}))
    assert len(r["grid"]) == 9
    cell = next(c for c in r["grid"] if c["levels"] == {"beaconSpacingM": 4.0, "txPowerShiftDb": 6.0})
    assert abs(cell["metrics"]["trilateration"]["aisleCorrect"]["mean"] - (0.5 + 0.06 - 0.04)) < 1e-9
    f = next(x for x in r["factors"] if x["id"] == "txPowerShiftDb")       # slice at the other factor's base level
    assert [round(p["metrics"]["trilateration"]["aisleCorrect"]["mean"], 3) for p in f["points"]] == [0.36, 0.42, 0.48]


def test_equal_weight_per_layout_scenario_cell():
    doc = tiny_doc(seeds=list(SEEDS), base={"layouts": ["builtin:demo-supermarket", "builtin:testroom"], "scenarios": ["standing"], "world": "nominal"},
                   factors=[{"id": "sigmaFastDb", "levels": [2.0, 3.5, 5.0], "baseLevel": 3.5}])
    s = ST.from_doc(doc)
    r = assemble(s, fake_results(s, lambda lv, l, sc, seed: {"ac": 1.0 if l.endswith("testroom") else 0.5}))
    assert r["layoutCount"] == 2
    assert abs(r["factors"][0]["points"][0]["metrics"]["trilateration"]["aisleCorrect"]["mean"] - 0.75) < 1e-9


def test_thresholds_report_the_first_failing_level():
    s = study_of([2.0, 3.5, 5.0], thresholds=[{"metric": "aisleCorrect", "op": ">=", "value": 0.85}])
    r = assemble(s, fake_results(s, noisy({2.0: 0.95, 3.5: 0.90, 5.0: 0.80})))
    t = r["factors"][0]["thresholdCrossings"][0]
    assert t["source"] == "trilateration" and t["firstFailingLevel"] == 5.0


def test_estimator_default_note_only_where_a_level_equals_the_default():
    doc = tiny_doc(seeds=list(SEEDS), factors=[{"id": "txPowerShiftDb", "levels": [-6, 0, 6], "baseLevel": 0}])
    s = ST.from_doc(doc)
    r = assemble(s, fake_results(s, lambda lv, l, sc, seed: {"ac": 0.9}))
    notes = r["factors"][0]["estimatorDefaultNotes"]       # base world p1m -66, shift -6 -> -72 = trilateration default
    assert notes == [{"strategy": "trilateration", "level": -6.0, "parameter": "p1m_dbm", "value": -72.0}]
    r2 = assemble(study_of([2.0, 3.5, 5.0]), fake_results(study_of([2.0, 3.5, 5.0]), lambda lv, l, sc, seed: {"ac": 0.9}))
    assert r2["factors"][0]["estimatorDefaultNotes"] == []


def test_no_replay_results_have_no_positioning_metrics():
    s = study_of([2.0, 3.5, 5.0])
    res = fake_results(s, lambda lv, l, sc, seed: {"ac": 0.9})
    for x in res:
        x["strategies"] = {}
    r = AG.assemble(s, res, (), None, resamples=100)
    assert r["strategies"] == [] and r["replay"] is None
    assert all(p["metrics"] == {} for p in r["factors"][0]["points"])
