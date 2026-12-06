"""The whole pipeline with the stub replay binary: budgets, fixed beacons, flags, limits (spec: Several budgets ...)."""
from __future__ import annotations

import json

import pytest

from indooro_sim import cli
from indooro_sim.optimize import cli as OC
from indooro_sim.plan_eval import sweep as W

from .conftest import DATA, MINI_LAYOUT


def run(tmp, *args, stub=None, out="o"):
    a = ["plan-optimize", "--layout", str(MINI_LAYOUT), "--out", str(tmp / out)]
    if stub:
        a += ["--replay-bin", stub]
    else:
        a += ["--no-replay"]
    rc = cli.main(a + [str(x) for x in args])
    return rc, tmp / out


def doc_of(out):
    return json.loads((out / "plan-proposal.json").read_text(encoding="utf-8"))


def test_two_budgets_are_independent_and_tabled(tmp_path, stub_bin):
    rc, both = run(tmp_path, "--budget", 6, 8, "--suite", "quick", "--max-evals", 5, stub=stub_bin, out="both")
    assert rc == 0
    rc, only8 = run(tmp_path, "--budget", 8, "--suite", "quick", "--max-evals", 5, stub=stub_bin, out="only8")
    assert rc == 0
    b8 = next(b for b in doc_of(both)["budgets"] if b["n"] == 8)
    assert b8 == doc_of(only8)["budgets"][0]                              # the plan of budget 6 was not a start for budget 8
    rows = (both / "budget-curve.csv").read_text().splitlines()
    data = [r for r in rows if not r.startswith("#")][1:]
    assert len(data) == 6 and {r.split(",")[0] for r in data} == {"6", "8"}
    assert [r.split(",")[1] for r in data[:3]] == ["proposal", "baseline", "uniform-grid"]


def test_fixed_beacons_stay_and_count_against_the_budget(tmp_path, stub_bin):
    fixed = tmp_path / "fixed.csv"
    fixed.write_text("minor,x_m,y_m,mount,notes\n10,5.5,3.5,wall,\n11,20.5,9.5,wall,\n")
    rc, out = run(tmp_path, "--budget", 6, "--suite", "quick", "--fixed-plan", fixed, "--max-evals", 4, stub=stub_bin)
    assert rc == 0
    pos = doc_of(out)["budgets"][0]["plan"]["positions"]
    assert len(pos) == 6 and [(p["minor"], p["x_m"], p["y_m"]) for p in pos[:2]] == [(10, 5.5, 3.5), (11, 20.5, 9.5)]
    assert [p["minor"] for p in pos[2:]] == [12, 13, 14, 15]
    assert all(p["candidateId"] is None for p in pos[:2]) and all(p["candidateId"] is not None for p in pos[2:])
    rows = (out / "beacons-proposal.csv").read_text().splitlines()[1:]
    assert rows[0].startswith("10,5.50,3.50,wall,Vorschlag (simuliert)")


def test_every_proposed_beacon_is_a_candidate(tmp_path):
    from indooro_sim.optimize import candidates as CA
    rc, out = run(tmp_path, "--budget", 7)
    assert rc == 0
    cs = CA.planner_candidates(MINI_LAYOUT)
    for p in doc_of(out)["budgets"][0]["plan"]["positions"]:
        c = cs.items[p["candidateId"]]
        assert (c.x, c.y, c.mount) == (p["x_m"], p["y_m"], p["mount"])


def test_no_replay_stops_after_stage_one(tmp_path):
    rc, out = run(tmp_path, "--budget", 6)
    d = doc_of(out)
    assert rc == 0 and d["mode"] == "model-only" and d["modeNote"] == "model coverage only; no estimator run"
    b = d["budgets"][0]
    assert b["design"] == {} and b["heldOut"] is None and b["search"]["evals"] == 0
    md = (out / "plan-proposal.md").read_text()
    assert "model coverage only; no estimator run" in md and "aisle-correct" not in md


def test_too_few_beacons_warns_and_stays_in_stage_one(tmp_path, stub_bin):
    rc, out = run(tmp_path, "--budget", 2, "--suite", "quick", stub=stub_bin)
    d = doc_of(out)
    assert rc == 0 and d["warnings"][0].startswith("W_TOO_FEW_BEACONS") and d["budgets"][0]["heldOut"] is None


def test_budget_equal_to_fixed_count_places_nothing(tmp_path):
    fixed = tmp_path / "fixed.csv"
    fixed.write_text("minor,x_m,y_m,mount,notes\n1,5.5,3.5,wall,\n2,20.5,9.5,wall,\n3,10.5,9.5,wall,\n")
    rc, out = run(tmp_path, "--budget", 3, "--fixed-plan", fixed)
    assert rc == 0 and len(doc_of(out)["budgets"][0]["plan"]["positions"]) == 3


def test_held_out_gain_is_reported_beside_the_design_gain(tmp_path, stub_bin):
    rc, out = run(tmp_path, "--budget", 6, "--suite", "quick", "--max-evals", 3, stub=stub_bin)
    b = doc_of(out)["budgets"][0]
    h = b["heldOut"]
    assert set(h["plans"]) >= {"proposal", "baseline", "uniform-grid"} and set(h["differences"]) >= {"baseline", "uniform-grid"}
    assert b["design"]["gainToBaseline"] is not None and h["designGainToUniformGrid"] == b["design"]["gainToUniformGrid"]
    assert set(b["flags"]) == {"overfitSuspected", "strategyConflict", "notDistinguishableFromUniformGrid"}
    assert b["flags"]["notDistinguishableFromUniformGrid"] == (h["differences"]["uniform-grid"]["meanOverStrategies"]["note"] == "not distinguishable")


def test_design_seeds_are_reserved_and_audit_check_is_stored(tmp_path, stub_bin):
    rc, out = run(tmp_path, "--budget", 6, "--suite", "quick", "--max-evals", 2, stub=stub_bin)
    d = doc_of(out)
    checks = {c["id"]: c for c in d["audit"]["checks"]}
    assert checks["design-held-out"]["holds"] and checks["blind-input"]["holds"] and checks["identical-walks"]["holds"] and checks["labels"]["holds"]
    assert all(3001 <= s <= 3999 for s in d["suite"]["seeds"]) and not set(d["suite"]["seeds"]) & set(d["suite"]["heldOut"]["seeds"])
