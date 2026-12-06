"""Objective: common walks, slot streams, caching and failures (spec: Same walks for every plan; Replay failure)."""
from __future__ import annotations

import json

import numpy as np
import pytest

from indooro_sim import generate as gen, spatial
from indooro_sim.optimize import candidates as CA, objective as OB, suite as SU
from indooro_sim.plan_eval import inputs as PI, sweep as W

from .conftest import MINI_LAYOUT


@pytest.fixture(scope="module")
def ctx():
    layout = PI.load_layout(MINI_LAYOUT)
    model = spatial.build(layout.doc)
    return layout, model, CA.planner_candidates(MINI_LAYOUT), SU.load_suite("quick")


def make(ctx, stub_bin, tmp_path, **kw):
    layout, model, cands, suite = ctx
    return OB.Objective(layout, model, suite, ["trilateration"], stub_bin, cands, work=str(tmp_path), **kw)


def test_score_is_a_fraction_with_paired_runs_and_cache(ctx, stub_bin, tmp_path):
    obj = make(ctx, stub_bin, tmp_path)
    s = obj.score_slots([2, 11, 20, 30, 41])
    assert 0.0 <= s.value <= 1.0 and len(s.runs) == len(obj.suite.scenarios) * len(obj.suite.worlds) * len(obj.suite.seeds)
    assert set(s.per_strategy) == {"trilateration"} and obj.evals == 1
    assert obj.score_slots([2, 11, 20, 30, 41]) is s and obj.evals == 1          # cached
    t = obj.score_slots([2, 11, 20, 30, 42])
    assert len(t.runs) == len(s.runs) and obj.evals == 2


def test_same_walks_and_blind_input(ctx, stub_bin, tmp_path):
    obj = make(ctx, stub_bin, tmp_path)
    obj.score_slots([2, 11, 20])
    obj.score_slots([3, 12, 21, 40])
    assert all(len(v) == 1 for v in obj.walks.values()) and len(obj.walks) == len(obj.suite.seeds)
    assert obj.blind["truthLinesPassed"] == 0 and obj.blind["runs"] == 2 * len(obj.suite.seeds)


def test_fixed_beacons_come_first_and_never_move(ctx, stub_bin, tmp_path):
    fixed = [PI.PlanBeacon(1, 5.5, 3.5, "wall"), PI.PlanBeacon(2, 20.5, 9.5, "wall")]
    obj = make(ctx, stub_bin, tmp_path, fixed=fixed)
    pos = obj.positions([2, 11])
    assert pos[:2] == [(5.5, 3.5, "wall"), (20.5, 9.5, "wall")] and len(pos) == 4


def test_a_moved_beacon_keeps_its_slot_and_the_others_their_packets(ctx):
    layout, model, cands, suite = ctx
    world = suite.worlds[0]
    doc = W.build_scenario("coverage-tour", world, model)

    def lines(slots, tmp):
        p = PI.Plan("x", "x", "t", tuple(PI.PlanBeacon(i + 1, cands.items[c].x, cands.items[c].y, "") for i, c in enumerate(slots)), "")
        path = tmp / "p.csv"
        PI.write_normalised_csv(p, path)
        rec = gen.generate(doc, 3001, layout=str(MINI_LAYOUT), plan=str(path)).recording
        return [json.loads(l) for l in rec.splitlines() if '"measurement"' in l]

    import tempfile, pathlib
    with tempfile.TemporaryDirectory() as d:
        a = lines([2, 11, 20, 30], pathlib.Path(d))
        b = lines([2, 11, 21, 30], pathlib.Path(d))                 # slot 3 moved from candidate 20 to 21
    keep = lambda ls, ids: [l for l in ls if l["beacon"] in ids]
    assert keep(a, {"SIM01", "SIM02", "SIM04"}) == keep(b, {"SIM01", "SIM02", "SIM04"}) and keep(a, {"SIM03"}) != keep(b, {"SIM03"})


def test_replay_failure_names_plan_scenario_world_seed(ctx, stub_bin, tmp_path, monkeypatch):
    monkeypatch.setenv("STUB_CRASH_CALLS", "all")
    monkeypatch.setenv("STUB_COUNT", str(tmp_path / "count"))
    obj = make(ctx, stub_bin, tmp_path)
    with pytest.raises(W.SweepFailure) as e:
        obj.score_slots([2, 11, 20])
    msg = str(e.value)
    assert "plan plan-e0001" in msg and "scenario coverage-tour" in msg and "world pessimistic" in msg and "seed 3001" in msg


def test_better_uses_wrong_aisle_then_p90():
    mk = lambda v, w, p: OB.Score(v, np.array([v]), {}, w, p)
    assert OB.better(mk(0.6, 0.3, 5), mk(0.5, 0.1, 1)) and OB.better(mk(0.5, 0.1, 5), mk(0.5, 0.2, 1))
    assert OB.better(mk(0.5, 0.1, 1), mk(0.5, 0.1, 2)) and not OB.better(mk(0.5, 0.1, 1), mk(0.5, 0.1, 1))
