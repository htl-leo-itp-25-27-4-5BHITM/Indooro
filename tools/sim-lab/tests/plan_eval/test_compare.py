"""Comparison with paired intervals and no verdict wording (spec: Plans are compared with intervals ...)."""
from __future__ import annotations

import re

import numpy as np
import pytest

from indooro_sim.plan_eval import compare as K, suite as S, sweep as W


def _runs(plan, values, suite):
    """values {world: [per-seed values]} on scenario coverage-tour."""
    out = []
    for w, vs in values.items():
        for seed, v in enumerate(vs, 1):
            out.append({"key": W.RunKey(plan, "coverage-tour", w, seed),
                        "strategies": {"trilateration": {"metrics": {"aisleCorrect": v, "wrongAisle": 1 - v, "aisleUndecided": 0.0,
                                                                      "aisleFailed": 0.0, "failureRate": 0.0, "p90": 2.0}, "cells": []}}})
    return out


def _plan(pid, suite, values, beacons=8):
    return {"id": pid, "beaconCount": beacons, "beaconsPer100m2": beacons / 3.62, "ruleCoverage": 0.93,
            "modelCoverage": {"nominal": 0.9, "pessimistic": 0.7}, "walking": True, "runs": _runs(pid, values, suite),
            "hotspotCells": {"trilateration": 3}, "loo": {"trilateration": {"minAisleCorrect": 0.5, "criticalBeacons": [2]}}}


def test_equal_plans_are_not_distinguishable():
    su = S.load_suite("quick")
    rng = np.random.default_rng(3)
    base = {"nominal": list(0.8 + 0.03 * rng.standard_normal(10)), "pessimistic": list(0.6 + 0.03 * rng.standard_normal(10))}
    other = {w: [v + 0.03 * rng.standard_normal() for v in vs] for w, vs in base.items()}
    cmp = K.build([_plan("a", su, base), _plan("b", su, other)], su, ["trilateration"])
    row_b = next(r for r in cmp["rows"] if r["plan"] == "b")
    assert row_b["differenceNote"] == K.NOT_DISTINGUISHABLE
    lo, hi = row_b["differenceCi95"]
    assert lo <= 0 <= hi
    assert "not distinguishable" in K.markdown_table(cmp) and "not distinguishable" in K.csv_text(cmp)


def test_clearly_different_plan_has_an_interval_excluding_zero_and_rows_are_sorted():
    su = S.load_suite("quick")
    ref = {"nominal": [0.8] * 10, "pessimistic": [0.5 + 0.005 * i for i in range(10)]}
    better = {"nominal": [0.85] * 10, "pessimistic": [0.7 + 0.005 * i for i in range(10)]}
    cmp = K.build([_plan("ref", su, ref), _plan("other", su, better)], su, ["trilateration"])
    assert cmp["referencePlan"] == "ref" and cmp["sortKey"] == "aisleCorrectWorstWorld"
    assert [r["plan"] for r in cmp["rows"]] == ["other", "ref"]
    other = cmp["rows"][0]
    assert other["differenceToReference"] == pytest.approx(0.2, abs=1e-6) and other["differenceNote"] == "above reference"
    assert other["worstWorld"] == "pessimistic" and cmp["rows"][1]["reference"] is True


def test_no_verdict_wording_in_generated_text():
    su = S.load_suite("quick")
    vals = {"nominal": [0.8, 0.82, 0.79], "pessimistic": [0.6, 0.62, 0.58]}
    cmp = K.build([_plan("a", su, vals), _plan("b", su, {w: [v - 0.1 for v in vs] for w, vs in vals.items()})], su, ["trilateration"])
    text = K.markdown_table(cmp) + K.csv_text(cmp) + cmp["note"] + cmp["sortKey"]
    assert not re.search(r"recommend|\bbest\b", text, re.I)
    assert K.csv_text(cmp).splitlines()[0] == "# Modellprognose, keine Messung"
    assert K.csv_text(cmp) == K.csv_text(cmp)


def test_plan_without_walking_results_gets_blank_walking_columns():
    su = S.load_suite("quick")
    p = {"id": "tiny", "beaconCount": 2, "beaconsPer100m2": 0.5, "ruleCoverage": 0.1, "modelCoverage": {"nominal": 0.2}, "walking": False,
         "runs": [], "hotspotCells": {}, "loo": {}}
    cmp = K.build([p], su, ["trilateration"])
    r = cmp["rows"][0]
    assert r["aisleCorrectWorstWorld"] is None and r["modelCoveragePessimistic"] is None
    assert "n/a" in K.markdown_table(cmp)
