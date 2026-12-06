"""Budgets, fixed beacons, baseline and error codes (spec: Inputs, budget and fixed beacons are validated)."""
from __future__ import annotations

import hashlib

import pytest

from indooro_sim.optimize import inputs as I
from indooro_sim.optimize.candidates import planner_baseline

from .conftest import DATA, DEMO_LAYOUT, MINI_LAYOUT


def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()


def write(tmp_path, name, text):
    p = tmp_path / name
    p.write_text(text)
    return p


def test_budgets_are_sorted_unique_and_bounded():
    assert I.parse_budgets(["24", 16, "16"]) == [16, 24]
    for bad in ([], ["0"], ["-3"], ["201"], ["2.5"], ["abc"]):
        with pytest.raises(I.PlanEvalError) as e:
            I.parse_budgets(bad)
        assert e.value.code == "E_BUDGET_INVALID"
    assert I.parse_budgets(["200"]) == [200]


def test_budget_below_fixed_beacons(tmp_path):
    rows = "".join(f"{i},{i + 1},2,shelf-top,\n" for i in range(1, 9))
    fixed = write(tmp_path, "fixed.csv", "minor,x_m,y_m,mount,notes\n" + rows)
    with pytest.raises(I.PlanEvalError) as e:
        I.load_inputs(MINI_LAYOUT, ["6"], fixed_path=fixed)
    assert e.value.code == "E_BUDGET_BELOW_FIXED"
    assert I.load_inputs(MINI_LAYOUT, ["8"], fixed_path=fixed).fixed.beacons[0].minor == 1


def test_position_outside_layout_names_the_minor(tmp_path):
    base = write(tmp_path, "base.csv", "minor,x_m,y_m,mount,notes\n1,3,2,,\n7,55,2,,\n")
    with pytest.raises(I.PlanEvalError) as e:
        I.load_inputs(MINI_LAYOUT, ["8"], baseline_path=base)
    assert e.value.code == "E_PLAN_OUTSIDE_LAYOUT" and "minor 7" in str(e.value)


def test_planner_and_lab_headers_are_read():
    for name in ("planner-sample.csv", "lab-sample.csv"):
        i = I.load_inputs(MINI_LAYOUT, ["5"], baseline_path=DATA / name)
        assert len(i.baseline.beacons) >= 2 and i.baseline_source == "file"
    with pytest.raises(I.PlanEvalError):
        bad = DATA / "mini-layout.json"
        I.load_inputs(MINI_LAYOUT, ["5"], baseline_path=bad)


def test_input_files_are_not_modified(tmp_path):
    before = (sha(MINI_LAYOUT), sha(DATA / "planner-sample.csv"))
    I.load_inputs(MINI_LAYOUT, ["5"], baseline_path=DATA / "planner-sample.csv")
    assert before == (sha(MINI_LAYOUT), sha(DATA / "planner-sample.csv"))


def test_default_baseline_comes_from_the_planner():
    i = I.load_inputs(DEMO_LAYOUT, ["20"])
    assert i.baseline is None and i.baseline_source == "planner"
    plan, info = planner_baseline(DEMO_LAYOUT)
    assert len(plan.beacons) == info["beaconCount"] > 3 and info["reached"]


def test_too_few_beacons_warns():
    assert I.load_inputs(MINI_LAYOUT, ["2", "5"]).warnings[0].startswith("W_TOO_FEW_BEACONS")
