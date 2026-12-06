"""Stage 1 surrogate and start plans (spec: Stage 1 builds a start plan from a model-only surrogate)."""
from __future__ import annotations

import numpy as np
import pytest

from indooro_sim.layout import load_layout
from indooro_sim.optimize import candidates as CA, surrogate as SU
from indooro_sim.plan_eval import coverage as PC

from .conftest import DEMO_LAYOUT, MINI_LAYOUT
from .helpers import cset, room_grid, world


def test_centre_candidate_beats_dead_end_corner():
    grid = room_grid(12, 5)
    cands = cset([(0.0, 0.0, "wall"), (6.0, 2.5, "wall")])
    sur = SU.Surrogate.build(grid, cands, [world("pessimistic")], k=1)
    plans = SU.start_plans(sur, cands, 0, [], 1)
    assert plans["surrogate-greedy"] == [1]                       # the centre candidate (index 1 after sorting by x)
    assert sur.score([sur.col_of_candidate(1)]) > sur.score([sur.col_of_candidate(0)])


def test_hdop_penalty_halves_the_cell_score():
    ok = SU.hdop_ok(np.array([1.0]), np.array([1.0]), np.array([0.0]))
    collinear = SU.hdop_ok(np.array([2.0]), np.array([0.0]), np.array([0.0]))
    assert ok[0] and not collinear[0]

    def one_cell(ux, uy):
        m = SU.WorldMatrix(np.array([[1.0, 1.0]]), np.array([ux]), np.array([uy]))
        return SU.Surrogate([(0, 0)], [m], 2, [("cand", 0), ("cand", 1)], False)
    assert one_cell([1.0, 0.0], [0.0, 1.0]).score([0, 1]) == pytest.approx(1.0)
    assert one_cell([1.0, -1.0], [0.0, 0.0]).score([0, 1]) == pytest.approx(0.5)


def test_hdop_matches_the_planner():
    import math
    p = CA.load_planner()
    pts = [(1.0, 0.0), (0.0, 2.0), (-3.0, 1.0)]
    sxx = syy = sxy = 0.0
    for bx, by in pts:
        ux, uy = p.coverage.unit_vector(0.0, 0.0, bx, by)
        sxx, syy, sxy = sxx + ux * ux, syy + uy * uy, sxy + ux * uy
    h = p.coverage.hdop((0.0, 0.0), pts)
    assert bool(SU.hdop_ok(np.array([sxx]), np.array([syy]), np.array([sxy]), limit=h + 1e-6)[0])
    assert not bool(SU.hdop_ok(np.array([sxx]), np.array([syy]), np.array([sxy]), limit=h - 1e-6)[0]) and math.isfinite(h)


def test_audible_probability_equals_the_plan_evaluation_model_coverage():
    grid = load_layout(MINI_LAYOUT)
    cands = CA.planner_candidates(MINI_LAYOUT)
    w = world("pessimistic")
    sur = SU.Surrogate.build(grid, cands, [w], k=3)
    ids = [3, 11, 20, 30, 41]
    cols = [sur.col_of_candidate(i) for i in ids]
    sums = sur.worlds[0].p[:, cols].sum(axis=1)
    xy = [(cands.items[i].x, cands.items[i].y) for i in ids]
    res = PC.model_coverage(PC.Obstacles(grid, xy), PC.signal_params(w.params, w.device_offset_db), 3)
    assert list(map(tuple, sur.cells)) == [tuple(c) for c in res["cells"]]
    assert np.allclose(sums, res["sums"], atol=1e-9)
    assert sur.share_covered(cols) == pytest.approx(res["share"])


def test_matrix_thinning_flag_and_included_columns():
    grid = load_layout(MINI_LAYOUT)
    cands = CA.planner_candidates(MINI_LAYOUT)
    full = SU.Surrogate.build(grid, cands, [world()], k=3)
    thin = SU.Surrogate.build(grid, cands, [world()], k=3, include=[7], max_matrix_cells=len(full.cells) * 20)
    assert not full.thinned and thin.thinned
    assert len(thin.candidate_cols()) < len(full.candidate_cols()) and thin.col_of_candidate(7) is not None


@pytest.fixture(scope="module")
def mini():
    grid = load_layout(MINI_LAYOUT)
    cands = CA.planner_candidates(MINI_LAYOUT)
    return grid, cands, SU.Surrogate.build(grid, cands, [world("pessimistic")], k=3)


def test_exchange_pass_never_lowers_the_score_and_is_deterministic(mini):
    grid, cands, sur = mini
    start = sur.greedy([], 8)
    after = sur.exchange_pass(start, [])
    assert sur.score(after) >= sur.score(start) - 1e-12
    assert after == sur.exchange_pass(sur.greedy([], 8), [])
    assert len(set(after)) == 8


def test_greedy_adds_fixed_first_and_gain_is_monotone(mini):
    grid, cands, sur = mini
    seq = sur.greedy([sur.col_of_candidate(5)], 6)
    assert seq[0] == sur.col_of_candidate(5) and len(seq) == 6
    scores = [sur.score(seq[:n]) for n in range(1, 7)]
    assert scores == sorted(scores)


def test_baseline_fitted_trims_by_smallest_surrogate_loss(mini):
    grid, cands, sur = mini
    base_ids = list(range(0, 30))                       # a 30-beacon "baseline" snapped onto candidate positions
    xy = [(cands.items[i].x, cands.items[i].y) for i in base_ids]
    plans = SU.start_plans(sur, cands, 0, xy, 20)
    fitted = plans["baseline-fitted"]
    assert len(fitted) == 20 and set(fitted) <= set(base_ids)
    removed = sorted(set(base_ids) - set(fitted))
    assert len(removed) == 10
    # the first removal is the member with the smallest loss
    cols = [sur.col_of_candidate(i) for i in base_ids]
    losses = sur.marginal_loss(cols)
    first = SU.Surrogate.trim(sur, cols, [], 29)
    assert sur.candidate_id(next(c for c in cols if c not in first)) == base_ids[int(np.argmin(losses))]


def test_baseline_fitted_extends_when_smaller_than_the_budget(mini):
    grid, cands, sur = mini
    xy = [(cands.items[i].x, cands.items[i].y) for i in (2, 9, 17)]
    fitted = SU.start_plans(sur, cands, 0, xy, 6)["baseline-fitted"]
    assert len(fitted) == 6 and {2, 9, 17} <= set(fitted)


def test_fixed_beacons_are_columns_and_stay(mini):
    grid, cands, _ = mini
    sur = SU.Surrogate.build(grid, cands, [world()], k=3, fixed_xy=[(13.0, 8.0)])
    plans = SU.start_plans(sur, cands, 1, [], 5)
    assert len(plans["surrogate-greedy"]) == 4 and len(plans["baseline-fitted"]) == 4     # fixed + 4 = budget 5


def test_start_plans_are_deterministic(mini):
    grid, cands, sur = mini
    a = SU.start_plans(sur, cands, 0, [(3.0, 2.0), (9.0, 2.0), (15.0, 2.0)], 8)
    b = SU.start_plans(sur, cands, 0, [(3.0, 2.0), (9.0, 2.0), (15.0, 2.0)], 8)
    assert a == b


def test_uniform_grid_has_exactly_the_budget_count():
    grid = load_layout(DEMO_LAYOUT)
    cands = CA.planner_candidates(DEMO_LAYOUT)
    for n in (1, 8, 20, 35):
        ids = SU.uniform_grid(grid, cands, n)
        assert len(ids) == n == len(set(ids))
    assert len(SU.uniform_grid(grid, cands, 20, fixed_xy=[(5.0, 5.0), (30.0, 40.0)])) == 18
    assert SU.uniform_grid(grid, cands, 2, fixed_xy=[(5.0, 5.0), (30.0, 40.0)]) == []
