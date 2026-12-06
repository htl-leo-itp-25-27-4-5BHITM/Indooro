"""UCI adapter on a synthetic UCI-like fixture (3 cells x 4 rows, 13 beacons; not real data)."""
from __future__ import annotations

import csv
import json
import subprocess
import sys

from dataset_support import copy_fixture
from indooro_sim.datasets import convert as cv

from test_convert_common import convert_all


def simlab(*args):
    return subprocess.run([sys.executable, "-m", "indooro_sim.cli", *args], capture_output=True, text=True)


def without_sidecar(tmp_path):
    root = copy_fixture("uci-like", tmp_path / "data" / "uci-ibeacon-waldo")
    (root / "geometry.json").unlink()
    return root


def test_without_sidecar_only_statistics_are_written_and_the_warning_is_printed(tmp_path):
    """Scenario: UCI without geometry -> exit 0, W_GEOMETRY_MISSING, no .jsonl."""
    without_sidecar(tmp_path)
    r = simlab("dataset", "convert", "uci-ibeacon-waldo", "--data-root", str(tmp_path / "data"), "--out", str(tmp_path / "o"), "--allow-unpinned")
    assert r.returncode == 0, r.stderr
    assert "W_GEOMETRY_MISSING" in r.stderr
    out = tmp_path / "o"
    assert not list(out.glob("*.jsonl")) and not list(out.glob("*.layout.json"))
    assert (out / "fingerprints.csv").is_file() and (out / "detection-stats.json").is_file()


def test_fingerprints_and_detection_stats(tmp_path):
    without_sidecar(tmp_path)
    out, _, res = convert_all("uci-ibeacon-waldo", "uci-like", tmp_path)   # copies the fixture again, sidecar included
    rows = list(csv.reader((out / "fingerprints.csv").read_text().splitlines()))
    assert rows[0][:3] == ["location", "date", "b3001"] and len(rows) == 13
    assert rows[1][2] == "-199" and "-200" not in (out / "fingerprints.csv").read_text()
    stats = json.loads((out / "detection-stats.json").read_text())
    assert stats["rows"] == 12 and stats["values"] == 12 * 13 and stats["origin"] == "external"
    assert 0 < stats["detectionRate"] < 0.5 and set(stats["cells"]) == {"O01", "O02", "P05"}
    assert stats["citation"].startswith("Mohammadi") and stats["licence"] == "CC-BY-4.0"


def test_minus_199_is_rejected_and_counted(tmp_path):
    """Scenario: a row with -199 -> no measurement line for it, one rejected value for the unit."""
    without_sidecar(tmp_path)
    r = simlab("dataset", "convert", "uci-ibeacon-waldo", "--data-root", str(tmp_path / "data"), "--out", str(tmp_path / "o"), "--allow-unpinned")
    rep = json.loads((tmp_path / "o" / "conversion-report.json").read_text())
    row = next(u for u in rep["units"] if u["unit"] == "cell-O02")
    assert row["rejectedOutOfRange"] == 1 and rep["totals"]["rejectedOutOfRange"] == 1 and row["recording"] is False


def test_with_sidecar_recordings_use_cell_markers_and_sidecar_coordinates(tmp_path):
    out, names, res = convert_all("uci-ibeacon-waldo", "uci-like", tmp_path)
    recs = sorted(n for n in names if n.endswith(".jsonl"))
    assert recs == ["cell-O01.jsonl", "cell-O02.jsonl", "cell-P05.jsonl"]
    lines = [json.loads(l) for l in (out / "cell-O02.jsonl").read_text().splitlines()]
    truth = next(l for l in lines if l["type"] == "truth")
    assert truth["marker"] == "M2" and (truth["x"], truth["y"]) == (3.0, 2.0)       # cells sorted by label: O01, O02, P05
    assert lines[0]["receiver"] == "iPhone 6S" and "role" not in lines[0]
    times = sorted({l["t"] for l in lines if l["type"] == "measurement"})
    assert times == sorted(times) and len(times) <= 4
    assert not any(l["rssi"] == -199 for l in lines if l["type"] == "measurement")


def test_invalid_sidecar_is_refused(tmp_path):
    root = copy_fixture("uci-like", tmp_path / "data" / "uci-ibeacon-waldo")
    (root / "geometry.json").write_text(json.dumps({"schema": "indooro-dataset-geometry/1", "beacons": {"b3001": [1]}, "cells": {}}))
    r = simlab("dataset", "convert", "uci-ibeacon-waldo", "--data-root", str(tmp_path / "data"), "--out", str(tmp_path / "o"), "--allow-unpinned")
    assert r.returncode == 2 and "E_GEOMETRY" in r.stderr


def test_sidecar_fixture_matches_the_schema():
    import pytest
    jsonschema = pytest.importorskip("jsonschema")
    from dataset_support import FIXTURES
    from indooro_sim.datasets import registry
    schema = json.loads((registry.SIMLAB_ROOT / "datasets/schema/indooro-dataset-geometry-1.schema.json").read_text())
    jsonschema.validate(json.loads((FIXTURES / "uci-like/geometry.json.fixture").read_text()), schema)
    with pytest.raises(jsonschema.ValidationError):
        jsonschema.validate({"schema": "indooro-dataset-geometry/1", "beacons": {"b": [1, 2, 3]}, "cells": {"c": [1, 2]}}, schema)
