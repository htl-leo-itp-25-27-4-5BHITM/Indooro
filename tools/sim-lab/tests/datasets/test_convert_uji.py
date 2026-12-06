"""UJI adapter on a synthetic UJI-like fixture (3 points x 4 beacons, 2 phones x 12 fingerprints; not real data)."""
from __future__ import annotations

import json

import pytest

from dataset_support import copy_fixture
from indooro_sim.datasets import DatasetError, convert as cv
from indooro_sim.datasets.adapters import uji

from test_convert_common import convert_all


def lines_of(out, name):
    return [json.loads(l) for l in (out / name).read_text(encoding="utf-8").splitlines()]


def test_units_epochs_roles_and_markers(tmp_path):
    """Scenario: one point, two phones, 12 fingerprints per phone -> two recordings with 12 epochs 1 s apart."""
    out, names, res = convert_all("uji-ble-db", "uji-like", tmp_path)
    recs = sorted(n for n in names if n.endswith(".jsonl"))
    assert len(recs) == 6 == len(res.units)            # 3 points x 2 phones
    assert "p1-c3-M1.jsonl" in recs and "p2-c3-M1.jsonl" in recs
    lines = lines_of(out, "p1-c3-M1.jsonl")
    times = sorted({l["t"] for l in lines if l["type"] in ("measurement", "truth")})   # the truth marker sits at epoch 1
    epochs = next(u for u in res.units if u.name == "p1-c3-M1").epochs
    assert [t for t, _ in epochs] == [float(k) for k in range(1, 13)], "12 epochs spaced 1 s"
    assert set(times) <= {t for t, _ in epochs} and times[0] == 1.0
    assert epochs[1][1] == {}, "fixture row 2 is silent: an epoch without any detected beacon writes no line"
    truth = [l for l in lines if l["type"] == "truth"]
    assert len(truth) == 1 and truth[0]["marker"] == "M1" and (truth[0]["x"], truth[0]["y"]) == (2.0, 3.0)
    assert lines[0]["origin"] == "external" and lines[0]["role"] == "calibration" and lines[0]["receiver"] == "Galaxy A5 (2017)"
    assert lines_of(out, "p1-c2-M3.jsonl")[0]["role"] == "evaluation"
    assert lines_of(out, "p2-c3-M1.jsonl")[0]["receiver"] == "bq Aquaris X5 Plus"
    assert all(n.startswith("UJI") for n in {l["beacon"] for l in lines if l["type"] == "measurement"})


def test_only_detected_beacons_are_written_and_out_of_range_values_are_counted(tmp_path):
    out, _, res = convert_all("uji-ble-db", "uji-like", tmp_path)
    u = next(u for u in res.units if u.name == "p1-c3-M1")
    first = lines_of(out, "p1-c3-M1.jsonl")
    t0 = min(l["t"] for l in first if l["type"] == "measurement")
    at_first = {l["beacon"] for l in first if l["type"] == "measurement" and l["t"] == t0}
    # fixture row 0: beacon 1 = -25 (too loud), beacon 2 = -115 (too weak), beacon 3 = 100 (not heard)
    assert "UJI01" not in at_first and "UJI02" not in at_first and "UJI03" not in at_first
    assert u.rejected == 2
    rep = json.loads((out / "conversion-report.json").read_text())
    row = next(x for x in rep["units"] if x["unit"] == "p1-c3-M1")
    assert row["rejectedOutOfRange"] == 2 and rep["totals"]["rejectedOutOfRange"] == 2
    total = row["measurements"] + row["notHeard"] + row["rejectedOutOfRange"]
    assert total == 12 * 4, "every value is written, counted as not heard, or counted as rejected"


def test_role_split_campaign_3_calibration_2_evaluation(tmp_path):
    _, _, res = convert_all("uji-ble-db", "uji-like", tmp_path)
    roles = {u.name: u.role for u in res.units}
    assert {n: r for n, r in roles.items() if "-c3-" in n} == {n: "calibration" for n in roles if "-c3-" in n}
    assert {r for n, r in roles.items() if "-c2-" in n} == {"evaluation"}


def test_layout_has_shelves_walls_and_beacons_and_reports_rasterisation_fidelity(tmp_path):
    out, _, res = convert_all("uji-ble-db", "uji-like", tmp_path)
    layout = json.loads((out / "uji-ble-db.layout.json").read_text())
    kinds = [e["type"] for e in layout["elements"]]
    assert kinds.count("shelf") == 2 and kinds.count("wall") == 1 and kinds.count("beacon") == 4
    assert layout["gridSize"] == {"width": 8, "height": 8}
    assert {e["beaconId"] for e in layout["elements"] if e["type"] == "beacon"} == {"UJI01", "UJI02", "UJI03", "UJI04"}
    fid = res.notes["rasterisationFidelity"]
    assert len(fid) == 2 and all(0 <= f["rasterShare"] <= 1 for f in fid)
    narrow = next(f for f in fid if f["widthM"] == 0.5)
    assert narrow["flag"] == "below 0.8"
    assert "rasterisationFidelity" in (out / "conversion-report.json").read_text()


def test_calibration_fit_input_is_unaffected_by_evaluation_rows(tmp_path):
    """Role separation is carried by the units: calibration units never contain evaluation points."""
    _, _, res = convert_all("uji-ble-db", "uji-like", tmp_path)
    pts = {u.role: set() for u in res.units}
    for u in res.units:
        pts[u.role].add(u.truth[0])
    assert pts["calibration"].isdisjoint(pts["evaluation"])


def test_bad_inputs_are_refused_with_exit_2(tmp_path):
    root = copy_fixture("uji-like", tmp_path / "data" / "uji-ble-db")
    (root / "data" / "rss" / "lib_ids.csv").write_text("90300000\n" * 72)
    with pytest.raises(DatasetError) as e:
        cv.run("uji-ble-db", tmp_path / "data", tmp_path / "o", skip_verify=True)
    assert e.value.code == "E_FORMAT" and e.value.exit_code == 2
    root = copy_fixture("uji-like", tmp_path / "d2" / "uji-ble-db")
    (root / "data" / "rss" / "lib_rss.csv").write_text("1,2,3\n")
    with pytest.raises(DatasetError) as e:
        cv.run("uji-ble-db", tmp_path / "d2", tmp_path / "o2", skip_verify=True)
    assert e.value.code == "E_FORMAT"
