"""Local search logic with a deterministic stub objective (spec: Stage 2 searches ...)."""
from __future__ import annotations

import numpy as np
import pytest

from indooro_sim.optimize import search as SE
from indooro_sim.optimize.candidates import Candidate, CandidateSet, _hash

N_RUNS = 6


def make_cands(n=12):
    items = tuple(Candidate(i, float(i), 0.0, "wall" if i % 3 else "shelf-top") for i in range(n))
    return CandidateSet("t", items, _hash(items))


def score_of(v, noise=None):
    runs = np.full(N_RUNS, v) if noise is None else v + np.asarray(noise)
    return SE.Score(float(runs.mean()), runs, {"s": float(runs.mean())})


def run(table, start, cfg=None, evaluate=None, cands=None, calls=None):
    """`table(slots)` gives the stub value; the order function is the identity."""
    cands = cands or make_cands()
    cfg = cfg or SE.SearchConfig()

    def ev(slots):
        if calls is not None:
            calls.append(tuple(slots))
        return score_of(table(slots)) if evaluate is None else evaluate(slots)
    return SE.local_search(start, ev(start), ev, cands, lambda s: range(len(s)), cfg)


def test_move_below_minimum_gain_is_rejected_and_traced():
    def table(s):
        return 0.5 + (0.002 if s == [1] else 0.0)
    r = run(table, [0], SE.SearchConfig(min_gain_pp=0.5, neighbours=2))
    assert r.slots == [0] and r.converged and r.accepted == 0
    moved = [t for t in r.trace if t.to_id == 1]
    assert moved and not moved[0].accepted and moved[0].reason == "below-min-gain" and moved[0].gain_pp == pytest.approx(0.2)


def test_move_above_minimum_gain_is_accepted():
    def table(s):
        return 0.5 + (0.01 if s == [1] else 0.0)
    r = run(table, [0], SE.SearchConfig(min_gain_pp=0.5, neighbours=2))
    assert r.slots == [1] and r.accepted == 1 and r.trace[0].accepted and r.score.value == pytest.approx(0.51)


def test_interval_must_exclude_zero():
    base = np.zeros(N_RUNS)
    noisy = np.array([0.08, -0.07, 0.09, -0.06, 0.08, -0.05])          # mean +0.012 but the interval contains 0

    def ev(slots):
        return score_of(0.5, noisy if slots == [1] else base)
    r = run(None, [0], SE.SearchConfig(min_gain_pp=0.5, neighbours=1), evaluate=ev)
    assert r.slots == [0] and any(t.reason == "interval-contains-0" for t in r.trace)
    assert [t for t in r.trace if t.to_id == 1][0].ci_low_pp < 0


def test_stop_at_max_evals_with_incomplete_result():
    calls = []
    # every move away from the start looks better: the search never converges
    r = run(lambda s: 0.1 + 0.02 * sum(s), [0], SE.SearchConfig(max_evals=10, neighbours=3), calls=calls)
    assert r.evals == 10 and not r.complete and not r.converged and r.stop == "max-evals"
    assert len(calls) == 11 and len(r.trace) == 10          # 1 start plan + 10 trials


def test_convergence_returns_the_start_plan():
    r = run(lambda s: 0.5, [3, 7], SE.SearchConfig(neighbours=2))
    assert r.converged and r.complete and r.slots == [3, 7] and r.accepted == 0 and r.passes == 1


def test_time_limit_stops_with_incomplete_result():
    ticks = iter([0.0] + [1000.0] * 50)
    cfg = SE.SearchConfig(time_limit_min=1.0)
    r = SE.local_search([0], score_of(0.5), lambda s: score_of(0.6), make_cands(), lambda s: range(len(s)), cfg, clock=lambda: next(ticks))
    assert r.stop == "time-limit" and not r.complete and r.evals == 0


def test_first_improvement_and_candidate_index_tie_break():
    cands = make_cands()
    # candidates 1 and 2 are equally good and equally far from slot 0 at candidate... nearest first, ties by lower id
    ids = SE.neighbour_ids(cands, 5, [5], 2)
    assert ids[:2] == [4, 6]
    r = run(lambda s: 0.5 + (0.02 if s[0] in (4, 6) else 0.0), [5], SE.SearchConfig(neighbours=2))
    assert r.slots == [4]                                              # first improving trial in neighbour order


def test_neighbours_include_nearest_unused_of_other_mounts_within_6m():
    cands = make_cands()
    ids = SE.neighbour_ids(cands, 5, [5], 1)           # candidate 5 is a "wall" mount; shelf-top candidates are 0, 3, 6, 9
    assert ids == [4, 6]                               # nearest unused (4), then the nearest shelf-top (6)
    assert SE.neighbour_ids(cands, 5, [5], 2) == [4, 6]    # already included: no duplicate
    assert 9 not in SE.neighbour_ids(cands, 5, [5], 1)


def test_used_candidates_are_never_targets():
    ids = SE.neighbour_ids(make_cands(), 5, [5, 4, 6], 3)
    assert not {4, 5, 6} & set(ids)


def test_identical_trace_on_rerun():
    def table(s):
        return 0.4 + 0.01 * (sum(s) % 5) + 0.004 * s[0]
    a = run(table, [2, 9], SE.SearchConfig(neighbours=3, max_evals=40))
    b = run(table, [2, 9], SE.SearchConfig(neighbours=3, max_evals=40))
    assert a.trace == b.trace and a.slots == b.slots


def test_restart_pass_after_accept_and_pass_counter():
    def table(s):
        return 0.5 + 0.02 * (s[0] == 1) + 0.02 * (s[0] == 2)
    r = run(table, [0], SE.SearchConfig(neighbours=2, min_gain_pp=0.5))
    assert r.slots[0] in (1, 2) and r.passes >= 2 and r.converged
