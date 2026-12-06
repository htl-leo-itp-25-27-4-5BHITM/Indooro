"""Calibration: recovery of known parameters on SYNTHETIC static data, leakage guard, report shape, defaults untouched."""
from __future__ import annotations

import hashlib
import json
import math
import subprocess
import sys
from pathlib import Path

import numpy as np
import pytest

pytest.importorskip("scipy")
from dataset_support import copy_fixture, sealed_registry
from indooro_sim import params
from indooro_sim.datasets import DatasetError, calibrate as cal, registry

REPO = registry.SIMLAB_ROOT.parents[1]
SCHEMA = registry.SIMLAB_ROOT / "datasets" / "schema" / "indooro-model-calibration-1.schema.json"
TRUTH = {"p1m": -66.0, "n": 2.4, "sigma": 6.0}


def simlab(*args):
    return subprocess.run([sys.executable, "-m", "indooro_sim.cli", *args], capture_output=True, text=True)


def synth_uji(root: Path, seed=3, n=2.4, sigma=6.0, p1m=-66.0, offsets=(0.0, -3.0, 2.0)):
    """SYNTHETIC UJI-like files generated from the fit's own model (no shelves). Not real data."""
    rng = np.random.default_rng(seed)
    (root / "data" / "rss").mkdir(parents=True)
    (root / "data" / "dep").mkdir(parents=True)
    (root / "data" / "obs").mkdir(parents=True)
    beacons = [(i + 1, float(x), float(y)) for i, (x, y) in enumerate(rng.uniform(0, 20, size=(12, 2)).round(2))]
    pts = [("3", *p) for p in rng.uniform(1, 19, size=(20, 2)).round(2)] + [("2", *p) for p in rng.uniform(1, 19, size=(8, 2)).round(2)]
    rss, crd, ids = [], [], []
    for ph in range(3):
        for camp, x, y in pts:
            for _ in range(6):
                row = []
                for _, bx, by in beacons:
                    d = math.hypot(x - bx, y - by)
                    z = p1m - 10 * n * math.log10(max(d, 0.3)) + offsets[ph] + rng.normal(0, sigma)
                    row.append(100 if (z <= -100 or rng.random() < 0.1) else round(z, 2))
                rss.append(row)
                crd.append((x, y))
                ids.append(f"{ph + 1}0{camp}{len(ids):05d}")
    (root / "data" / "rss" / "lib_rss.csv").write_text("\n".join(",".join(map(str, r)) for r in rss) + "\n")
    (root / "data" / "rss" / "lib_crd.csv").write_text("\n".join(f"{x},{y}" for x, y in crd) + "\n")
    (root / "data" / "rss" / "lib_ids.csv").write_text("\n".join(ids) + "\n")
    (root / "data" / "dep" / "lib.csv").write_text("id,x,y\n" + "\n".join(f"{i},{x},{y}" for i, x, y in beacons) + "\n")
    (root / "data" / "obs" / "lib.csv").write_text("id,x,y,type\n")
    (root / "Readme.txt").write_text("Synthetic test fixture standing in for the archive licence file.\n")
    return root


@pytest.fixture(scope="module")
def synthetic(tmp_path_factory):
    root = synth_uji(tmp_path_factory.mktemp("synth") / "uji-ble-db")
    rep = cal.calibrate_uji(registry.get("uji-ble-db"), root / "data", n_boot=40, seed=11)
    return root, rep


def test_known_parameters_are_recovered_inside_the_interval(synthetic):
    """Scenario: synthetic static dataset with n = 2.4, sigma = 6 and no shelves."""
    _, rep = synthetic
    p = rep["parameters"]
    assert p["n"]["low"] <= TRUTH["n"] <= p["n"]["high"], p["n"]
    assert p["sigma"]["low"] <= TRUTH["sigma"] <= p["sigma"]["high"], p["sigma"]
    assert abs(p["p1m"]["estimate"] - TRUTH["p1m"]) < 1.5, "p1m is reported but its interval is not part of the requirement"
    offs = {o["phone"]: o for o in rep["phoneOffsets"]}
    assert offs["bq Aquaris X5 Plus"]["low"] <= -3.0 <= offs["bq Aquaris X5 Plus"]["high"]
    assert abs(p["n"]["estimate"] - 2.4) < 0.15


def test_fit_is_on_calibration_campaign_only_and_says_so(synthetic):
    _, rep = synthetic
    assert rep["fit"]["campaign"] == "3" and rep["fit"]["evaluationUsedForFit"] is False
    assert rep["detection"]["fitCampaign"] == "3" and rep["detection"]["pDetStrong"]["n"] > 100
    assert rep["origin"] == "external" and "not a measurement by the Indooro team" in rep["label"]


def test_changing_only_evaluation_detections_cannot_change_fitted_parameters(synthetic, tmp_path):
    """Leakage guard: flip detections of campaign-2 rows and refit; every fitted number is identical."""
    root, rep = synthetic
    mod = tmp_path / "uji-ble-db"
    import shutil
    shutil.copytree(root, mod)
    ids = (mod / "data/rss/lib_ids.csv").read_text().split()
    rows = (mod / "data/rss/lib_rss.csv").read_text().splitlines()
    rows = [("100," * 11 + "100") if i[2] == "2" else r for i, r in zip(ids, rows)]
    assert sum(1 for i in ids if i[2] == "2") > 0
    (mod / "data/rss/lib_rss.csv").write_text("\n".join(rows) + "\n")
    rep2 = cal.calibrate_uji(registry.get("uji-ble-db"), mod / "data", n_boot=40, seed=11)
    for key in ("fit", "parameters", "phoneOffsets", "detection", "comparison", "residuals"):
        assert rep[key] == rep2[key], key
    assert rep["staticStd"] != rep2["staticStd"], "only the labelled descriptive statistic may see evaluation rows"
    assert rep2["staticStd"]["descriptive"] is True


def test_comparison_table_has_the_five_rows_with_verdicts(synthetic):
    _, rep = synthetic
    rows = {r["parameter"]: r for r in rep["comparison"]}
    for name in ("path_loss_n", "shelf_loss_per_crossing_db", "total_residual_sigma_db", "loss_base", "device_offset_db"):
        assert name in rows and rows[name]["verdict"] in ("inside", "outside")
    sp = params.SignalParams()
    assert rows["path_loss_n"]["simulatorDefault"] == sp.path_loss_n
    assert rows["total_residual_sigma_db"]["simulatorDefault"] == pytest.approx(math.sqrt(sp.sigma_shadow_db ** 2 + sp.sigma_fast_db ** 2), abs=1e-3)
    assert rows["loss_base"]["simulatorDefault"] == sp.loss_base


def test_report_validates_and_prints_citation_and_licence(synthetic):
    jsonschema = pytest.importorskip("jsonschema")
    _, rep = synthetic
    jsonschema.validate(json.loads(json.dumps(cal._clean(rep))), json.loads(SCHEMA.read_text()))
    md = cal.markdown(rep)
    head = "\n".join(md.splitlines()[:8])
    entry = registry.get("uji-ble-db")
    assert entry["citation"] in head and "CC-BY-4.0" in head
    assert "| `path_loss_n` |" in md and "Caveats" in md and "Android" in md


def test_schema_samples():
    jsonschema = pytest.importorskip("jsonschema")
    schema = json.loads(SCHEMA.read_text())
    base = registry.SIMLAB_ROOT / "datasets" / "schema" / "samples"
    for p in sorted((base / "valid").glob("*.json")):
        jsonschema.validate(json.loads(p.read_text()), schema)
    invalid = sorted((base / "invalid").glob("*.json"))
    assert len(invalid) >= 5
    for p in invalid:
        with pytest.raises(jsonschema.ValidationError):
            jsonschema.validate(json.loads(p.read_text()), schema)


def _digest(*paths):
    return [hashlib.sha256(Path(p).read_bytes()).hexdigest() for p in paths]


def test_calibrate_command_writes_reports_and_leaves_defaults_untouched(tmp_path):
    """Scenario: defaults untouched (file hashes and `git status --porcelain`)."""
    root = synth_uji(tmp_path / "data" / "uji-ble-db")
    reg = sealed_registry(tmp_path, "uji-ble-db", root)
    tracked = [registry.SIMLAB_ROOT / "indooro_sim" / "params.py", registry.SIMLAB_ROOT / "docs" / "MODEL.md"]
    before = _digest(*tracked)
    r = simlab("dataset", "calibrate", "uji-ble-db", "--registry", str(reg), "--data-root", str(tmp_path / "data"), "--out", str(tmp_path / "o"), "--bootstrap", "5")
    assert r.returncode == 0, r.stderr
    assert sorted(r.stdout.split()) == ["uji-ble-db.calibration.json", "uji-ble-db.calibration.md"]
    assert _digest(*tracked) == before
    st = subprocess.run(["git", "-C", str(REPO), "status", "--porcelain", "tools/sim-lab/indooro_sim/params.py", "tools/sim-lab/docs/MODEL.md"],
                        capture_output=True, text=True)
    assert st.stdout == ""
    rep = json.loads((tmp_path / "o" / "uji-ble-db.calibration.json").read_text())
    assert rep["dataset"]["citation"] == registry.get("uji-ble-db")["citation"] and rep["origin"] == "external"


def test_pascacio_report_per_receiver(tmp_path):
    copy_fixture("pascacio-like", tmp_path / "data" / "pascacio-ble-range")
    names, _ = cal.run("pascacio-ble-range", tmp_path / "data", tmp_path / "o", allow_unpinned=True)
    rep = json.loads((tmp_path / "o" / names[0]).read_text())
    assert [r["device"] for r in rep["perReceiver"]] == [1, 2] and rep["p1mSpread"]["receivers"] == 2
    assert all(r["n"] is not None and r["messagesPerSecond"] > 0 for r in rep["perReceiver"])
    md = (tmp_path / "o" / names[1]).read_text()
    assert "NOT transferable to beacons" in md and registry.get("pascacio-ble-range")["citation"] in md


def test_uci_report_detection_rates(tmp_path):
    copy_fixture("uci-like", tmp_path / "data" / "uci-ibeacon-waldo")
    names, _ = cal.run("uci-ibeacon-waldo", tmp_path / "data", tmp_path / "o", allow_unpinned=True)
    rep = json.loads((tmp_path / "o" / names[0]).read_text())
    assert set(rep["detection"]["perCell"]) == {"O01", "O02", "P05"} and 0 < rep["detection"]["rate"] < 1
    assert "path-loss" in rep["fit"]["method"]
    assert registry.get("uci-ibeacon-waldo")["citation"] in (tmp_path / "o" / names[1]).read_text()


def test_missing_calibration_campaign_is_an_error(tmp_path):
    root = synth_uji(tmp_path / "uji-ble-db")
    ids = (root / "data/rss/lib_ids.csv").read_text().split()
    (root / "data/rss/lib_ids.csv").write_text("\n".join(i[:2] + "2" + i[3:] for i in ids) + "\n")
    with pytest.raises(DatasetError) as e:
        cal.calibrate_uji(registry.get("uji-ble-db"), root / "data", n_boot=2)
    assert e.value.code == "E_NO_CALIBRATION_UNITS"


REAL = REPO / "research-data" / "external" / "uji-ble-db" / "data" / "rss" / "lib_rss.csv"
RESULTS = REPO / "docs" / "engineering" / "research" / "beacon-signal" / "uji_library_results.json"


@pytest.mark.dataset
@pytest.mark.skipif(not REAL.exists(), reason="research-data/external/uji-ble-db not present")
def test_real_uji_fit_equals_the_stored_sprint_result():
    """Needs the real files (not available in CI): the moved fit_model reproduces `main_fit` within 1e-6."""
    ids, crd, rss, beacons, rects = cal.load(REAL.parents[1])
    g = cal.Geometry(ids, crd, rss, beacons, rects)
    fit = cal._fit(g, np.where(g.mask("3"))[0])
    stored = json.loads(RESULTS.read_text())["fits"]["calibration_corridor_campaign_truncated_shelfcount"]
    for k in ("p1m", "n", "shelf_db", "sigma"):
        assert fit[k] == pytest.approx(stored[k], abs=1e-6)
