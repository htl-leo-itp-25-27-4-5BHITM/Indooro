"""Runner against the stub replay binary (task 3.1): blind input, failures, --no-replay, missing binary, origin."""
from __future__ import annotations

import json

import pytest

from indooro_sim import generate as gen
from indooro_sim.sensitivity import design as D, runner as RN, study as ST

from .conftest import run_cli, tiny_doc, write_study


def _run(tmp_path, stub, *extra, doc=None):
    study = write_study(tmp_path, doc or tiny_doc())
    out = tmp_path / "out"
    args = ["sensitivity", "run", study, "--out", out, "--work", tmp_path / "work", "--resamples", 50, *extra]
    if stub:
        args += ["--replay-bin", stub]
    return run_cli(*args), out


def test_truth_never_reaches_the_estimator(tmp_path, stub_bin, monkeypatch):
    log = tmp_path / "stub.log"
    monkeypatch.setenv("STUB_LOG", str(log))
    rc, _ = _run(tmp_path, stub_bin)
    assert rc == 0
    calls = [json.loads(l) for l in log.read_text().splitlines()]
    assert len(calls) == 3 * 2                                   # one replay per recording, all strategies together
    assert all("truth" not in c["lineTypes"] for c in calls)
    assert all(c["recording"] == "input.jsonl" and c["layoutName"] == "layout.json" and c["outName"] == "run" for c in calls)


def test_replay_failure_exits_3_and_names_factor_level_layout_scenario_seed_strategy(tmp_path, stub_bin, monkeypatch, capsys):
    monkeypatch.setenv("STUB_CRASH_CALLS", "2")
    monkeypatch.setenv("STUB_COUNT", str(tmp_path / "count"))
    rc, out = _run(tmp_path, stub_bin)
    err = capsys.readouterr().err
    assert rc == 3
    # call order: base point (2001, 2002), then sigmaFastDb=2 (2001, 2002) ...: call 2 is base point, seed 2002
    for token in ("sigmaFastDb", "base point", "builtin:demo-supermarket", "standing", "2002", "trilateration"):
        assert token in err
    assert not (out / "result.json").exists()


def test_keep_going_collects_every_failure_and_still_exits_3(tmp_path, stub_bin, monkeypatch, capsys):
    monkeypatch.setenv("STUB_CRASH_CALLS", "2,4")
    monkeypatch.setenv("STUB_COUNT", str(tmp_path / "count"))
    rc, out = _run(tmp_path, stub_bin, "--keep-going")
    err = capsys.readouterr().err
    assert rc == 3 and err.count("replay failed") == 2


def test_no_replay_gives_radio_metrics_only(tmp_path, capsys):
    rc, out = _run(tmp_path, None, "--no-replay")
    assert rc == 0
    doc = json.loads((out / "result.json").read_text())
    assert doc["replay"] is None and doc["strategies"] == []
    for f in doc["factors"]:
        for p in f["points"]:
            assert p["metrics"] == {}
            assert p["pairedToBase"] is None or set(p["pairedToBase"]) == {"radio"}
            assert set(p["radio"]) == {"heardMedian", "heard3Share", "heardZeroShare"}
    assert "aisleCorrect" not in json.dumps(doc["factors"])


def test_missing_binary_without_no_replay_exits_2_with_instructions(tmp_path, monkeypatch, capsys):
    monkeypatch.delenv("INDOORO_REPLAY_BIN", raising=False)
    rc, _ = _run(tmp_path, None)
    err = capsys.readouterr().err
    assert rc == 2 and "--replay-bin" in err and "--no-replay" in err


def test_unknown_strategy_exits_2(tmp_path, stub_bin, capsys):
    rc, _ = _run(tmp_path, stub_bin, "--strategy", "nope")
    assert rc == 2 and "nope" in capsys.readouterr().err


def test_recording_with_another_origin_is_refused(tmp_path, stub_bin, monkeypatch, capsys):
    real = gen.generate

    def fake(*a, **k):
        g = real(*a, **k)
        g.recording = g.recording.replace('"origin":"simulated"', '"origin":"measured"').replace('"origin": "simulated"', '"origin": "measured"')
        return g
    monkeypatch.setattr(RN.gen, "generate", fake)
    rc, _ = _run(tmp_path, stub_bin, "--jobs", "1")
    assert rc == 2 and "origin" in capsys.readouterr().err


def test_catalogue_scenario_files_are_never_modified(tmp_path, stub_bin):
    from indooro_sim import scenario as sc
    before = (sc.SCENARIO_DIR / "standing.json").read_bytes()
    assert _run(tmp_path, stub_bin)[0] == 0
    assert (sc.SCENARIO_DIR / "standing.json").read_bytes() == before


def test_scenario_construction_applies_factors_to_a_copy():
    study = ST.from_doc(tiny_doc(factors=[{"id": "txPowerShiftDb", "levels": [-6, 0, 6], "baseLevel": 0, "variant": "stale"}]))
    point = [p for p in D.expand(study) if p.condition.varied][0]
    doc = RN.build_scenario(study, point)
    assert doc["world"]["p1m_dbm"] == -72.0 and doc["declared"]["measuredPowerDeltaDb"]["*"] == 6.0
    assert doc["world"]["sigma_fast_db"] == 3.5            # the named world is applied under the scenario
