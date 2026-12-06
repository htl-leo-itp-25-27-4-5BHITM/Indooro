"""Runner and replay adapter against the stub binary: blind input, failures, determinism, --keep-replay."""
from __future__ import annotations

import json
import os

import pytest

from indooro_sim.bench import replay_adapter as R

from .conftest import make_corpus, run_cli


def _args(corpus, stub, out, work, *extra):
    return ["benchmark", "run", "--suite", "smoke", "--corpus", corpus, "--replay-bin", stub, "--out", out, "--work", work,
            "--resamples", 50, *extra]


def test_truth_never_reaches_the_estimator(tmp_path, stub_bin, monkeypatch):
    log = tmp_path / "stub.log"
    monkeypatch.setenv("STUB_LOG", str(log))
    corpus = make_corpus(tmp_path / "c", scenarios=("straight",), seeds=(1,), strategies=("trilateration",))
    assert run_cli(*_args(corpus, stub_bin, tmp_path / "o", tmp_path / "w")) == 0
    calls = [json.loads(l) for l in log.read_text().splitlines()]
    assert calls and all("truth" not in c["lineTypes"] for c in calls)
    # no file name the estimator sees names the scenario, world, layout or seed
    assert all(c["recording"] == "input.jsonl" for c in calls)
    assert all(c["layoutName"] == "layout.json" and c["outName"] == "run" for c in calls)
    result = json.loads((tmp_path / "o" / "result.json").read_text())
    blind = next(c for c in result["audit"]["checks"] if c["id"] == "blind-input")
    assert blind["passed"] is True and blind["details"]["truthLinesPassed"] == 0 and blind["details"]["truthLinesRemoved"] > 0


def test_strip_for_estimator_removes_truth_and_simulator_parameters():
    text = "\n".join(json.dumps(d) for d in (
        {"type": "session", "t": 1.0, "source": {"kind": "simulator", "generator": "g", "version": "1", "seed": 7,
                                                  "scenarioId": "straight", "parameterHash": "abc"}},
        {"type": "truth", "t": 1.0, "x": 1, "y": 2, "kind": "continuous"},
        {"type": "measurement", "t": 1.0, "source": "ranging", "beacon": "SIM01", "rssi": -70}))
    out, removed = R.strip_for_estimator(text)
    assert removed == 1 and R.count_truth_lines(out) == 0
    session = json.loads(out.splitlines()[0])
    assert session["source"]["seed"] == 0 and session["source"]["scenarioId"] == "blind" and "abc" not in out


def test_replay_crash_exits_3_and_names_recording_and_strategy(tmp_path, stub_bin, monkeypatch, capsys):
    # call order: straight s1..s3, aisle-change s1..s3 -> call 5 is aisle-change seed 2
    monkeypatch.setenv("STUB_CRASH_CALLS", "5")
    monkeypatch.setenv("STUB_COUNT", str(tmp_path / "count"))
    corpus = make_corpus(tmp_path / "c")
    rc = run_cli(*_args(corpus, stub_bin, tmp_path / "o", tmp_path / "w"))
    err = capsys.readouterr().err
    assert rc == 3
    assert "smoke__demo-supermarket__aisle-change__nominal__s2" in err and "trilateration" in err
    assert not (tmp_path / "o" / "result.json").exists()


def test_strategy_missing_in_the_output_exits_3(tmp_path, stub_bin, monkeypatch, capsys):
    monkeypatch.setenv("STUB_DROP", "weightedCentroid")
    corpus = make_corpus(tmp_path / "c", scenarios=("straight",), seeds=(1,))
    assert run_cli(*_args(corpus, stub_bin, tmp_path / "o", tmp_path / "w")) == 3
    assert "weightedCentroid missing" in capsys.readouterr().err


def test_keep_going_collects_all_failures_and_still_exits_3(tmp_path, stub_bin, monkeypatch, capsys):
    monkeypatch.setenv("STUB_CRASH_CALLS", "all")
    monkeypatch.setenv("STUB_COUNT", str(tmp_path / "count"))
    corpus = make_corpus(tmp_path / "c", scenarios=("straight",), seeds=(1, 2))
    assert run_cli(*_args(corpus, stub_bin, tmp_path / "o", tmp_path / "w", "--keep-going")) == 3
    err = capsys.readouterr().err
    assert "__s1" in err and "__s2" in err


def test_unknown_strategy_exits_2_before_generating(tmp_path, stub_bin, monkeypatch, capsys):
    log = tmp_path / "stub.log"
    monkeypatch.setenv("STUB_LOG", str(log))
    corpus = make_corpus(tmp_path / "c")
    rc = run_cli(*_args(corpus, stub_bin, tmp_path / "o", tmp_path / "w", "--strategy", "doesNotExist"))
    assert rc == 2 and "doesNotExist" in capsys.readouterr().err
    assert not log.exists() and not (tmp_path / "w").exists()


def test_unknown_suite_and_missing_binary_exit_2(tmp_path, stub_bin):
    corpus = make_corpus(tmp_path / "c")
    assert run_cli("benchmark", "run", "--suite", "nope", "--corpus", corpus, "--replay-bin", stub_bin, "--out", tmp_path / "o") == 2
    assert run_cli("benchmark", "run", "--suite", "smoke", "--corpus", corpus, "--replay-bin", tmp_path / "missing", "--out", tmp_path / "o") == 2


def test_identical_inputs_give_byte_identical_results(tmp_path, stub_bin):
    corpus = make_corpus(tmp_path / "c", scenarios=("straight",), seeds=(1, 2))
    for name in ("a", "b"):
        assert run_cli(*_args(corpus, stub_bin, tmp_path / name, tmp_path / "w", "--jobs", 2 if name == "b" else 1)) == 0
    assert (tmp_path / "a" / "result.json").read_bytes() == (tmp_path / "b" / "result.json").read_bytes()
    text = (tmp_path / "a" / "result.json").read_text()
    assert "wallSeconds" not in text and "timestamp" not in text.lower()
    assert "wallSeconds" in (tmp_path / "a" / "run.json").read_text()


def test_keep_replay_writes_three_files_per_run(tmp_path, stub_bin):
    corpus = make_corpus(tmp_path / "c", scenarios=("straight",), seeds=(1, 2))
    keep = tmp_path / "K"
    assert run_cli(*_args(corpus, stub_bin, tmp_path / "o", tmp_path / "w", "--keep-replay", keep)) == 0
    files = sorted(p.name for p in keep.iterdir())
    assert len(files) == 6
    base = "smoke__demo-supermarket__straight__nominal__s1"
    assert {f"{base}.jsonl", f"{base}.layout.json", f"{base}.comparison.json"} <= set(files)
    assert any('"type":"truth"' in l for l in (keep / f"{base}.jsonl").read_text().splitlines())   # the original has truth
    assert json.loads((keep / f"{base}.comparison.json").read_text())["schema"] == "indooro-position-comparison/2"


def test_default_keeps_nothing_outside_the_work_directory(tmp_path, stub_bin):
    corpus = make_corpus(tmp_path / "c", scenarios=("straight",), seeds=(1,))
    work = tmp_path / "w"
    assert run_cli(*_args(corpus, stub_bin, tmp_path / "o", work)) == 0
    assert sorted(p.name for p in (tmp_path / "o").iterdir()) == ["result.json", "run.json"]
    assert [p for p in work.rglob("*") if p.is_file()] == []


def test_result_has_cells_aggregates_comparisons_and_audit(mini):
    _, _, result = mini
    assert result["origin"] == "simulated" and result["label"].startswith("SIMULATED:")
    assert {s["id"] for s in result["strategies"]} == {"trilateration", "weightedCentroid"}
    assert len(result["cells"]) == 4 and all(c["exploratory"] for c in result["cells"])
    assert any(a["scenario"] == "straight" for a in result["aggregates"]) and any(a["family"] == "matched" for a in result["aggregates"])
    assert result["comparisons"] and result["comparisons"][0]["b"] == "weightedCentroid"
    ids = [c["id"] for c in result["audit"]["checks"]]
    assert ids == ["blind-input", "no-shared-parameters", "mismatch-margin", "held-out", "families", "external-cross-check", "labels"]
    ext = next(c for c in result["audit"]["checks"] if c["id"] == "external-cross-check")
    assert ext["status"] == "missing"


def test_one_layout_run_is_labelled_a_sensitivity_study(mini):
    assert any("SENSITIVITY STUDY ONLY" in w for w in mini[2]["warnings"])
    from indooro_sim.bench import report as RP
    assert "SENSITIVITY STUDY ONLY" in "\n".join(RP.render(mini[2]).splitlines()[:10])
