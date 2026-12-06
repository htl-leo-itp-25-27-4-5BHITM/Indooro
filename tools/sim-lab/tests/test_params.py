from __future__ import annotations

import dataclasses

import pytest

from indooro_sim import params, scenario


def test_registry_self_check_passes():
    assert params.check_registry() == []


def test_literature_default_outside_cited_range_is_named(monkeypatch):
    bad = dataclasses.replace(params.PARAMS["path_loss_n"], value=3.5, high=4.0)
    monkeypatch.setitem(params.PARAMS, "path_loss_n", bad)
    problems = params.check_registry()
    assert any(p.startswith("path_loss_n:") and "cited range" in p for p in problems)


def test_every_entry_complete():
    for e in params.registry_json():
        assert e["value"] is not None and e["unit"] and e["low"] is not None and e["high"] is not None
        assert e["sourceClass"] in ("literature", "external_data", "assumption")
        assert e["refs"]


def test_dataclass_defaults_come_from_registry():
    s, o = params.SignalParams(), params.ObservationParams()
    for name in params.SIGNAL_FIELDS:
        assert getattr(s, name) == params.PARAMS[name].value
    for name in params.OBSERVATION_FIELDS:
        assert getattr(o, name) == params.PARAMS[name].value


def test_unknown_override_is_rejected():
    with pytest.raises(KeyError):
        params.build(params.SignalParams, {"pathLossExp": 2.0})
