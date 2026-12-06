import numpy as np

from indooro_sim.bench import stats as S


def g(key="k"):
    return S.rng_for(42, key)


def test_cell_summary_known_values():
    s = S.summarize_cell([1.0, 2.0, 3.0, 4.0], g())
    assert s["value"] == 2.5 and s["n"] == 4 and s["min"] == 1.0 and s["max"] == 4.0
    assert abs(s["sd"] - 1.290994) < 1e-6
    assert s["ci95"][0] <= 2.5 <= s["ci95"][1]


def test_nulls_skipped_and_all_null():
    assert S.summarize_cell([None, 2.0], g())["n"] == 1
    assert S.summarize_cell([None], g())["value"] is None


def test_reproducible_intervals_and_key_dependence():
    a = S.summarize_cell(list(range(12)), g("x"))
    assert a == S.summarize_cell(list(range(12)), g("x"))
    assert a["ci95"] != S.summarize_cell(list(range(12)), g("y"))["ci95"]


def test_exploratory_flag():
    assert S.exploratory(9) and not S.exploratory(10)


def test_equal_weight_across_cells():
    r = S.aggregate_equal_weight([[0.0] * 10, [1.0]], g())
    assert r["value"] == 0.5 and r["nCells"] == 2


def test_pooled_percentile_pools_epochs_not_run_percentiles():
    runs = [np.array([1.0] * 9 + [10.0]), np.array([1.0] * 10)]
    r = S.pooled_percentile([runs], 95, g())
    assert abs(r["value"] - float(np.percentile(np.concatenate(runs), 95))) < 1e-6
    assert r["nRuns"] == 2 and r["nEpochs"] == 20


def test_paired_difference_uses_matching_recordings():
    a = [[2.0, 3.0, 4.0]]
    b = [[1.0, 1.0, 1.0]]
    r = S.paired_difference(a, b, g())
    assert r["value"] == 2.0
    assert r["ci95"][0] >= 1.0


def test_paired_percentile_difference_identical_is_zero():
    runs = [[np.array([1.0, 2.0, 3.0]), np.array([2.0, 5.0])]]
    r = S.paired_percentile_difference(runs, runs, 90, g())
    assert r["value"] == 0.0 and r["ci95"] == [0.0, 0.0]
