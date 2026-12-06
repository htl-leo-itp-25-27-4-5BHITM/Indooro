"""Overfit arithmetic, "not distinguishable" marking, paired differences on stub results."""
from __future__ import annotations

import numpy as np
import pytest

from indooro_sim import spatial
from indooro_sim.optimize import candidates as CA, heldout as H
from indooro_sim.plan_eval import inputs as PI, suite as PS

from .conftest import MINI_LAYOUT


def test_overfit_flag_arithmetic():
    assert H.overfit_suspected(0.04, 0.01, 0.5)                    # design gain 4.0 points, held-out gain 1.0 point: 1.0 < 2.0
    assert not H.overfit_suspected(0.04, 0.02, 0.5)                # exactly the fraction: not below it
    assert not H.overfit_suspected(0.04, 0.03, 0.5)
    assert not H.overfit_suspected(0.0, -0.01, 0.5) and not H.overfit_suspected(-0.02, -0.05, 0.5)
    assert not H.overfit_suspected(None, 0.01, 0.5) and not H.overfit_suspected(0.04, None, 0.5)
    assert H.overfit_suspected(0.04, -0.01, 0.5)


def test_difference_note():
    assert H.difference_note([-0.01, 0.02]) == "not distinguishable"
    assert H.difference_note([0.0, 0.02]) == "not distinguishable"
    assert H.difference_note([0.01, 0.03]) == "above reference" and H.difference_note([-0.03, -0.01]) == "below reference"
    assert H.difference_note([None, None]) == "no comparison possible"


def test_strategy_conflict():
    assert H.strategy_conflict({"a": 0.60, "b": 0.48}, {"a": 0.55, "b": 0.50}, 1.0)          # a +5, b -2 points
    assert not H.strategy_conflict({"a": 0.60, "b": 0.495}, {"a": 0.55, "b": 0.50}, 1.0)     # b -0.5 points
    assert not H.strategy_conflict({"a": 0.50, "b": 0.48}, {"a": 0.55, "b": 0.50}, 1.0)      # nobody improves


def test_headline_table_pairs_and_not_distinguishable():
    rng = np.random.default_rng(1)
    base = rng.uniform(0.4, 0.6, size=(2, 8))
    mats = {"proposal": base + 0.10, "baseline": base, "noise": base + rng.normal(0, 0.1, size=(2, 8))}
    t = H.headline_table(mats, ["nominal", "pessimistic"], 7, "k", 200, [("proposal", "baseline"), ("noise", "baseline")])
    d = {x["plan"]: x for x in t["differences"]}
    assert d["proposal"]["gain"] == pytest.approx(0.10, abs=1e-5) and d["proposal"]["note"] == "above reference"
    assert t["plans"]["proposal"]["worstWorld"] in ("nominal", "pessimistic")
    again = H.headline_table(mats, ["nominal", "pessimistic"], 7, "k", 200, [("proposal", "baseline")])
    assert again["plans"] == {k: v for k, v in t["plans"].items()} and again["differences"][0] == d["proposal"]
    flat = {"a": base, "b": base.copy()}
    assert H.headline_table(flat, ["w1", "w2"], 7, "k", 100, [("a", "b")])["differences"][0]["note"] == "not distinguishable"


def test_evaluate_with_the_stub_binary(stub_bin, tmp_path):
    layout = PI.load_layout(MINI_LAYOUT)
    model = spatial.build(layout.doc)
    cands = CA.planner_candidates(MINI_LAYOUT)
    suite = PS.load_suite("quick")
    pos = lambda ids: [(cands.items[i].x, cands.items[i].y, cands.items[i].mount) for i in ids]
    plans = {"proposal": pos([2, 11, 20, 30, 41]), "baseline": pos([3, 12, 21, 31, 40]), "uniform-grid": pos([5, 15, 25, 35, 45])}
    pairs = [("proposal", "baseline"), ("proposal", "uniform-grid")]
    out = H.evaluate(plans, layout, model, suite, ["trilateration"], stub_bin, tmp_path, 1, pairs, 1, "k")
    assert set(out["tables"]) == {H.MEAN, "trilateration"} and out["blind"]["truthLinesPassed"] == 0
    assert out["runs"] == 3 * len(suite.worlds) * len(suite.seeds) and len(out["tables"][H.MEAN]["differences"]) == 2
    again = H.evaluate(plans, layout, model, suite, ["trilateration"], stub_bin, tmp_path / "b", 1, pairs, 1, "k")
    assert again["tables"] == out["tables"]
