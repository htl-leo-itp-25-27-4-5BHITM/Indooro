"""Shared conversion rules: schema validity, anonymity, determinism, reports, verification gate (spec: Converters write ...)."""
from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path

import pytest

from dataset_support import copy_fixture, sealed_registry
from indooro_sim.datasets import DatasetError, convert as cv, registry


def simlab(*args):
    return subprocess.run([sys.executable, "-m", "indooro_sim.cli", *args], capture_output=True, text=True)


def assert_valid_recording(text, conformance, anonymized, recording_schema):
    violations, _warnings = conformance.check_text(conformance.load_schema(), text)
    assert violations == [], violations
    assert anonymized.check_lines(text.splitlines()) == []
    lines = [json.loads(l) for l in text.splitlines()]
    assert lines[0]["origin"] == "external" and lines[0]["source"]["kind"] == "dataset"
    assert lines[0]["receiver"] and "app" not in lines[0] and "deviceModel" not in lines[0]
    assert all(l["type"] != "measurement" or (l["source"] == "rssi" and -110 <= l["rssi"] <= -30) for l in lines)
    return lines


def convert_all(dataset_id, fixture, tmp_path, name="out"):
    root = copy_fixture(fixture, tmp_path / "data" / dataset_id)
    out = tmp_path / name
    names, res = cv.run(dataset_id, tmp_path / "data", out, skip_verify=True)
    return out, names, res


@pytest.mark.parametrize("dataset_id,fixture", [("uji-ble-db", "uji-like"), ("pascacio-ble-range", "pascacio-like"), ("uci-ibeacon-waldo", "uci-like")])
def test_every_recording_validates_is_anonymous_and_carries_provenance(dataset_id, fixture, tmp_path, conformance, anonymized, recording_schema):
    if dataset_id == "uci-ibeacon-waldo":
        copy_fixture(fixture, tmp_path / "data" / dataset_id)  # geometry sidecar present
    out, names, res = convert_all(dataset_id, fixture, tmp_path)
    entry = registry.get(dataset_id)
    recs = [n for n in names if n.endswith(".jsonl")]
    assert recs
    for n in recs:
        lines = assert_valid_recording((out / n).read_text(encoding="utf-8"), conformance, anonymized, recording_schema)
        src = lines[0]["source"]
        assert src["datasetId"] == dataset_id and src["doi"] == entry["doi"] and src["licence"] == "CC-BY-4.0"
        assert src["citation"] == entry["citation"] and src["converter"].startswith("indooro-sim-lab-")
        assert sum(1 for l in lines if l["type"] == "truth") == 1 and all(l.get("kind") == "marker" for l in lines if l["type"] == "truth")


@pytest.mark.parametrize("dataset_id,fixture", [("uji-ble-db", "uji-like"), ("pascacio-ble-range", "pascacio-like"), ("uci-ibeacon-waldo", "uci-like")])
def test_rerun_is_byte_identical(dataset_id, fixture, tmp_path):
    out1, n1, _ = convert_all(dataset_id, fixture, tmp_path, "o1")
    root = tmp_path / "data" / dataset_id
    out2 = tmp_path / "o2"
    n2, _ = cv.run(dataset_id, tmp_path / "data", out2, skip_verify=True)
    assert n1 == n2
    for n in n1:
        assert (out1 / n).read_bytes() == (out2 / n).read_bytes(), n
    assert str(tmp_path) not in "".join((out1 / n).read_text() for n in n1), "no absolute path in any output"


@pytest.mark.parametrize("dataset_id,fixture", [("uji-ble-db", "uji-like"), ("pascacio-ble-range", "pascacio-like"), ("uci-ibeacon-waldo", "uci-like")])
def test_reports_print_citation_licence_and_label(dataset_id, fixture, tmp_path):
    """Task 3.5: every Markdown or JSON produced from converted data contains source.citation and the licence."""
    out, names, _ = convert_all(dataset_id, fixture, tmp_path)
    entry = registry.get(dataset_id)
    md = (out / "conversion-report.md").read_text(encoding="utf-8")
    js = json.loads((out / "conversion-report.json").read_text(encoding="utf-8"))
    for text in (md, json.dumps(js)):
        assert entry["citation"] in text and "CC-BY-4.0" in text
    assert "EXTERNAL REAL DATA" in md and "not a measurement by the Indooro team" in md and js["origin"] == "external"
    for key in ("receiver", "beaconHardware", "motion", "groundTruth", "sourceType", "capabilities", "mappingLimits"):
        assert key in js["dataset"], "mapping limits per dataset are part of the report"
    for n in names:
        if n.endswith(".json") and n != "conversion-report.json":
            doc = json.loads((out / n).read_text())
            if "citation" in doc:
                assert doc["citation"] == entry["citation"]


def test_convert_refuses_when_the_licence_file_changed(tmp_path):
    """Scenario: changed licence file -> exit 3 and a statement that the licence file changed."""
    root = copy_fixture("uji-like", tmp_path / "data" / "uji-ble-db")
    reg = sealed_registry(tmp_path, "uji-ble-db", root)
    ok = simlab("dataset", "convert", "uji-ble-db", "--registry", str(reg), "--data-root", str(tmp_path / "data"), "--out", str(tmp_path / "o"))
    assert ok.returncode == 0, ok.stderr
    (root / "Readme.txt").write_text("a different licence text")
    r = simlab("dataset", "convert", "uji-ble-db", "--registry", str(reg), "--data-root", str(tmp_path / "data"), "--out", str(tmp_path / "o2"))
    assert r.returncode == 3 and "licence file" in r.stderr and "changed" in r.stderr
    r = simlab("dataset", "calibrate", "uji-ble-db", "--registry", str(reg), "--data-root", str(tmp_path / "data"), "--out", str(tmp_path / "o3"))
    assert r.returncode == 3 and "licence file" in r.stderr and not (tmp_path / "o3").exists()
    assert not (tmp_path / "o2").exists()


def test_convert_refuses_unpinned_data_unless_allowed(tmp_path):
    copy_fixture("uji-like", tmp_path / "data" / "uji-ble-db")
    r = simlab("dataset", "convert", "uji-ble-db", "--data-root", str(tmp_path / "data"), "--out", str(tmp_path / "o"))
    assert r.returncode == 3 and "E_CHECKSUM_UNPINNED" in r.stderr
    r = simlab("dataset", "convert", "uji-ble-db", "--data-root", str(tmp_path / "data"), "--out", str(tmp_path / "o"), "--allow-unpinned")
    assert r.returncode == 0 and "W_CHECKSUM_UNPINNED" in r.stderr


def test_convert_without_fetched_data_exits_2(tmp_path):
    r = simlab("dataset", "convert", "uji-ble-db", "--data-root", str(tmp_path), "--out", str(tmp_path / "o"))
    assert r.returncode == 2 and "E_NOT_FETCHED" in r.stderr
