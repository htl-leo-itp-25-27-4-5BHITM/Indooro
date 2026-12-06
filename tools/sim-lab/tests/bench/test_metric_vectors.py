"""Executable definition of the benchmark metrics (design D4): hand-made tracks with hand-derived expected values.

The Lab (`extend-positioning-lab-for-benchmarks`) must pass the same vectors (`benchmark/vectors/metrics/*.json`).
"""
from __future__ import annotations

import json
import math
from pathlib import Path

import pytest

from indooro_sim import spatial
from indooro_sim.bench import BENCH_ROOT
from indooro_sim.bench.metrics import OUTCOMES, Tick, compute_run_metrics

VECTORS = sorted((BENCH_ROOT / "vectors" / "metrics").glob("*.json"))


def run_vector(doc: dict):
    model = spatial.build(doc["layout"])
    ticks = [Tick(t=d["t"], x=d.get("x"), y=d.get("y"), valid=d.get("valid", True), spread_m=d.get("spread"),
                  aisle_id=d.get("aisleId"), aisle_prob=d.get("aisleProb")) for d in doc["ticks"]]
    heard = None if doc["heard"] == "always" else doc["heard"]
    return compute_run_metrics(model, [tuple(p) for p in doc["truth"]], ticks, heard=heard, cfg=doc["config"],
                               t_start=doc["tStart"], event_end=doc["eventEndS"])


def assert_subset(expected, actual, path="$"):
    if isinstance(expected, dict):
        assert isinstance(actual, dict), path
        for k, v in expected.items():
            assert k in actual, f"{path}.{k} missing"
            assert_subset(v, actual[k], f"{path}.{k}")
    elif isinstance(expected, list):
        assert isinstance(actual, list) and len(actual) == len(expected), f"{path}: list length"
        for i, (e, a) in enumerate(zip(expected, actual)):
            assert_subset(e, a, f"{path}[{i}]")
    elif isinstance(expected, float):
        assert actual is not None and math.isclose(actual, expected, abs_tol=2e-6), f"{path}: {actual} != {expected}"
    else:
        assert actual == expected, f"{path}: {actual!r} != {expected!r}"


def test_vector_set_is_complete():
    ids = {p.stem for p in VECTORS}
    for needed in ("aisle-partition-with-failure", "truth-outside-aisle", "jump-rate", "jump-across-outage", "no-fix",
                   "point-in-silence", "calibration-overconfident", "standing-jitter", "recovery-in-aisle",
                   "time-to-first-fix", "error-percentiles", "along-cross-vertical", "zero-order-hold"):
        assert needed in ids


@pytest.mark.parametrize("path", VECTORS, ids=[p.stem for p in VECTORS])
def test_metric_vector(path: Path):
    doc = json.loads(path.read_text(encoding="utf-8"))
    assert doc["schema"] == "indooro-benchmark-metric-vector/1" and doc["id"] == path.stem
    assert_subset(doc["expected"], run_vector(doc).metrics)


@pytest.mark.parametrize("path", VECTORS, ids=[p.stem for p in VECTORS])
def test_epoch_records_sum_to_the_run_counts(path: Path):
    """The per-epoch records (public API for hot-spot maps) agree with the run's epoch counts."""
    result = run_vector(json.loads(path.read_text(encoding="utf-8")))
    m, eps = result.metrics, result.epochs
    assert len(eps) == m["epochs"]
    assert sum(1 for e in eps if e["error"] is None) == m["failedEpochs"]
    assert len(result.errors) == m["epochs"] - m["failedEpochs"]
    classes = [e["outcome"] for e in eps if e["outcome"] is not None]
    assert len(classes) == m["aisleEpochs"] and set(classes) <= set(OUTCOMES)
    if m["aisleEpochs"]:
        assert math.isclose(m["aisleCorrect"] + m["wrongAisle"] + m["aisleUndecided"] + m["aisleFailed"], 1.0)
