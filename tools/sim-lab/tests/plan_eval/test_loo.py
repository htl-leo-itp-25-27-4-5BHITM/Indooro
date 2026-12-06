"""Leave-one-beacon-out robustness (spec: Robustness is measured by leave-one-beacon-out ...)."""
from __future__ import annotations

import json
from pathlib import Path

import pytest

from indooro_sim import generate as gen
from indooro_sim import spatial
from indooro_sim.plan_eval import inputs as I, loo as L, suite as S, sweep as W

from .conftest import MINI_LAYOUT, PLAN_A


def _run(minor, world, seed, value, plan="p"):
    return {"key": W.RunKey(plan, "coverage-tour", world, seed, minor),
            "strategies": {"trilateration": {"metrics": {"aisleCorrect": value}, "cells": []}}}


def _intact(world, seed, value):
    return _run(None, world, seed, value)


def test_critical_beacon_arithmetic():
    su = S.load_suite("default")
    intact = [_intact(w, s, 0.7) for w in su.loo["worlds"] for s in su.loo["seeds"]]
    loo = []
    for minor in range(1, 6):
        for w in su.loo["worlds"]:
            for s in su.loo["seeds"]:
                loo.append(_run(minor, w, s, 0.7 - (0.08 if minor == 3 else 0.01)))
    out = L.summarise(loo, intact, su, "trilateration", list(range(1, 6)), 5, False)
    assert out["worstBeacon"] == 3 and out["criticalBeacons"] == [3]
    assert out["minAisleCorrect"] == pytest.approx(0.62) and out["intactAisleCorrect"] == pytest.approx(0.7)
    d = {r["minor"]: r["deltaAisleCorrect"] for r in out["beacons"]}
    assert d[3] == pytest.approx(-0.08) and d[1] == pytest.approx(-0.01) and out["sampled"] is False


def test_threshold_is_inclusive_and_provisional_value_is_5pp():
    su = S.load_suite("default")
    assert su.loo["criticalDropPp"] == 5.0
    intact = [_intact("nominal", 1, 0.8)]
    out = L.summarise([_run(1, "nominal", 1, 0.75), _run(2, "nominal", 1, 0.7501)], intact, su, "trilateration", [1, 2], 2, False)
    assert out["criticalBeacons"] == [1]


def test_sampling_is_deterministic_and_flagged():
    minors = list(range(1, 61))
    sel, sampled = L.select_beacons(minors, 40)
    assert sampled and len(sel) <= 40 and sel == L.select_beacons(minors, 40)[0] and sel == sorted(sel)
    assert L.select_beacons(minors[:40], 40) == (minors[:40], False)
    assert L.select_beacons(list(reversed(minors)), 40)[0] == sel


def test_dead_but_declared_recording():
    su = S.load_suite("quick")
    model = spatial.build(json.loads(MINI_LAYOUT.read_text()))
    plan = I.load_plan(PLAN_A)
    task = L.build_tasks(plan, str(PLAN_A), str(MINI_LAYOUT), model, su, ("trilateration",), "x", "w", {})[0][0]
    assert task.key.dead == 1 and task.scenario["events"] == [{"kind": "beacon_dead", "beacon": "SIM01", "fromS": 0}]
    g = gen.generate(task.scenario, 1, layout=str(MINI_LAYOUT), plan=str(PLAN_A))
    assert "SIM01" not in W.heard_ids(g.recording) and len(W.heard_ids(g.recording)) >= 3
    layout = json.loads(g.layout)
    declared = [e.get("beaconId") for e in layout.get("layout", layout)["elements"] if e.get("type") == "beacon"]
    assert "SIM01" in declared and len(declared) == 8


def test_build_tasks_counts_and_ids():
    su = S.load_suite("default")
    model = spatial.build(json.loads(MINI_LAYOUT.read_text()))
    plan = I.load_plan(PLAN_A)
    tasks, selected, sampled = L.build_tasks(plan, str(PLAN_A), str(MINI_LAYOUT), model, su, ("trilateration",), "x", "w", {})
    assert len(tasks) == 8 * 2 * 3 and not sampled and selected == list(range(1, 9))
    assert {t.key.dead for t in tasks} == set(range(1, 9))
