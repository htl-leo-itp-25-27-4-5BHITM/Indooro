"""Motion parameters (EP-27 design D5): registered, ranged, labelled `assumption`; profiles; out-of-range handling."""
from __future__ import annotations

import json
import subprocess
import sys

import pytest

from indooro_sim import params as P
from indooro_sim import scenario as sc

# design D5 table: id -> (unit, nominal, low, high)
D5 = {
    "step_length_m": ("m", 0.72, 0.55, 0.85), "step_length_person_sd": ("relative", 0.06, 0, 0.15),
    "step_length_within_sd": ("relative", 0.05, 0, 0.15), "p_miss": ("prob", 0.03, 0, 0.15),
    "cart_p_miss": ("prob", 0.20, 0.05, 0.50), "false_step_rate_hz": ("1/s", 0, 0, 0.1),
    "step_latency_s": ("s", 0.8, 0.2, 2.0), "step_latency_sd": ("s", 0.2, 0, 0.5),
    "step_report_period_s": ("s", 1.0, 0.5, 3.0), "distance_bias": ("relative", 0, -0.2, 0.2),
    "heading_rate_hz": ("Hz", 5, 1, 10), "heading_lag_s": ("s", 0.5, 0.1, 2.0),
    "heading_bias_sd_deg": ("deg", 8, 0, 25), "heading_drift_sd_deg": ("deg", 4, 0, 10),
    "heading_drift_tau_s": ("s", 30, 5, 120), "heading_noise_sd_deg": ("deg", 3, 0.5, 8),
    "heading_accuracy_base_deg": ("deg", 10, 5, 25), "heading_dropout_prob": ("prob", 0, 0, 0.2),
    "north_offset_deg": ("deg", 0, 0, 360),
}
PROFILES = ["nominal", "pessimistic", "optimistic"]


def test_every_d5_parameter_is_registered_as_assumption():
    assert set(P.MOTION_FIELDS) == set(D5)
    for name, (unit, nominal, low, high) in D5.items():
        s = P.all_params()[name]
        assert (s.unit, s.value, s.low, s.high) == (unit, nominal, low, high), name
        assert s.source_class == "assumption" and s.refs == ("none found",) and s.group == "motion"
        assert getattr(P.MotionParams(), name) == nominal


def test_registry_self_check_covers_motion_and_ble_registry_is_unchanged():
    assert P.check_registry() == []
    assert not set(P.MOTION_FIELDS) & set(P.PARAMS), "world keys of the scenario schema must stay BLE-only"
    assert all(e["group"] in ("signal", "motion", "crowd") for e in P.registry_json())  # crowd: EP-59
    assert {e["name"] for e in P.registry_json() if e["group"] == "motion"} == set(D5)


@pytest.mark.parametrize("name", PROFILES)
def test_profile_files_exist_and_values_lie_inside_ranges(name):
    values = sc.load_motion_profile(name)
    assert set(values) == set(D5)
    for k, v in values.items():
        assert D5[k][2] <= v <= D5[k][3], (name, k, v)
    P.build_motion(values)


def test_profile_directions_and_spec_values():
    nom, pess, opt = (sc.load_motion_profile(n) for n in PROFILES)
    assert nom == {k: D5[k][1] for k in D5}
    assert pess["heading_dropout_prob"] == 0.05 and pess["false_step_rate_hz"] == 0.02
    for k, s in P.MOTION_PARAMS.items():
        if s.bad_end is None:
            continue
        sign = 1 if s.bad_end == "high" else -1          # larger value is worse when bad_end is high
        assert sign * pess[k] >= sign * nom[k] >= sign * opt[k], k


def test_out_of_range_override_names_parameter_and_range():
    scenario = sc.load_scenario("motion-straight")
    scenario["motion"]["p_miss"] = 0.9
    with pytest.raises(sc.ScenarioError) as e:
        sc.resolve(scenario)
    assert "p_miss" in str(e.value) and "0.15" in str(e.value)


def test_cli_exit_code_2_for_out_of_range_and_unknown_motion_key(tmp_path):
    bad = sc.load_scenario("motion-straight")
    bad["motion"]["p_miss"] = 0.9
    f = tmp_path / "bad.json"
    f.write_text(json.dumps(bad), encoding="utf-8")
    r = subprocess.run([sys.executable, "-m", "indooro_sim.cli", "generate", str(f), "--seed", "1", "--out",
                        str(tmp_path / "o")], capture_output=True, text=True)
    assert r.returncode == 2 and "p_miss" in r.stderr
    unknown = sc.load_scenario("motion-straight")
    unknown["motion"]["stride"] = 1
    f.write_text(json.dumps(unknown), encoding="utf-8")
    r = subprocess.run([sys.executable, "-m", "indooro_sim.cli", "generate", str(f), "--seed", "1", "--out",
                        str(tmp_path / "o")], capture_output=True, text=True)
    assert r.returncode == 2 and "stride" in r.stderr
    r = subprocess.run([sys.executable, "-m", "indooro_sim.cli", "validate", str(f)], capture_output=True, text=True)
    assert r.returncode == 2 and "stride" in r.stderr


def test_unknown_profile_is_invalid_input():
    with pytest.raises(sc.ScenarioError) as e:
        sc.resolve(sc.load_scenario("straight"), motion="turbo")
    assert "turbo" in str(e.value) and "nominal" in str(e.value)


def test_model_doc_lists_every_motion_parameter_and_states_the_labels():
    from conftest import SIMLAB_ROOT
    doc = (SIMLAB_ROOT / "docs" / "MODEL.md").read_text(encoding="utf-8")
    for name in D5:
        assert f"| `{name}` |" in doc, name
    section = doc[doc.index("## 7. Motion simulation"):doc.index("## What the simulator cannot represent")]
    assert "simulated" in section and "assumption" in section and "north_offset_deg" in section
    limits = doc[doc.index("## What the simulator cannot represent"):]
    for item in ("raw IMU", "CMPedometer", "magnetic field"):
        assert item in limits

