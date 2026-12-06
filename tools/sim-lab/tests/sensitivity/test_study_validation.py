"""Study validation scenarios of the requirement "A study file defines the sweep and is validated before any run" (task 1.4)."""
from __future__ import annotations

import json
from pathlib import Path

from indooro_sim import cli
from indooro_sim.sensitivity import study as ST

SAMPLES = Path(__file__).resolve().parents[2] / "studies" / "schema" / "samples"


def _doc(name="oat-density"):
    return json.loads((SAMPLES / "valid" / f"{name}.json").read_text(encoding="utf-8"))


def _write(tmp_path, doc, name="study.json"):
    p = tmp_path / name
    p.write_text(json.dumps(doc), encoding="utf-8")
    return str(p)


def test_unknown_factor_exits_2_and_lists_the_known_ids(tmp_path, capsys):
    doc = _doc()
    doc["factors"].append({"id": "antennaGainDb", "levels": [1, 2, 3], "baseLevel": 2})
    assert cli.main(["sensitivity", "validate", _write(tmp_path, doc)]) == 2
    err = capsys.readouterr().err
    assert "antennaGainDb" in err
    for known in ("beaconSpacingM", "txPowerShiftDb", "advIntervalS", "sigmaShadowDb", "sigmaFastDb"):
        assert known in err


def test_several_violations_are_reported_together(tmp_path, capsys):
    doc = _doc()
    doc["factors"][0].update(levels=[5, 3, 4], baseLevel=6)
    assert cli.main(["sensitivity", "validate", _write(tmp_path, doc)]) == 2
    err = capsys.readouterr().err
    assert "strictly increasing" in err and "baseLevel" in err


def test_grid_over_three_factors_points_to_oat(tmp_path, capsys):
    doc = json.loads((SAMPLES / "invalid" / "three-factor-grid.json").read_text(encoding="utf-8"))
    assert cli.main(["sensitivity", "validate", _write(tmp_path, doc)]) == 2
    err = capsys.readouterr().err
    assert "exactly two factors" in err and "one-at-a-time" in err


def test_seed_outside_the_reserved_range_names_the_range(tmp_path, capsys):
    doc = _doc()
    doc["seeds"] = [5, 2001]
    assert cli.main(["sensitivity", "validate", _write(tmp_path, doc)]) == 2
    assert "2001 to 2999" in capsys.readouterr().err


def test_level_outside_the_valid_range_and_variant_errors():
    doc = _doc()
    doc["factors"][0]["levels"] = [2, 8, 12]
    doc["factors"][2]["variant"] = "stale"
    text = "\n".join(ST.validate_doc(doc))
    assert "valid range" in text and "variant" in text


def test_unknown_key_layout_world_and_scenario(tmp_path):
    doc = _doc()
    doc["colour"] = 1
    doc["base"]["world"] = "stormy"
    doc["base"]["scenarios"] = ["no-such-scenario"]
    doc["base"]["layouts"] = ["builtin:nowhere"]
    text = "\n".join(ST.validate_doc(doc, base_dir=tmp_path))
    for token in ("colour", "stormy", "no-such-scenario", "builtin:nowhere"):
        assert token in text


def test_valid_study_prints_ok(tmp_path, capsys):
    assert cli.main(["sensitivity", "validate", _write(tmp_path, _doc())]) == 0
    assert "ok" in capsys.readouterr().out


def test_grid_factors_must_be_study_factors():
    doc = _doc("pair-grid")
    doc["design"]["factors"] = ["beaconSpacingM", "sigmaFastDb"]
    assert "sigmaFastDb" in "\n".join(ST.validate_doc(doc))


def test_unreadable_file_is_exit_2(tmp_path, capsys):
    assert cli.main(["sensitivity", "validate", str(tmp_path / "missing.json")]) == 2
    assert "cannot read" in capsys.readouterr().err


def test_study_hash_is_stable_and_changes_with_content(tmp_path):
    a = ST.load_study(_write(tmp_path, _doc()))
    b = ST.load_study(_write(tmp_path, _doc(), "other.json"))
    assert a.sha256 == b.sha256
    doc = _doc()
    doc["seeds"] = [2001]
    assert ST.load_study(_write(tmp_path, doc, "third.json")).sha256 != a.sha256


def test_every_committed_study_validates():
    paths = sorted((Path(__file__).resolve().parents[2] / "studies").glob("*.json"))
    assert paths, "committed studies exist (task 5.1)"
    for p in paths:
        ST.load_study(p)
