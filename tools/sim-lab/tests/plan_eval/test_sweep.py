"""Suites, the generated coverage tour, the sweep runner and the aggregation (tasks 2.1 to 2.4)."""
from __future__ import annotations

import json
from pathlib import Path

import numpy as np
import pytest

from indooro_sim import scenario as sc
from indooro_sim import spatial
from indooro_sim import generate as gen
from indooro_sim.layout import grid_from_layout
from indooro_sim.plan_eval import inputs as I, suite as S, sweep as W

from .conftest import MINI_LAYOUT, PLAN_A, PLAN_B

DEMO = sc.BUILTIN_LAYOUTS["demo-supermarket"]


def _model(path=MINI_LAYOUT):
    return spatial.build(json.loads(Path(path).read_text(encoding="utf-8")))


# ---- 2.1 suites

def test_default_and_quick_suites_follow_the_spec():
    d, q = S.load_suite("default"), S.load_suite("quick")
    assert d.scenarios == ("coverage-tour", "aisle-change", "pause")
    assert [w.id for w in d.worlds] == ["nominal", "pessimistic", "optimistic", "device-low"]
    assert d.seeds == (1, 2, 3, 4, 5) and d.loo["looMaxBeacons"] == 40 and d.loo["criticalDropPp"] == 5.0
    assert d.hotspot == {"wrongAisleShare": 0.25, "minSamples": 10}
    assert q.scenarios == ("coverage-tour",) and [w.id for w in q.worlds] == ["nominal", "pessimistic"] and q.seeds == (1, 2)
    assert d.sha256 != q.sha256 and len(d.sha256) == 64


def test_device_low_world_is_nominal_with_a_weaker_receiver():
    d = S.load_suite("default")
    nominal, low = d.world("nominal"), d.world("device-low")
    assert low.params == nominal.params and low.device_offset_db == -8.0 and nominal.device_offset_db == 0.0


def test_generated_scenarios_validate_against_the_scenario_schema():
    d = S.load_suite("default")
    model = _model()
    for scen in d.scenarios:
        for w in d.worlds:
            doc = W.build_scenario(scen, w, model)
            assert sc.validate_scenario(doc) == []
    doc = W.build_scenario("coverage-tour", d.world("device-low"), model, dead_beacon_ids=["SIM03"])
    assert doc["device"]["offsetDb"] == -8.0 and doc["events"] == [{"kind": "beacon_dead", "beacon": "SIM03", "fromS": 0}]
    assert sc.validate_scenario(doc) == []


def test_unknown_suite_and_scenario_exit_2(tmp_path):
    with pytest.raises(I.PlanEvalError):
        S.load_suite(str(tmp_path / "nope.json"))
    bad = json.loads((Path(S.PLAN_EVAL_ROOT) / "suites/quick.json").read_text())
    bad["scenarios"] = ["no-such-scenario"]
    p = tmp_path / "s.json"
    p.write_text(json.dumps(bad))
    with pytest.raises(I.PlanEvalError):
        S.load_suite(str(p))


# ---- 2.2 coverage tour

def test_tour_visits_every_aisle_on_walkable_cells_and_is_deterministic():
    model = _model()
    wp1, order1, skipped = W.tour_waypoints(model)
    wp2, order2, _ = W.tour_waypoints(model)
    assert (wp1, order1) == (wp2, order2) and skipped == []
    assert sorted(order1) == sorted(a["id"] for a in model.model["aisles"])
    d = S.load_suite("quick")
    scenario = W.build_scenario("coverage-tour", d.world("nominal"), model)
    grid = grid_from_layout(json.loads(MINI_LAYOUT.read_text()), "mini")
    resolved = sc.resolve(scenario, str(MINI_LAYOUT), str(PLAN_A))
    walk = gen.build_walk(resolved, 1)
    times = np.arange(0.0, walk.duration, 1.0)
    xy, _ = walk.pose_many(times)
    assert all(grid.walkable((int(x), int(y))) for x, y in xy)
    visited = {grid.aisle_id_at(float(x), float(y)) for x, y in xy} - {None}
    assert visited == {a["id"] for a in model.model["aisles"]}


def test_tour_on_the_demo_layout_skips_only_unconnected_aisles():
    wp, order, skipped = W.tour_waypoints(_model(DEMO))
    assert len(order) + len(skipped) == len(_model(DEMO).model["aisles"]) and len(order) >= 30


# ---- 2.3 sweep runner with the stub binary

def _tasks(tmp_path, stub, plans=("a", "b"), suite="quick", strategies=("trilateration",)):
    su = S.load_suite(suite)
    csvs = {"a": str(PLAN_A), "b": str(PLAN_B)}
    model = _model()
    work = tmp_path / "work"
    work.mkdir(exist_ok=True)
    return su, W.build_tasks(str(MINI_LAYOUT), {p: csvs[p] for p in plans}, {}, model, su, strategies, stub, str(work), W.metric_cfg())


def test_same_walks_for_all_plans_and_blind_input(tmp_path, stub_bin, monkeypatch):
    log = tmp_path / "stub.log"
    monkeypatch.setenv("STUB_LOG", str(log))
    su, tasks = _tasks(tmp_path, stub_bin)
    assert len(tasks) == 2 * 1 * 2 * 2
    results = W.run_tasks(tasks, jobs=1)
    by = {}
    for r in results:
        k = r["key"]
        by.setdefault((k.scenario, k.world, k.seed), {})[k.plan] = r["truthSha256"]
    assert by and all(len(v) == 2 and len(set(v.values())) == 1 for v in by.values())
    calls = [json.loads(l) for l in log.read_text().splitlines()]
    assert len(calls) == len(tasks) and all("truth" not in c["lineTypes"] for c in calls)
    assert all(r["truthLinesPassed"] == 0 and r["truthLinesRemoved"] > 0 for r in results)


def test_results_are_sorted_and_jobs_do_not_change_them(tmp_path, stub_bin):
    su, tasks = _tasks(tmp_path, stub_bin)
    a = W.run_tasks(tasks, jobs=1)
    b = W.run_tasks(tasks, jobs=2)
    strip = lambda rs: [(r["key"], r["strategies"], r["truthSha256"]) for r in rs]
    assert strip(a) == strip(b)


def test_replay_failure_names_plan_scenario_world_seed(tmp_path, stub_bin, monkeypatch):
    monkeypatch.setenv("STUB_CRASH_CALLS", "all")
    monkeypatch.setenv("STUB_COUNT", str(tmp_path / "count"))
    su, tasks = _tasks(tmp_path, stub_bin, plans=("a",))
    with pytest.raises(W.SweepFailure) as e:
        W.run_tasks(tasks[:1], jobs=1)
    assert "plan a, scenario coverage-tour, world nominal, seed 1" in str(e.value)


# ---- 2.4 aggregation

def _fake(plan, scenario, world, seed, value, wrong=0.0):
    return {"key": W.RunKey(plan, scenario, world, seed),
            "strategies": {"trilateration": {"metrics": {"aisleCorrect": value, "wrongAisle": wrong, "aisleUndecided": 0.0,
                                                          "aisleFailed": 0.0, "failureRate": 0.0, "p90": 3.0}, "cells": []}}}


def test_worst_world_is_the_headline_not_nominal():
    su = S.load_suite("default")
    means = {"nominal": 0.82, "pessimistic": 0.64, "optimistic": 0.88, "device-low": 0.70}
    runs = [_fake("p", "coverage-tour", w, s, v, wrong=1 - v) for w, v in means.items() for s in (1, 2)]
    out = W.summarise(runs, su, "trilateration")
    assert out["headline"]["world"] == "pessimistic" and out["headline"]["aisleCorrect"] == pytest.approx(0.64)
    assert out["headline"]["wrongAisle"] == pytest.approx(0.36) and out["nominal"]["aisleCorrect"] == pytest.approx(0.82)
    assert [p["world"] for p in out["perWorld"]] == list(means)


def test_bootstrap_headline_is_deterministic_and_brackets_the_value():
    su = S.load_suite("quick")
    runs = [_fake("p", "coverage-tour", w, s, v + 0.01 * s) for w, v in (("nominal", 0.8), ("pessimistic", 0.6)) for s in range(1, 9)]
    runs = [dict(r, key=W.RunKey("p", "coverage-tour", r["key"].world, r["key"].seed)) for r in runs]
    mat, _ = W.run_matrix(runs, su, "trilateration")
    a = W.bootstrap_headline([mat], 7, "k", 500)[0]
    b = W.bootstrap_headline([mat], 7, "k", 500)[0]
    assert (a == b).all()
    lo, hi = W.interval(a)
    assert lo <= 0.645 <= hi and 0.6 < lo
