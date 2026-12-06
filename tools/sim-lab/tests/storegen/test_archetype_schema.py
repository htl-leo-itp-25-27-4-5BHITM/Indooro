"""Archetype schema, samples and semantic rules (spec: Archetype files are validated, versioned data)."""
from __future__ import annotations

import copy

import pytest

from indooro_sim.storegen import archetype as A

from .conftest import SAMPLES, STOREGEN, read_json

VALID = sorted((SAMPLES / "valid").glob("*.json"))
INVALID = sorted((SAMPLES / "invalid").glob("*.json"))


@pytest.mark.parametrize("path", VALID, ids=lambda p: p.stem)
def test_valid_samples_pass(path):
    assert A.validate(read_json(path)) == []


@pytest.mark.parametrize("path", INVALID, ids=lambda p: p.stem)
def test_invalid_samples_fail(path):
    assert A.validate(read_json(path)) != []


def test_there_are_samples():
    assert len(VALID) >= 2 and len(INVALID) >= 6


def _messages(doc):
    return " | ".join(f"{p}: {m}" for p, m in A.validate(doc))


def test_unknown_key_is_named():
    doc = read_json(SAMPLES / "invalid" / "unknown-key.json")
    assert "shelfColor" in _messages(doc)


def test_lo_greater_hi():
    assert "lo > hi" in _messages(read_json(SAMPLES / "invalid" / "lo-gt-hi.json"))


def test_aisle_width_4_message():
    assert "aisle widths must be 2 or 3 m" in _messages(read_json(SAMPLES / "invalid" / "aisle-width-4.json"))


def test_non_integer_size():
    assert "size.heightM" in _messages(read_json(SAMPLES / "invalid" / "non-integer-size.json"))


def test_missing_field():
    assert "checkouts" in _messages(read_json(SAMPLES / "invalid" / "missing-field.json"))


def test_unknown_pattern():
    assert "pattern" in _messages(read_json(SAMPLES / "invalid" / "unknown-pattern.json"))


def test_parallel_with_two_cross_aisles_is_rejected():
    doc = read_json(SAMPLES / "valid" / "small-parallel.json")
    doc["crossAisles"] = [0, 2]
    assert "crossAisles" in _messages(doc)


def test_the_five_archetypes_exist_and_validate():
    assert A.known_ids() == sorted(A.ARCHETYPE_IDS)
    for aid in A.ARCHETYPE_IDS:
        doc = A.load(aid)
        assert doc["id"] == aid
        assert doc["origin"] == ("demo-layout" if aid == "supermarket" else "assumption")


def test_description_names_the_demo_layout_numbers():
    assert "default-layout.json" in A.load("supermarket")["description"]


def test_unknown_archetype_lists_ids():
    with pytest.raises(A.ArchetypeError) as e:
        A.load("unknown")
    assert "supermarket" in str(e.value) and "island-market" in str(e.value)


def test_hash_is_canonical_and_key_order_independent():
    a = A.load("supermarket")
    b = dict(reversed(list(copy.deepcopy(a).items())))
    assert A.sha256(a) == A.sha256(b)
    assert A.canonical_json({"b": 1, "a": [1, 2]}) == b'{"a":[1,2],"b":1}'
    a2 = copy.deepcopy(a)
    a2["shelfCount"][1] += 1
    assert A.sha256(a2) != A.sha256(a)


def test_schema_files_exist():
    for n in ("archetype", "manifest", "family"):
        assert (STOREGEN / "schema" / f"indooro-storegen-{n}-1.schema.json").is_file()
