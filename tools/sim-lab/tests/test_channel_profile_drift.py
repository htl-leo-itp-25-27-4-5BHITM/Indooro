"""`sim-default` of the channel profile file must equal the sim-lab parameter registry (EP-25)."""
from __future__ import annotations

import importlib.util
import json

from conftest import REPO_ROOT

PATH = REPO_ROOT / "channel" / "reference" / "export_sim_default.py"


def _load():
    spec = importlib.util.spec_from_file_location("export_sim_default", PATH)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def test_sim_default_profile_matches_the_registry():
    mod = _load()
    document = json.loads(open(mod.PROFILES_PATH, encoding="utf-8").read())
    current = next(p for p in document["profiles"] if p["id"] == "sim-default")
    assert mod.differences(current, mod.build_profile()) == []


def test_drift_names_the_changed_parameter(monkeypatch):
    from indooro_sim import params
    mod = _load()
    document = json.loads(open(mod.PROFILES_PATH, encoding="utf-8").read())
    current = next(p for p in document["profiles"] if p["id"] == "sim-default")
    changed = params.ParamSpec(**{**params.PARAMS["path_loss_n"].__dict__, "value": 2.4})
    monkeypatch.setitem(params.PARAMS, "path_loss_n", changed)
    diffs = mod.differences(current, mod.build_profile())
    assert any(d.startswith("path_loss_n") for d in diffs)


def test_export_check_exits_zero_on_the_committed_file():
    assert _load().main(["--check"]) == 0


def test_crowd_busy_profile_matches_the_registry_and_the_busy_profile():
    mod = _load()
    document = json.loads(open(mod.PROFILES_PATH, encoding="utf-8").read())
    current = next(p for p in document["profiles"] if p["id"] == "sim-crowd-busy")
    assert mod.differences(current, mod.build_crowd_busy()) == []
    assert current["params"]["crowd_density_per_100m2"] == 3.0 and current["origin"] == "simulated"
    default = next(p for p in document["profiles"] if p["id"] == "sim-default")
    assert default["params"]["crowd_density_per_100m2"] == 0.0 and default["params"]["carry_mode"] == "hand"


def test_drift_names_a_changed_crowd_default(monkeypatch):
    from indooro_sim import params
    mod = _load()
    document = json.loads(open(mod.PROFILES_PATH, encoding="utf-8").read())
    current = next(p for p in document["profiles"] if p["id"] == "sim-default")
    changed = params.ParamSpec(**{**params.CROWD_PARAMS["crowd_loss_db"].__dict__, "value": 12.0})
    monkeypatch.setitem(params.CROWD_PARAMS, "crowd_loss_db", changed)
    assert any(d.startswith("crowd_loss_db") for d in mod.differences(current, mod.build_profile()))
