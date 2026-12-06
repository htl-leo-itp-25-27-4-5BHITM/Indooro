"""Registry (spec: Only datasets with a recorded licence are in scope)."""
from __future__ import annotations

import json
import subprocess
import sys

import pytest

from indooro_sim.datasets import DatasetError, registry

REPO = registry.SIMLAB_ROOT.parents[1]
KNOWN = {"uji-ble-db", "pascacio-ble-range", "uci-ibeacon-waldo"}


def simlab(*args):
    return subprocess.run([sys.executable, "-m", "indooro_sim.cli", *args], capture_output=True, text=True)


def test_registry_matches_its_schema():
    jsonschema = pytest.importorskip("jsonschema")
    schema = json.loads(registry.SCHEMA_PATH.read_text(encoding="utf-8"))
    jsonschema.validate(registry.load_registry(), schema)


def test_scope_is_exactly_the_three_datasets():
    assert set(registry.ids()) == KNOWN == set(registry.SCOPE)


def test_every_entry_cites_the_research_note_and_has_the_required_facts():
    note = (REPO / "docs/engineering/research/ble-datasets.md").read_text(encoding="utf-8")
    for e in registry.as_json():
        assert "ble-datasets.md" in e["verifiedIn"]
        assert e["doi"].rsplit("/", 1)[-1].split(".")[-1] in note or e["doi"] in note, "DOI must come from the repository's research note"
        assert e["licence"]["id"] == "CC-BY-4.0" and e["citation"] and e["recordUrl"].startswith("https://")
        assert e["sourceType"] == "rssi"
        for key in ("receiver", "beaconHardware", "motion", "groundTruth", "capabilities", "mappingLimits"):
            assert e[key]


def test_citations_fit_the_recording_schema(recording_schema):
    import re
    pattern = recording_schema["$defs"]["sourceDataset"]["properties"]["citation"]["pattern"]
    url_pattern = recording_schema["$defs"]["sourceDataset"]["properties"]["url"]["pattern"]
    for e in registry.as_json():
        assert re.fullmatch(pattern, e["citation"]), e["id"]
        assert re.fullmatch(url_pattern, e["recordUrl"]), e["id"]


def test_unknown_id_is_refused_with_exit_2_for_every_command(tmp_path):
    for action in ("fetch", "verify", "convert", "calibrate"):
        r = simlab("dataset", action, "baronti-2018")
        assert r.returncode == 2 and "E_DATASET_NOT_IN_SCOPE" in r.stderr, action
    with pytest.raises(DatasetError) as e:
        registry.get("baronti-2018")
    assert e.value.code == "E_DATASET_NOT_IN_SCOPE" and e.value.exit_code == 2


def test_licence_discrepancy_of_uji_is_visible_in_list_json():
    r = simlab("dataset", "list", "--format", "json")
    assert r.returncode == 0
    uji = {e["id"]: e for e in json.loads(r.stdout)}["uji-ble-db"]
    assert uji["licence"]["id"] == "CC-BY-4.0" and '"MIT"' in uji["licence"]["note"]


def test_unpinned_registry_blocks_fetch_with_exit_3():
    r = simlab("dataset", "fetch", "uji-ble-db")
    assert r.returncode == 3 and "E_CHECKSUM_UNPINNED" in r.stderr
