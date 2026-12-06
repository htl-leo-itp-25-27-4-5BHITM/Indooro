"""Plan inputs (spec: Plans are read from planner CSV, Lab export or layout beacon elements and validated)."""
from __future__ import annotations

import hashlib
import json
from pathlib import Path

import pytest

from indooro_sim.plan_eval import inputs as I

DATA = Path(__file__).resolve().parent / "data"
DEMO = Path(__file__).resolve().parents[4] / "backend/indooro_server/src/main/resources/default-layout.json"


def _write(tmp_path, name, text):
    p = tmp_path / name
    p.write_text(text, encoding="utf-8")
    return p


def test_planner_csv_is_read():
    plan = I.load_plan(DATA / "planner-sample.csv")
    assert plan.id == "planner-sample" and plan.kind == "planner-csv"
    assert [(b.minor, b.x, b.y, b.mount) for b in plan.beacons] == [
        (1, 2.5, 1.5, "wall"), (2, 12.5, 3.0, "shelf-top"), (3, 19.0, 9.5, "checkout-top")]
    assert plan.beacons[1].notes == 'Obst "Kuehlung"'
    assert plan.sha256 == hashlib.sha256((DATA / "planner-sample.csv").read_bytes()).hexdigest()


def test_lab_export_header_is_accepted(tmp_path):
    p = _write(tmp_path, "lab.csv", "minor,x_le,y_le,mount,notes\n7,3.0,4.0,shelf-top,\n8,5.5,6.5,wall,x\n")
    plan = I.load_plan(p)
    assert plan.kind == "lab-csv" and [(b.minor, b.x, b.y) for b in plan.beacons] == [(7, 3.0, 4.0), (8, 5.5, 6.5)]


def test_layout_with_beacon_elements(tmp_path):
    doc = {"gridSize": {"width": 20, "height": 20}, "elements": [
        {"type": "wall", "x": 0, "y": 0, "width": 1, "height": 1},
        {"type": "beacon", "beaconMinor": 9, "x": 2.0, "y": 3.0},
        {"type": "beacon", "x": 4.0, "y": 5.0}]}
    p = _write(tmp_path, "withbeacons.json", json.dumps(doc))
    plan = I.load_plan_layout(p)
    # a beacon element without beaconMinor takes its 1-based order among the beacon elements
    assert plan.kind == "layout" and [(b.minor, b.x, b.y) for b in plan.beacons] == [(9, 2.0, 3.0), (2, 4.0, 5.0)]


def test_beacon_outside_the_layout():
    layout = I.load_layout(DEMO)
    plan = I.Plan("p", "x", "planner-csv", (I.PlanBeacon(1, 5.0, 5.0, "", ""), I.PlanBeacon(2, 55.0, 5.0, "", "")), "0" * 64)
    with pytest.raises(I.PlanEvalError) as e:
        I.validate_plan(plan, layout)
    assert e.value.code == "E_PLAN_OUTSIDE_LAYOUT" and "2" in str(e.value)


def test_duplicate_minor(tmp_path):
    p = _write(tmp_path, "dup.csv", "minor,x_m,y_m,mount,notes\n1,1,1,,\n1,2,2,,\n")
    with pytest.raises(I.PlanEvalError) as e:
        I.validate_plan(I.load_plan(p), I.load_layout(DEMO))
    assert e.value.code == "E_PLAN_DUPLICATE_ID"


def test_duplicate_plan_ids(tmp_path):
    a = _write(tmp_path, "a.csv", "minor,x_m,y_m,mount,notes\n1,1,1,,\n")
    sub = tmp_path / "sub"
    sub.mkdir()
    c = _write(sub, "a.csv", "minor,x_m,y_m,mount,notes\n1,2,2,,\n")
    with pytest.raises(I.PlanEvalError) as e:
        I.load_plans([a, c], [], [])
    assert e.value.code == "E_PLAN_DUPLICATE_PLAN_ID"
    plans = I.load_plans([a, c], [], ["first", "second"])
    assert [p.id for p in plans] == ["first", "second"]


def test_unreadable_files(tmp_path):
    with pytest.raises(I.PlanEvalError) as e:
        I.load_plan(tmp_path / "missing.csv")
    assert e.value.code == "E_PLAN_UNREADABLE"
    with pytest.raises(I.PlanEvalError) as e:
        I.load_layout(tmp_path / "missing.json")
    assert e.value.code == "E_LAYOUT_UNREADABLE"
    bad = _write(tmp_path, "bad.csv", "a,b,c\n1,2,3\n")
    with pytest.raises(I.PlanEvalError) as e:
        I.load_plan(bad)
    assert e.value.code == "E_PLAN_HEADER"


def test_positions_on_shelves_are_accepted():
    layout = I.load_layout(DEMO)
    shelf = next(e for e in layout.doc["elements"] if e["type"] == "shelf")
    plan = I.Plan("p", "x", "planner-csv", tuple(I.PlanBeacon(i, shelf["x"] + 0.5, shelf["y"] + 0.5, "shelf-top", "") for i in (1, 2, 3)), "0" * 64)
    assert I.validate_plan(plan, layout) == []


def test_fewer_than_three_beacons_warns():
    layout = I.load_layout(DEMO)
    plan = I.Plan("p", "x", "planner-csv", (I.PlanBeacon(1, 5.0, 5.0, "", ""),), "0" * 64)
    assert I.validate_plan(plan, layout) == ["W_TOO_FEW_BEACONS"]


def test_files_are_not_modified(tmp_path):
    before = {p: hashlib.sha256(p.read_bytes()).hexdigest() for p in (DEMO, DATA / "planner-sample.csv")}
    layout = I.load_layout(DEMO)
    plan = I.load_plan(DATA / "planner-sample.csv")
    I.validate_plan(plan, layout)
    assert before == {p: hashlib.sha256(p.read_bytes()).hexdigest() for p in before}
    assert layout.sha256 == before[DEMO]


def test_normalised_csv_roundtrip(tmp_path):
    plan = I.load_plan(DATA / "planner-sample.csv")
    out = tmp_path / "n.csv"
    I.write_normalised_csv(plan, out)
    assert out.read_text().splitlines()[0] == "minor,x_m,y_m,mount,notes"
    again = I.load_plan(out)
    assert [(b.minor, b.x, b.y) for b in again.beacons] == [(b.minor, b.x, b.y) for b in plan.beacons]
