"""Factor registry: mapping of a level to scenario overrides, valid ranges, registry links (tasks 1.1)."""
from __future__ import annotations

import json

import pytest

from indooro_sim import cli, params
from indooro_sim.sensitivity import factors as F

BASE = {"schema": "indooro-sim-scenario/1", "id": "x", "layout": {"builtin": "demo-supermarket"},
        "beacons": {"plan": "auto", "spacingM": 8}, "walker": {"kind": "stand"},
        "world": {"p1m_dbm": -65.0, "adv_interval_s": 0.5}}


def test_registry_has_exactly_the_five_factors():
    assert sorted(F.FACTORS) == ["advIntervalS", "beaconSpacingM", "sigmaFastDb", "sigmaShadowDb", "txPowerShiftDb"]


def test_tx_power_follows_shifts_the_world_and_leaves_declared_alone():
    out = F.FACTORS["txPowerShiftDb"].apply(BASE, -6, "follows")
    assert out["world"]["p1m_dbm"] == -71.0
    assert "declared" not in out or "measuredPowerDeltaDb" not in out.get("declared", {})


def test_tx_power_stale_keeps_the_declared_value_at_the_base():
    out = F.FACTORS["txPowerShiftDb"].apply(BASE, -6, "stale")
    assert out["world"]["p1m_dbm"] == -71.0
    assert out["declared"]["measuredPowerDeltaDb"]["*"] == 6.0


def test_tx_power_default_variant_is_follows():
    assert F.FACTORS["txPowerShiftDb"].default_variant == "follows"
    out = F.FACTORS["txPowerShiftDb"].apply(BASE, 3, None)
    assert out["world"]["p1m_dbm"] == -62.0 and "declared" not in out


def test_density_selects_the_grid_plan_with_that_spacing():
    out = F.FACTORS["beaconSpacingM"].apply(BASE, 8.0, None)
    assert out["beacons"] == {"plan": "grid", "spacingM": 8.0}


@pytest.mark.parametrize("fid,key", [("advIntervalS", "adv_interval_s"), ("sigmaShadowDb", "sigma_shadow_db"),
                                     ("sigmaFastDb", "sigma_fast_db")])
def test_world_factors_set_the_world_value(fid, key):
    out = F.FACTORS[fid].apply(BASE, 1.5, None)
    assert out["world"][key] == 1.5


def test_apply_never_mutates_its_input():
    before = json.dumps(BASE, sort_keys=True)
    for fid, f in F.FACTORS.items():
        f.apply(BASE, f.valid_range[0], f.default_variant)
    assert json.dumps(BASE, sort_keys=True) == before


def test_valid_ranges_are_the_documented_hard_limits():
    assert {k: v.valid_range for k, v in F.FACTORS.items()} == {
        "beaconSpacingM": (3.0, 20.0), "txPowerShiftDb": (-20.0, 10.0), "advIntervalS": (0.1, 2.0),
        "sigmaShadowDb": (0.0, 12.0), "sigmaFastDb": (0.0, 8.0)}


def test_every_registry_ref_exists_in_the_parameter_registry(capsys):
    assert cli.main(["describe", "params", "--format", "json"]) == 0
    keys = {r["name"] for r in json.loads(capsys.readouterr().out)}
    assert F.registry_problems(keys) == []
    for f in F.FACTORS.values():
        if f.kind == "world":
            assert f.registry_ref in keys, f.id


def test_registry_drift_names_the_factor():
    keys = set(params.PARAMS) - {"adv_interval_s"}
    problems = F.registry_problems(keys)
    assert len(problems) == 1 and "advIntervalS" in problems[0]


def test_evidence_class_comes_from_the_registry_never_retyped():
    assert F.FACTORS["advIntervalS"].evidence_class() == params.PARAMS["adv_interval_s"].source_class
    assert F.FACTORS["sigmaShadowDb"].evidence_class() == params.PARAMS["sigma_shadow_db"].source_class
    assert F.FACTORS["beaconSpacingM"].evidence_class() == "design choice"


def test_variants_only_for_tx_power():
    assert F.FACTORS["txPowerShiftDb"].variants == ("follows", "stale")
    assert all(f.variants == () for k, f in F.FACTORS.items() if k != "txPowerShiftDb")
