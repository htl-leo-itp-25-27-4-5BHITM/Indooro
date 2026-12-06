"""Generation: determinism, element rules, labels (spec: Generation is deterministic; Generated layouts use only
the existing layout format; Generated stores are labelled synthetic)."""
from __future__ import annotations

import copy
import json
import re
import time

import pytest

from indooro_sim.storegen import archetype as A
from indooro_sim.storegen.store import make_store

SAFE = 9007199254740991


def _gen(aid, seed):
    return make_store(A.load(aid), seed)


@pytest.mark.parametrize("aid", A.ARCHETYPE_IDS)
def test_same_input_gives_identical_bytes(aid):
    a, b = _gen(aid, 7), _gen(aid, 7)
    assert a.layout_text == b.layout_text and a.manifest_text == b.manifest_text
    assert a.layout_sha256 == b.layout_sha256


def test_seed_changes_the_store():
    assert _gen("supermarket", 7).layout_sha256 != _gen("supermarket", 8).layout_sha256


def test_other_archetype_id_changes_the_store():
    arch = A.load("supermarket")
    other = copy.deepcopy(arch)
    other["id"] = "supermarket-b"
    assert make_store(arch, 7).layout_sha256 != make_store(other, 7).layout_sha256


def test_wall_clock_is_never_read(monkeypatch):
    def boom(*_a, **_k):
        raise AssertionError("wall clock read")
    monkeypatch.setattr(time, "time", boom)
    monkeypatch.setattr(time, "time_ns", boom)
    _gen("large-store", 3)


@pytest.mark.parametrize("aid", A.ARCHETYPE_IDS)
def test_element_rules(aid):
    for seed in range(1, 6):
        s = _gen(aid, seed)
        lay = s.layout
        assert set(lay) == {"shopName", "gridSize", "exportDate", "elements"}
        assert lay["exportDate"] == "2026-01-01T00:00:00.000Z"
        assert {e["type"] for e in lay["elements"]} <= {"shelf", "checkout", "entrance"}
        ids = [e["id"] for e in lay["elements"]]
        assert len(set(ids)) == len(ids) and all(isinstance(i, int) and 0 < i <= SAFE for i in ids)
        cats = [e["category"] for e in lay["elements"] if e["type"] == "shelf"]
        assert len(set(cats)) == len(cats)
        for e in lay["elements"]:
            for k in ("x", "y", "width", "height"):
                assert type(e[k]) is int
            assert 0 <= e["x"] and e["x"] + e["width"] <= lay["gridSize"]["width"]
            assert 0 <= e["y"] and e["y"] + e["height"] <= lay["gridSize"]["height"]
            if e["type"] == "shelf":
                assert re.fullmatch(r"[1-9]\d{0,3}/[1-9]\d{0,2}", e["category"])
                assert e["meter"] == int(e["category"].split("/")[1])
            for forbidden in ("layoutCode", "productPositions", "boundary", "beaconId"):
                assert forbidden not in e
        assert type(lay["gridSize"]["width"]) is int and type(lay["gridSize"]["height"]) is int
        assert len(s.layout_text.encode()) < 1_048_576 and len(lay["elements"]) <= 5000


def test_labels_and_manifest():
    s = _gen("supermarket", 7)
    name = s.layout["shopName"]
    assert name.startswith("SYNTHETISCH") and name.endswith("(keine Messung)")
    m = s.manifest
    assert m["origin"] == "synthetic" and m["schema"] == "indooro-storegen-manifest/1"
    assert m["archetype"]["sha256"] == A.sha256(A.load("supermarket"))
    assert m["layoutSha256"] == s.layout_sha256 and m["seed"] == 7 and m["findings"] == []
    assert "not measured" in m["label"] and m["fingerprint"]["shelfCount"] > 0


def test_manifest_validates_against_schema():
    from indooro_sim.scenario import validate_schema
    for aid in A.ARCHETYPE_IDS:
        assert validate_schema(_gen(aid, 2).manifest, A.load_schema("manifest")) == []


def test_manifest_holds_no_absolute_path_or_timestamp():
    text = _gen("discounter", 4).manifest_text
    for value in re.findall(r'"((?:[^"\\]|\\.)*)"', text):
        assert not value.startswith("/") and not re.match(r"^[A-Za-z]:\\", value)
        assert "/home/" not in value and "/tmp" not in value
    assert not re.search(r"\d{4}-\d{2}-\d{2}T", text)


def test_both_orientations_occur_for_either():
    kinds = set()
    for seed in range(1, 15):
        kinds.add(_gen("large-store", seed).manifest["resolved"]["orientation"])
    assert kinds == {"vertical", "horizontal"}


def test_layout_text_format():
    t = _gen("convenience", 1).layout_text
    assert t.endswith("}\n") and not t.endswith("\n\n")
    assert json.loads(t)["gridSize"]["width"] >= 12
