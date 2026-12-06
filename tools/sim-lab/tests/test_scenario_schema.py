from __future__ import annotations

import json
import subprocess
import sys

import jsonschema
import pytest

from conftest import SIMLAB_ROOT
from indooro_sim import params, scenario

DATA = SIMLAB_ROOT / "tests/data/scenarios"
SCHEMA = scenario.load_schema()


def _valid_doc():
    return json.loads((DATA / "valid-minimal.json").read_text(encoding="utf-8"))


def test_schema_is_a_valid_json_schema():
    jsonschema.Draft202012Validator.check_schema(SCHEMA)


@pytest.mark.parametrize("path", sorted(DATA.glob("valid-*.json")), ids=lambda p: p.name)
def test_valid_samples(path):
    doc = json.loads(path.read_text(encoding="utf-8"))
    assert scenario.validate_scenario(doc) == []
    assert not list(jsonschema.Draft202012Validator(SCHEMA).iter_errors(doc))


@pytest.mark.parametrize("path", sorted(DATA.glob("invalid-*.json")), ids=lambda p: p.name)
def test_invalid_samples_report_the_path(path):
    doc = json.loads(path.read_text(encoding="utf-8"))
    expected = doc.pop("_expectedPath")
    errs = scenario.validate_scenario(doc)
    assert expected in [p for p, _ in errs], errs
    assert list(jsonschema.Draft202012Validator(SCHEMA).iter_errors(doc)), "jsonschema must reject it too"


def test_world_keys_are_exactly_the_registry_minus_device_owned():
    allowed = set(SCHEMA["properties"]["world"]["properties"])
    assert allowed == set(params.PARAMS) - {"device_offset_db", "ranging_period_s"}


def test_catalogue_files_are_valid_for_both_validators():
    v = jsonschema.Draft202012Validator(SCHEMA)
    for sid in scenario.catalogue_ids():
        doc = json.loads((scenario.SCENARIO_DIR / f"{sid}.json").read_text(encoding="utf-8"))
        assert doc["id"] == sid
        assert scenario.validate_scenario(doc) == [] and not list(v.iter_errors(doc))


def test_unknown_key_cli_exit_2_and_path(tmp_path):
    doc = _valid_doc()
    doc["world"] = {"pathLossExp": 2.3}
    f = tmp_path / "bad.json"
    f.write_text(json.dumps(doc))
    r = subprocess.run([sys.executable, "-m", "indooro_sim.cli", "validate", str(f)], capture_output=True, text=True)
    assert r.returncode == 2
    assert "world.pathLossExp" in r.stderr


def test_flaky_event_needs_loss_probability():
    doc = _valid_doc()
    doc["events"] = [{"kind": "beacon_flaky", "beacon": "SIM01", "fromS": 1}]
    assert ("events[0].lossProb", "is required") in scenario.validate_scenario(doc)
