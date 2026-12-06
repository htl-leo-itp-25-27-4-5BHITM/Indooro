"""Static-point benchmark mode on converted EXTERNAL evaluation units, with the stub replay binary (no Swift, no data, no network).

Fixtures are the synthetic UJI-like files converted in a tmp dir; nothing here is a real measurement or real dataset content.
"""
from __future__ import annotations

import json
import os
import stat
from pathlib import Path

import pytest

from dataset_support import copy_fixture
from indooro_sim import cli
from indooro_sim.bench import audit as A, cli as bench_cli, replay_adapter as R, report as RP
from indooro_sim.datasets import DatasetError, convert as cv, static_points as SP

STUB = Path(__file__).resolve().parents[1] / "bench" / "stub_replay.py"
EXTRA_POINTS = (4, 5, 6, 7, 8)


@pytest.fixture(scope="module")
def stub_bin() -> str:
    STUB.chmod(STUB.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)
    return str(STUB)


def _add_points(out: Path) -> None:
    """Clone the evaluation recording of each phone to more points (new marker and position) so that cells have n > 1."""
    rep = json.loads((out / "conversion-report.json").read_text())
    for phone in ("p1", "p2"):
        base = out / f"{phone}-c2-M3.jsonl"
        for k in EXTRA_POINTS:
            lines = [json.loads(l) for l in base.read_text().splitlines()]
            for l in lines:
                if l["type"] == "truth":
                    l.update(marker=f"M{k}", x=float(l["x"]) + 0.1 * k, y=float(l["y"]))
            (out / f"{phone}-c2-M{k}.jsonl").write_text("\n".join(json.dumps(l, sort_keys=True) for l in lines) + "\n", encoding="utf-8")
            src = next(u for u in rep["units"] if u["unit"] == f"{phone}-c2-M3")
            rep["units"].append({**src, "unit": f"{phone}-c2-M{k}"})
    (out / "conversion-report.json").write_text(json.dumps(rep, sort_keys=True), encoding="utf-8")


@pytest.fixture(scope="module")
def converted(tmp_path_factory) -> Path:
    t = tmp_path_factory.mktemp("sp")
    copy_fixture("uji-like", t / "data" / "uji-ble-db")
    cv.run("uji-ble-db", t / "data", t / "conv", skip_verify=True)
    _add_points(t / "conv")
    return t / "conv"


def run_cli(*args) -> int:
    return cli.main([str(a) for a in args])


def run_static(converted, stub_bin, out, *extra, work=None):
    return run_cli("benchmark", "run", "--suite", "external-static", "--dataset", "uji-ble-db", "--converted", converted,
                   "--replay-bin", stub_bin, "--out", out, "--work", work or (Path(out).parent / "w"), "--resamples", 200, *extra)


@pytest.fixture(scope="module")
def result(converted, stub_bin, tmp_path_factory):
    base = tmp_path_factory.mktemp("res")
    log = base / "stub.log"
    os.environ["STUB_LOG"] = str(log)
    try:
        assert run_static(converted, stub_bin, base / "o") == 0
    finally:
        del os.environ["STUB_LOG"]
    return json.loads((base / "o" / "result.json").read_text()), log, base


def test_loader_returns_evaluation_units_only(converted):
    """Scenario: Leakage guard. The unit list contains no unit with role calibration."""
    units, _, _ = SP.load_units(converted, "uji-ble-db")
    assert {u.role for u in units} == {"evaluation"}
    assert sorted({u.name.split("-")[1] for u in units}) == ["c2"], "campaign 2 only; campaign 3 (calibration) never loads"
    assert len(units) == 2 * (1 + len(EXTRA_POINTS))


def test_result_is_external_labelled_and_schema_valid(result):
    """Scenario: Result labelling. origin external, citation and the sentence in the label, n = evaluation points per cell."""
    doc, _, _ = result
    assert doc["origin"] == "external" and doc["suite"] == "external-static"
    assert "Mendoza-Silva" in doc["label"] and "not a measurement by the Indooro team" in doc["label"]
    assert bench_cli.validate_result(doc) == []
    assert not doc["label"].startswith("SIMULATED")
    points = 1 + len(EXTRA_POINTS)
    assert doc["cells"] and all(c["n"] == points and len(c["runs"]) == points for c in doc["cells"])
    assert {c["scenario"] for c in doc["cells"]} == {"static-points:p1", "static-points:p2"}
    assert {c["layout"] for c in doc["cells"]} == {"uji-lib"} and {c["world"] for c in doc["cells"]} == {"external"}
    assert sorted(r["seed"] for r in doc["cells"][0]["runs"]) == [3] + list(EXTRA_POINTS), "seed = point index"
    assert all(c["summary"]["p90"]["ci95"][0] is not None for c in doc["cells"]), "bootstrap interval over points"


def test_metrics_use_the_last_ten_epochs_and_temporal_metrics_are_null(result):
    """Scenario: Temporal metrics not applicable."""
    doc, _, _ = result
    for c in doc["cells"]:
        for r in c["runs"]:
            m = r["metrics"]
            assert m["epochs"] == SP.METRIC_EPOCHS
            assert all(m[k] is None for k in SP.NOT_APPLICABLE), m
            assert r["recovered"] is None
        for k in SP.NOT_APPLICABLE:
            assert c["summary"][k]["value"] is None and c["summary"][k]["n"] == 0
    assert all(a["metrics"][k]["value"] is None for a in doc["aggregates"] for k in SP.NOT_APPLICABLE)


def test_truth_stripped_the_replay_saw_zero_truth_lines(result):
    """Scenario: Truth stripped. The stub logs the line types it read."""
    doc, log, _ = result
    calls = [json.loads(l) for l in log.read_text().splitlines()]
    assert len(calls) == 2 * (1 + len(EXTRA_POINTS))
    assert all("truth" not in c["lineTypes"] and c["lineTypes"]["measurement"] > 0 for c in calls)
    assert all(c["recording"] == "input.jsonl" and c["layoutName"] == "layout.json" and c["outName"] == "run" for c in calls), "neutral names"
    blind = next(c for c in doc["audit"]["checks"] if c["id"] == "blind-input")
    assert blind["passed"] and blind["details"]["truthLinesPassed"] == 0 and blind["details"]["truthLinesRemoved"] == len(calls)


def test_audit_checks_and_cross_check(result):
    doc, _, _ = result
    by = {c["id"]: c for c in doc["audit"]["checks"]}
    assert by["held-out"]["passed"] and by["held-out"]["details"]["unitRoles"] == ["evaluation"]
    assert by["labels"]["passed"] and by["external-cross-check"]["status"] == "present"
    assert A.external_cross_check(doc)["status"] == "present", "usable as --external-result of a simulated run"


def test_rerun_is_byte_identical_and_seed_changes_the_hold(converted, stub_bin, tmp_path):
    for name in ("a", "b"):
        assert run_static(converted, stub_bin, tmp_path / name, "--jobs", 2 if name == "b" else 1, work=tmp_path / "w") == 0
    assert (tmp_path / "a" / "result.json").read_bytes() == (tmp_path / "b" / "result.json").read_bytes()
    assert run_static(converted, stub_bin, tmp_path / "c", "--hold-seed", 2, work=tmp_path / "w") == 0
    assert (tmp_path / "a" / "result.json").read_bytes() != (tmp_path / "c" / "result.json").read_bytes()
    text = (tmp_path / "a" / "result.json").read_text()
    assert "wallSeconds" not in text and "replayS" not in text


def test_hold_is_60_epochs_resampled_with_replacement_from_the_units_own_fingerprints(converted):
    units, _, _ = SP.load_units(converted, "uji-ble-db")
    u = units[0]
    text, heard = SP.build_hold(u, 60, 1)
    lines = [json.loads(l) for l in text.splitlines()]
    assert sum(1 for l in lines if l["type"] == "truth") == 1, "truth only for the metrics; the runner strips it"
    own = {(m["beacon"], m["rssi"]) for epoch in u.epochs for m in epoch}
    meas = [l for l in lines if l["type"] == "measurement"]
    assert meas and {(l["beacon"], l["rssi"]) for l in meas} <= own
    assert max(l["t"] for l in meas) <= 60.0 and heard == sorted(heard)
    assert SP.build_hold(u, 60, 1) == (text, heard) and SP.build_hold(u, 60, 2)[0] != text
    stripped, removed = R.strip_for_estimator(text)
    assert removed == 1 and '"truth"' not in stripped and '"kind":"dataset"' in stripped.replace(" ", "")


def test_pascacio_is_refused_with_e_no_positioning(tmp_path, stub_bin, capsys):
    """Scenario: Pascacio is not a positioning dataset."""
    rc = run_cli("benchmark", "run", "--suite", "external-static", "--dataset", "pascacio-ble-range", "--replay-bin", stub_bin,
                 "--out", tmp_path / "o")
    assert rc == 2 and "E_NO_POSITIONING" in capsys.readouterr().err and not (tmp_path / "o").exists()


def test_unknown_dataset_missing_dataset_and_unconverted_data_exit_2(tmp_path, stub_bin, capsys):
    assert run_cli("benchmark", "run", "--suite", "external-static", "--dataset", "nope", "--replay-bin", stub_bin, "--out", tmp_path / "o") == 2
    assert "E_DATASET_NOT_IN_SCOPE" in capsys.readouterr().err
    assert run_cli("benchmark", "run", "--suite", "external-static", "--replay-bin", stub_bin, "--out", tmp_path / "o") == 2
    assert run_cli("benchmark", "run", "--suite", "external-static", "--dataset", "uji-ble-db", "--converted", tmp_path / "none",
                   "--replay-bin", stub_bin, "--out", tmp_path / "o") == 2
    assert "E_NOT_CONVERTED" in capsys.readouterr().err


def test_a_directory_without_evaluation_units_is_refused(converted, tmp_path):
    import shutil
    only_cal = tmp_path / "c"
    shutil.copytree(converted, only_cal, ignore=shutil.ignore_patterns("*-c2-*"))
    with pytest.raises(DatasetError) as e:
        SP.load_units(only_cal, "uji-ble-db")
    assert e.value.code == "E_NO_UNITS"


def test_report_of_an_external_result_does_not_claim_simulation(result):
    doc, _, base = result
    text = RP.render(doc)
    assert "EXTERNAL REAL DATA" in text and "Mendoza-Silva" in text
    assert "model predictions on synthetic recordings" not in text and "SIMULATED" not in text
    assert doc["origin"] == "external"


@pytest.mark.skipif(not os.environ.get("INDOORO_REPLAY_BIN"), reason="INDOORO_REPLAY_BIN is not set")
def test_real_binary_accepts_dataset_recordings_and_is_deterministic(converted, tmp_path):
    """The real Swift replay reads a blind `kind: dataset` session (provenance keys kept) and the result is byte-identical."""
    for name in ("a", "b"):
        assert run_cli("benchmark", "run", "--suite", "external-static", "--dataset", "uji-ble-db", "--converted", converted,
                       "--out", tmp_path / name, "--work", tmp_path / "w", "--resamples", 100) == 0
    a = (tmp_path / "a" / "result.json").read_bytes()
    assert a == (tmp_path / "b" / "result.json").read_bytes()
    doc = json.loads(a)
    assert doc["origin"] == "external" and bench_cli.validate_result(doc) == []
    assert all(c["summary"]["failureRate"]["value"] is not None for c in doc["cells"])
