"""Aggregation, bootstrap and paired differences (design D6) on small known inputs."""
from __future__ import annotations

import math

import numpy as np

from indooro_sim.bench import stats


def run(seed, errors=(), **metrics):
    m = {k: None for k in stats.SCALARS}
    m.update(metrics)
    return {"seed": seed, "metrics": m, "errors": list(errors)}


def test_cell_summary_known_values():
    runs = [run(s, wrongAisle=v) for s, v in zip(range(1, 6), (0.1, 0.2, 0.3, 0.4, 0.5))]
    s = stats.cell_summary(runs, 7, "k", resamples=200)["wrongAisle"]
    assert s["value"] == 0.3 and s["min"] == 0.1 and s["max"] == 0.5 and s["n"] == 5
    assert math.isclose(s["sd"], np.std([0.1, 0.2, 0.3, 0.4, 0.5], ddof=1), abs_tol=1e-6)
    assert 0.1 <= s["ci95"][0] <= 0.3 <= s["ci95"][1] <= 0.5


def test_interval_is_reproducible_and_depends_on_the_seed():
    runs = [run(s, failureRate=0.01 * s) for s in range(1, 11)]
    a = stats.cell_summary(runs, 7, "k", resamples=300)
    b = stats.cell_summary(runs, 7, "k", resamples=300)
    c = stats.cell_summary(runs, 8, "k", resamples=300)
    assert a == b
    assert a["failureRate"]["ci95"] != c["failureRate"]["ci95"]


def test_none_values_are_dropped_and_all_none_stays_null():
    runs = [run(1, standingJitter=None), run(2, standingJitter=0.2), run(3, standingJitter=0.4)]
    s = stats.cell_summary(runs, 1, "k", resamples=100)
    assert s["standingJitter"]["n"] == 2 and math.isclose(s["standingJitter"]["value"], 0.3)
    assert stats.cell_summary([run(1)], 1, "k", resamples=100)["standingJitter"]["value"] is None


def test_aggregate_weights_cells_equally():
    big = [run(s, aisleCorrect=1.0) for s in range(1, 11)]
    small = [run(1, aisleCorrect=0.0)]
    agg = stats.aggregate([big, small], 1, "g", resamples=100)
    assert agg["metrics"]["aisleCorrect"]["value"] == 0.5          # not 10/11
    assert agg["cells"] == 2 and agg["runs"] == 11 and agg["exploratory"] is True


def test_exploratory_flag_below_ten_seeds():
    nine = [run(s, failureRate=0.1) for s in range(1, 10)]
    ten = [run(s, failureRate=0.1) for s in range(1, 11)]
    assert stats.aggregate([nine], 1, "g", resamples=50)["exploratory"] is True
    assert stats.aggregate([ten], 1, "g", resamples=50)["exploratory"] is False


def test_percentiles_are_pooled_over_runs_not_averaged():
    a = run(1, errors=[1.0] * 9 + [100.0], p90=91.0)      # run P90 = 91
    b = run(2, errors=[1.0] * 10, p90=1.0)
    agg = stats.aggregate([[a, b]], 1, "g", resamples=100)["metrics"]["p90"]
    pooled = float(np.percentile([1.0] * 9 + [100.0] + [1.0] * 10, 90))
    assert math.isclose(agg["value"], pooled, abs_tol=1e-6)
    assert agg["value"] != 46.0                           # the mean of run percentiles would be 46


def test_pooled_interval_resamples_whole_runs():
    runs = [run(s, errors=[float(s)] * 5) for s in range(1, 11)]
    p50 = stats.cell_summary(runs, 3, "k", resamples=300)["p50"]
    assert p50["value"] == 5.5 and 1.0 <= p50["ci95"][0] <= p50["ci95"][1] <= 10.0


def test_paired_difference_mean_of_per_run_differences():
    a = {"c": [run(s, wrongAisle=0.10 + 0.01 * s) for s in range(1, 11)]}
    b = {"c": [run(s, wrongAisle=0.15 + 0.01 * s) for s in range(1, 11)]}
    d = stats.paired_difference(a, b, "wrongAisle", 1, "pair", resamples=200)
    assert math.isclose(d["value"], 0.05, abs_tol=1e-6)
    assert d["ci95"][0] == d["ci95"][1] == 0.05              # identical differences: no spread
    assert d["n"] == 10


def test_paired_difference_matches_by_seed():
    a = {"c": [run(1, failureRate=0.0), run(2, failureRate=1.0)]}
    b = {"c": [run(2, failureRate=1.0), run(3, failureRate=0.5)]}      # only seed 2 is shared
    d = stats.paired_difference(a, b, "failureRate", 1, "pair", resamples=50)
    assert d["value"] == 0.0 and d["n"] == 1


def test_paired_percentile_difference_recomputes_pooled_percentiles():
    a = {"c": [run(s, errors=[1.0, 2.0, 3.0]) for s in range(1, 6)]}
    b = {"c": [run(s, errors=[2.0, 3.0, 4.0]) for s in range(1, 6)]}
    d = stats.paired_difference(a, b, "p50", 1, "pair", resamples=100)
    assert math.isclose(d["value"], 1.0, abs_tol=1e-6)
    assert d["ci95"][0] <= 1.0 <= d["ci95"][1]
