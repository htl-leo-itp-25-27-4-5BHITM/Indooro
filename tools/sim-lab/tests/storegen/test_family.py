"""Family selection (task 3.3; spec: Structural fingerprint and family selection)."""
from __future__ import annotations

import json

import pytest

from indooro_sim.scenario import validate_schema
from indooro_sim.storegen import archetype as A, fingerprint as F
from indooro_sim.storegen.family import FamilyExhausted, build_family


def arch(*ids):
    return [A.load(i) for i in ids]


def test_threshold_is_honoured_for_every_pair():
    fam = build_family(arch("supermarket"), 6, 100, 0.12)
    m = fam.manifest
    assert len(m["kept"]) == 6 and m["complete"] is True
    mat = m["distanceMatrix"]
    for i in range(6):
        for j in range(6):
            if i != j:
                assert mat[i][j] >= 0.12 and mat[i][j] == mat[j][i]
            else:
                assert mat[i][j] == 0.0
    for i, a in enumerate(fam.stores):
        for b in fam.stores[i + 1:]:
            assert F.distance(a.fingerprint, b.fingerprint) >= 0.12


def test_deterministic():
    a = build_family(arch("supermarket"), 5, 100, 0.12)
    b = build_family(arch("supermarket"), 5, 100, 0.12)
    assert a.manifest_text == b.manifest_text
    assert [s.layout_text for s in a.stores] == [s.layout_text for s in b.stores]


def test_skipped_seeds_are_listed_with_reason():
    fam = build_family(arch("convenience"), 3, 1, 0.2)
    sk = fam.manifest["skipped"]
    assert sk, "a high threshold on one archetype must skip seeds"
    kept_seeds = {k["seed"] for k in fam.manifest["kept"]}
    for s in sk:
        assert s["reason"] in ("NEAR_EXISTING", "NO_FIT") and s["seed"] not in kept_seeds
        if s["reason"] == "NEAR_EXISTING":
            assert s["nearestKeptDistance"] < 0.2 and s["nearestSeed"] in kept_seeds


def test_several_archetypes_in_given_order_per_seed():
    fam = build_family(arch("discounter", "convenience"), 4, 10, 0.05)
    order = [(k["seed"], k["archetype"]) for k in fam.manifest["kept"]] + [(s["seed"], s["archetype"]) for s in fam.manifest["skipped"]]
    examined = sorted(order)
    assert examined[0][0] == 10
    kept = [(k["seed"], k["archetype"]) for k in fam.manifest["kept"]]
    assert kept[0] == (10, "discounter")           # first archetype given comes first
    assert [a["id"] for a in fam.manifest["archetypes"]] == ["discounter", "convenience"]


def test_exhaustion():
    with pytest.raises(FamilyExhausted) as e:
        build_family(arch("supermarket"), 3, 1, 1.0, max_tries=20)
    assert "E_FAMILY_EXHAUSTED" in str(e.value)
    m = e.value.result.manifest
    assert m["complete"] is False and len(m["kept"]) == 1


def test_manifest_validates_against_schema():
    fam = build_family(arch("supermarket", "island-market"), 4, 100, 0.12)
    assert validate_schema(fam.manifest, A.load_schema("family")) == []
    assert fam.manifest["origin"] == "synthetic" and fam.file_name == f"family-{fam.id}.json"
    assert json.loads(fam.manifest_text) == fam.manifest


def test_id_depends_on_request_and_archetype_content():
    a = build_family(arch("supermarket"), 2, 100, 0.12)
    b = build_family(arch("supermarket"), 2, 101, 0.12)
    assert a.id != b.id and a.id.startswith("supermarket-n2-b100-")
