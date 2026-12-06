"""Committed fixtures are current and clean (task 4.3; spec: Committed fixtures are current, No real names)."""
from __future__ import annotations

import re

import pytest

from indooro_sim.storegen import archetype as A, validate as V
from indooro_sim.storegen.store import make_store

from .conftest import STOREGEN, SIMLAB_ROOT, read_json

FIXTURES = STOREGEN / "fixtures"
DENY = [w.strip() for w in (SIMLAB_ROOT / "tests/storegen/deny_list.txt").read_text(encoding="utf-8").splitlines()
        if w.strip() and not w.startswith("#")]


@pytest.mark.parametrize("aid", A.ARCHETYPE_IDS)
def test_regeneration_equals_committed_bytes(aid):
    s = make_store(A.load(aid), 1)
    assert (FIXTURES / f"{aid}-seed1.layout.json").read_bytes() == s.layout_text.encode("utf-8")
    assert (FIXTURES / f"{aid}-seed1.storegen.json").read_bytes() == s.manifest_text.encode("utf-8")


def test_exactly_the_expected_files_are_committed():
    assert sorted(p.name for p in FIXTURES.iterdir()) == sorted(
        f"{a}-seed1.{k}.json" for a in A.ARCHETYPE_IDS for k in ("layout", "storegen"))


@pytest.mark.parametrize("aid", A.ARCHETYPE_IDS)
def test_fixture_validates_and_is_labelled(aid):
    lay = read_json(FIXTURES / f"{aid}-seed1.layout.json")
    assert V.check(lay, A.load(aid)) == []
    assert lay["shopName"].startswith("SYNTHETISCH") and lay["shopName"].endswith("(keine Messung)")
    assert read_json(FIXTURES / f"{aid}-seed1.storegen.json")["origin"] == "synthetic"


def test_deny_list_scan():
    assert "SparSupermarkt_Posttrasse" in DENY
    for p in FIXTURES.iterdir():
        text = p.read_text(encoding="utf-8")
        for word in DENY:
            assert not re.search(r"(?<![A-Za-z])" + re.escape(word) + r"(?![A-Za-z])", text, re.I), (p.name, word)
