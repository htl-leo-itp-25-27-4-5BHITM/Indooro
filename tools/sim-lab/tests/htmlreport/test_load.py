"""Loader: schema, origin rule, strategy order and style index (task 2.4)."""
from __future__ import annotations

import json

import pytest

from indooro_sim.bench.htmlreport import load as L

from .conftest import FIX, bad_schema, mixed, write


def test_loads_committed_result(sim):
    got = L.load_doc(sim)
    assert got.prov.origin == "simulated" and got.prov.short_text.startswith("SIMULATED | corpus ")
    assert got.strategy_ids == [s["id"] for s in sim["strategies"]]
    assert got.style == {"trilateration": 0, "weightedCentroid": 1}


def test_load_result_from_file():
    assert L.load_result(str(FIX / "result-simulated.json")).doc["suite"] == "smoke"


def test_external_dataset_name(ext):
    got = L.load_doc(ext)
    assert got.prov.origin == "external" and got.prov.dataset == "fixture-dataset"
    assert "fixture-dataset" in got.prov.label_text


def test_unknown_schema_names_the_value(sim):
    with pytest.raises(L.InputError, match="indooro-benchmark-result/2"):
        L.load_doc(bad_schema(sim))


def test_mixed_origins(sim):
    with pytest.raises(L.InputError, match="mixed origins"):
        L.load_doc(mixed(sim))


def test_missing_aggregates(sim):
    del sim["aggregates"]
    with pytest.raises(L.InputError, match="aggregates"):
        L.load_doc(sim)


def test_schema_violation(sim):
    sim["cells"][0]["family"] = "other"
    with pytest.raises(L.InputError, match="schema"):
        L.load_doc(sim)


def test_unknown_origin_and_unreadable(sim, tmp_path):
    sim["origin"] = "guessed"
    with pytest.raises(L.InputError, match="guessed"):
        L.load_doc(sim)
    with pytest.raises(L.InputError, match="cannot read"):
        L.load_result(str(tmp_path / "missing.json"))
    (tmp_path / "bad.json").write_text("{", encoding="utf-8")
    with pytest.raises(L.InputError, match="cannot read"):
        L.load_result(str(tmp_path / "bad.json"))
