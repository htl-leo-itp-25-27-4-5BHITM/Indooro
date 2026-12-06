"""Epoch-level data from kept replay files (tasks 3.1, 3.2)."""
from __future__ import annotations

import copy
import json
import shutil

import pytest

from indooro_sim import spatial
from indooro_sim.bench import corpus as C, replay_adapter as R, runner as RN
from indooro_sim.bench.htmlreport import epochs as E
from indooro_sim.bench.htmlreport.load import InputError
from indooro_sim.bench.metrics import compute_run_metrics, percentile7


def manifest(kept):
    return C.load_manifest(kept[0])


def test_pooled_errors_equal_per_run_recomputation(kept):
    corpus, _, keep, result = kept
    m = manifest(kept)
    data, warnings = E.collect(result, keep, m)
    assert warnings == [] and data.runs_used == data.runs_total == 6
    expected = {"trilateration": [], "weightedCentroid": []}
    for spec in C.expand(m, "smoke"):
        base = spec.base
        truth, heard, start = RN.parse_recording((keep / f"{base}.jsonl").read_text(encoding="utf-8"))
        model = spatial.build(json.loads((keep / f"{base}.layout.json").read_text(encoding="utf-8")))
        doc = json.loads((keep / f"{base}.comparison.json").read_text(encoding="utf-8"))
        for sid in expected:
            ticks = R.parse_comparison(doc, [sid], base)[sid]
            rm = compute_run_metrics(model, truth, ticks, heard=heard, cfg=RN.metric_config(m), t_start=heard[0] if heard else None,
                                     event_end=RN.event_end(C.resolved_scenario(m, spec), start))
            expected[sid] += rm.errors
    for sid, errs in expected.items():
        assert sorted(data.errors[sid]) == sorted(errs) and len(errs) > 0
    assert data.failed["trilateration"] == data.total["trilateration"] - len(expected["trilateration"])


def test_zone_stats_and_insufficient_flag():
    recs = [{"truthAisle": "A1", "error": float(i), "outcome": "correct"} for i in range(30)]
    recs += [{"truthAisle": "A2", "error": 1.0, "outcome": "correct"} for _ in range(29)]
    recs += [{"truthAisle": None, "error": None, "outcome": None}] * 5
    z = E.zone_stats(recs)
    assert z["A1"].n == 30 and not z["A1"].insufficient and z["A1"].median == pytest.approx(percentile7(list(map(float, range(30))), 50))
    assert z["A1"].p90 == pytest.approx(percentile7(list(map(float, range(30))), 90))
    assert z["A2"].n == 29 and z["A2"].insufficient
    assert z[E.OPEN_AREA].n == 0 and z[E.OPEN_AREA].failed == 5 and z[E.OPEN_AREA].insufficient and z[E.OPEN_AREA].median is None


def test_zones_per_layout(kept):
    data, _ = E.collect(kept[3], kept[2], manifest(kept))
    assert set(data.zones) == {"demo-supermarket"}
    zones = data.zones["demo-supermarket"]
    assert zones and all(set(z) == {"trilateration", "weightedCentroid"} for z in zones.values())


def test_missing_run_is_a_warning(kept, tmp_path):
    keep = tmp_path / "keep"
    shutil.copytree(kept[2], keep)
    for f in keep.glob("smoke__demo-supermarket__straight__nominal__s1.*"):
        f.unlink()
    data, warnings = E.collect(kept[3], keep, manifest(kept))
    assert data.runs_used == 5 and len(warnings) == 1 and "straight__nominal__s1" in warnings[0]


def test_more_than_half_missing_falls_back(kept, tmp_path):
    keep = tmp_path / "keep"
    keep.mkdir()
    for f in kept[2].glob("smoke__demo-supermarket__straight__nominal__s1.*"):
        shutil.copy(f, keep / f.name)
    data, warnings = E.collect(kept[3], keep, manifest(kept))
    assert data is None and any("more than half" in w for w in warnings)


def test_inconsistent_metric_names_the_run(kept):
    result = copy.deepcopy(kept[3])
    cell = next(c for c in result["cells"] if c["scenario"] == "aisle-change" and c["strategy"] == "trilateration")
    run = cell["runs"][1]
    run["metrics"]["wrongAisle"] = (run["metrics"]["wrongAisle"] or 0.0) + 0.01
    with pytest.raises(E.ConsistencyError, match="smoke__demo-supermarket__aisle-change__nominal__s2") as e:
        E.collect(result, kept[2], manifest(kept))
    assert isinstance(e.value, InputError) and "wrongAisle" in str(e.value) and "trilateration" in str(e.value)


def test_unreadable_replay_dir(tmp_path, kept):
    with pytest.raises(InputError, match="replay directory"):
        E.collect(kept[3], tmp_path / "nope", manifest(kept))
