"""Pascacio adapter on a synthetic Pascacio-like fixture (2 receivers, 2 transmitters, 2 distances; not real data)."""
from __future__ import annotations

import json

from test_convert_common import convert_all


def test_units_and_constructed_geometry(tmp_path):
    out, names, res = convert_all("pascacio-ble-range", "pascacio-like", tmp_path)
    recs = sorted(n for n in names if n.endswith(".jsonl"))
    assert len(recs) == 8                                  # 2 receivers x 2 minors x 2 distances
    assert "dev01-tx1-d1m.jsonl" in recs and "dev02-tx2-d3m.jsonl" in recs
    lines = [json.loads(l) for l in (out / "dev01-tx2-d3m.jsonl").read_text().splitlines()]
    truth = next(l for l in lines if l["type"] == "truth")
    assert (truth["x"], truth["y"]) == (3.5, 2.0)          # 0.5 + distance, constructed corridor
    assert lines[0]["receiver"] == "Galaxy S8" and "role" not in lines[0]
    assert {l["beacon"] for l in lines if l["type"] == "measurement"} == {"PB2"}
    assert [b["id"] for b in lines[0]["beacons"]] == ["PB2"]
    layout = json.loads((out / "pascacio-ble-range.layout.json").read_text())
    assert layout["gridSize"] == {"width": 14, "height": 4}
    assert sorted(e["beaconId"] for e in layout["elements"]) == ["PB1", "PB2"]


def test_timestamps_are_the_datasets_and_out_of_range_is_counted(tmp_path):
    out, _, res = convert_all("pascacio-ble-range", "pascacio-like", tmp_path)
    lines = [json.loads(l) for l in (out / "dev01-tx1-d1m.jsonl").read_text().splitlines()]
    ts = sorted(l["t"] for l in lines if l["type"] == "measurement")
    assert ts[1] - ts[0] == 0.1 or abs((ts[2] - ts[1]) - 0.1) < 1e-6
    u = next(u for u in res.units if u.name == "dev01-tx1-d1m")
    assert u.rejected == 1                                  # the -20 dBm message
    assert sum(len(r) for _, r in u.epochs) == 7


def test_report_declares_the_limits(tmp_path):
    out, _, _ = convert_all("pascacio-ble-range", "pascacio-like", tmp_path)
    rep = json.loads((out / "conversion-report.json").read_text())
    assert rep["dataset"]["capabilities"] == {"positioning": False, "calibration": True, "detection": False}
    assert rep["notes"]["capabilitiesPositioning"] is False and "constructed" in rep["notes"]["geometry"]
    assert any("phones, not beacons" in m for m in rep["dataset"]["mappingLimits"])
