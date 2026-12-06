import math

import pytest

from indooro_sim.bench.metrics import compute_run_metrics
from .vectors import aisles_of, config_of, load_all, ticks_of

VECTORS = load_all()


def _close(actual, expected, path):
    if expected is None:
        assert actual is None, path
    elif isinstance(expected, bool) or isinstance(expected, str):
        assert actual == expected, path
    elif isinstance(expected, (int, float)):
        assert actual is not None and math.isclose(actual, expected, abs_tol=1e-6), f"{path}: {actual} != {expected}"
    elif isinstance(expected, dict):
        for k, v in expected.items():
            _close(actual[k], v, f"{path}.{k}")
    elif isinstance(expected, list):
        assert len(actual) == len(expected), path
        for i, (a, e) in enumerate(zip(actual, expected)):
            _close(a, e, f"{path}[{i}]")


def run(v):
    w = v.get("eventWindow")
    return compute_run_metrics([tuple(p) for p in v["truth"]], ticks_of(v), v["heard"], aisles_of(v), config_of(v),
                               t_start=v["tStart"], event_window=tuple(w) if w else None)


@pytest.mark.parametrize("v", VECTORS, ids=[v["id"] for v in VECTORS])
def test_vector(v):
    _close(run(v).metrics, v["expected"], v["id"])


@pytest.mark.parametrize("v", VECTORS, ids=[v["id"] for v in VECTORS])
def test_epoch_records_sum_to_counts(v):
    r = run(v)
    m = r.metrics
    assert len(r.epochs) == m["epochs"]
    assert sum(e.failed for e in r.epochs) == round((m["failureRate"] or 0) * m["epochs"])
    ae = [e for e in r.epochs if e.truth_label > 0]
    assert len(ae) == m["aisleEpochs"]
    assert sum(e.outcome in ("correct", "wrong", "undecided", "failed") for e in ae) == len(ae)
    assert len(r.errors) == sum(not e.failed for e in r.epochs)


def test_partition_sums_to_one():
    for v in VECTORS:
        m = run(v).metrics
        if m["aisleEpochs"]:
            assert math.isclose(m["aisleCorrect"] + m["wrongAisle"] + m["aisleUndecided"] + m["aisleFailed"], 1.0)
