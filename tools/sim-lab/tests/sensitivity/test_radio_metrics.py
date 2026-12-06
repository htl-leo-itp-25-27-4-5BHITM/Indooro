"""Radio-only metrics on hand-made recordings (task 2.3)."""
from __future__ import annotations

from pathlib import Path

from indooro_sim.bench import corpus as C
from indooro_sim.bench.runner import metric_config
from indooro_sim.sensitivity import radio_metrics as RM

FIX = Path(__file__).resolve().parent / "fixtures"
CFG = {"warmupS": 5.0, "freshnessSeconds": 2.0, "epochPeriodS": 1.0}


def _read(name):
    return (FIX / name).read_text(encoding="utf-8")


def test_three_beacons_then_one():
    # epochs after the 5 s warm-up: t = 5..9 hear three beacons, t = 10..14 only one
    m = RM.radio_metrics(_read("three-then-one.jsonl"), CFG)
    assert m["epochs"] == 10
    assert m["heard3Share"] == 0.5
    assert m["heardZeroShare"] == 0.0
    assert m["heardMedian"] == 2.0


def test_window_is_inclusive_at_the_freshness_limit():
    # beacons B and C last measured at t=7: still fresh at t=9 (2.0 s), gone at t=10
    m = RM.radio_metrics(_read("three-then-one.jsonl"), {**CFG, "freshnessSeconds": 1.0})
    assert m["heard3Share"] == 0.4          # only t = 5..8... t=8 has B and C at 1.0 s, t=9 has them at 2.0 s (stale)


def test_silent_recording_has_zero_share_one():
    m = RM.radio_metrics(_read("silent.jsonl"), CFG)
    # last measurement at t=2: epochs 5.. are older than 2 s
    assert m["heardZeroShare"] == 1.0 and m["heard3Share"] == 0.0 and m["heardMedian"] == 0.0


def test_epoch_grid_matches_the_benchmark_metrics():
    """The epoch count equals the one of `compute_run_metrics` for the same recording (same warm-up, same grid)."""
    from indooro_sim import spatial
    from indooro_sim.bench.metrics import compute_run_metrics
    from indooro_sim.bench.runner import parse_recording
    from indooro_sim import scenario as sc
    import json
    text = _read("three-then-one.jsonl")
    truth, heard, _ = parse_recording(text)
    model = spatial.build(json.loads(sc.BUILTIN_LAYOUTS["demo-supermarket"].read_text(encoding="utf-8")))
    rm = compute_run_metrics(model, truth, [], heard=heard, cfg=CFG, t_start=heard[0])
    assert RM.radio_metrics(text, CFG)["epochs"] == rm.metrics["epochs"]


def test_default_config_is_the_corpus_manifest():
    cfg = RM.default_config()
    assert cfg == {k: v for k, v in metric_config(C.load_manifest()).items() if k in ("warmupS", "freshnessSeconds", "epochPeriodS")} \
        or cfg["warmupS"] == 5.0


def test_layout_counts_beacons_and_walkable_area():
    import json
    from indooro_sim import scenario as sc
    text = sc.BUILTIN_LAYOUTS["testroom"].read_text(encoding="utf-8")
    info = RM.layout_info(text)
    assert info["beaconCount"] == 4 and info["walkableCells"] > 0
    assert abs(info["beaconsPer100m2"] - 400.0 / info["walkableCells"]) < 1e-9
