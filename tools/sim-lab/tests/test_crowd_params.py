"""Crowd and carry parameters (EP-59 design D5): registered, ranged, classed; profiles; out-of-range handling."""
from __future__ import annotations

import json
import subprocess
import sys

import pytest

from indooro_sim import params as P
from indooro_sim import scenario as sc

# design D5 table: name -> (unit, default, low, high, class)
D5 = {
    "crowd_density_per_100m2": ("1/100 m2", 0.0, 0.0, 6.0, "assumption"),
    "crowd_loss_db": ("dB", 10.0, 10.0, 20.0, "literature"),
    "crowd_loss_cap_db": ("dB", 20.0, 10.0, 30.0, "assumption"),
    "crowd_body_radius_m": ("m", 0.25, 0.15, 0.35, "assumption"),
    "crowd_edge_m": ("m", 0.25, 0.1, 0.5, "assumption"),
    "crowd_exclude_radius_m": ("m", 0.4, 0.2, 0.8, "assumption"),
    "crowd_speed_mean_mps": ("m/s", 0.9, 0.5, 1.4, "assumption"),
    "crowd_speed_sd_mps": ("m/s", 0.2, 0.05, 0.4, "assumption"),
    "crowd_speed_min_mps": ("m/s", 0.4, 0.2, 0.8, "assumption"),
    "crowd_speed_max_mps": ("m/s", 1.5, 1.0, 2.0, "assumption"),
    "crowd_pause_min_s": ("s", 3.0, 0.0, 60.0, "assumption"),
    "crowd_pause_max_s": ("s", 20.0, 0.0, 60.0, "assumption"),
    "carry_mode": ("enum", "hand", "hand", "pocket", "assumption"),
    "pocket_loss_db": ("dB", 10.0, 10.0, 20.0, "literature"),
}
PROFILES = {"light": 0.5, "normal": 1.5, "busy": 3.0}


def test_every_d5_parameter_is_registered_with_unit_range_and_class():
    assert set(P.CROWD_FIELDS) == set(D5)
    for name, (unit, value, low, high, cls) in D5.items():
        s = P.all_params()[name]
        assert (s.unit, s.value, s.low, s.high, s.source_class, s.group) == (unit, value, low, high, cls, "crowd"), name
        assert s.note and getattr(P.CrowdParams(), name) == value
        if not isinstance(value, str):
            assert low <= value <= high


def test_literature_parameters_cite_sections_and_state_read_versus_snippet():
    for name in ("crowd_loss_db", "pocket_loss_db"):
        s = P.CROWD_PARAMS[name]
        assert set(s.refs) == {"lit:[9]", "lit:[3]", "lit:[10]"}
        assert "sections 1.3 and 3a" in s.note and "lower bound" in s.note and "secondary snippets" in s.note
        assert s.cited == ((10.0, 20.0),)
    for name, s in P.CROWD_PARAMS.items():
        if name not in ("crowd_loss_db", "pocket_loss_db"):
            assert s.source_class == "assumption" and s.refs == ("none found",), name


def test_registry_self_check_and_ble_registry_unchanged():
    assert P.check_registry() == []
    assert not set(P.CROWD_FIELDS) & set(P.PARAMS), "world keys of the scenario schema stay BLE-only"
    assert not set(P.CROWD_FIELDS) & set(P.SIGNAL_FIELDS)
    assert {e["name"] for e in P.registry_json() if e["group"] == "crowd"} == set(D5)


@pytest.mark.parametrize("name,density", PROFILES.items())
def test_profile_files_differ_only_in_density(name, density):
    assert sc.load_crowd_profile(name) == {"crowd_density_per_100m2": density}
    assert sc.crowd_profile_names() == sorted(PROFILES)


def test_out_of_range_override_names_parameter():
    scenario = sc.load_scenario("crowd-busy")
    scenario["crowd"]["crowd_loss_db"] = 40
    with pytest.raises(sc.ScenarioError) as e:
        sc.resolve(scenario)
    assert "crowd_loss_db" in str(e.value) and "20" in str(e.value)


def test_unknown_crowd_profile_and_carry_mode_name_allowed_values():
    with pytest.raises(sc.ScenarioError) as e:
        sc.resolve(sc.load_scenario("straight"), crowd="turbo")
    assert "turbo" in str(e.value) and "busy" in str(e.value)
    with pytest.raises(sc.ScenarioError) as e:
        sc.resolve(sc.load_scenario("straight"), carry="jacket")
    assert "hand" in str(e.value) and "pocket" in str(e.value)


def _cli(*args):
    return subprocess.run([sys.executable, "-m", "indooro_sim.cli", *args], capture_output=True, text=True)


def test_cli_exit_code_2_for_out_of_range_unknown_key_and_bad_values(tmp_path):
    bad = sc.load_scenario("crowd-busy")
    bad["crowd"]["crowd_loss_db"] = 40
    f = tmp_path / "bad.json"
    f.write_text(json.dumps(bad), encoding="utf-8")
    r = _cli("generate", str(f), "--seed", "1", "--out", str(tmp_path / "o"))
    assert r.returncode == 2 and "crowd_loss_db" in r.stderr
    unknown = sc.load_scenario("crowd-busy")
    unknown["crowd"]["density"] = 1
    f.write_text(json.dumps(unknown), encoding="utf-8")
    assert _cli("generate", str(f), "--seed", "1", "--out", str(tmp_path / "o")).returncode == 2
    r = _cli("validate", str(f))
    assert r.returncode == 2 and "density" in r.stderr
    r = _cli("generate", "straight", "--seed", "1", "--out", str(tmp_path / "o"), "--carry", "jacket")
    assert r.returncode == 2 and "pocket" in r.stderr and "hand" in r.stderr
    r = _cli("generate", "straight", "--seed", "1", "--out", str(tmp_path / "o"), "--crowd", "turbo")
    assert r.returncode == 2 and "busy" in r.stderr


def test_overrides_must_keep_minimum_below_maximum():
    with pytest.raises(ValueError):
        P.build_crowd({"crowd_pause_min_s": 30.0, "crowd_pause_max_s": 10.0})


def test_model_doc_lists_every_crowd_parameter_and_states_the_labels_and_limits():
    from conftest import SIMLAB_ROOT
    doc = (SIMLAB_ROOT / "docs" / "MODEL.md").read_text(encoding="utf-8")
    for name in D5:
        assert f"| `{name}` |" in doc, name
    section = doc[doc.index("## 8. Crowd and carry shadowing"):doc.index("## What the simulator cannot represent")]
    for needle in ("simulated", "assumption", "lower bound", "secondary", "[10]", "19.2 dB", "crowd_vs_ar1.py"):
        assert needle in section, needle
    limits = doc[doc.index("## What the simulator cannot represent"):].lower()
    for needle in ("planar", "beacon height", "independent random tours", "reflection or diffraction"):
        assert needle in limits, needle
