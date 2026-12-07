"""Writes the profile `sim-default` of channel/profiles/indooro-channel-profiles.json from the sim-lab registry.

``python channel/reference/export_sim_default.py``           regenerate the profile (file written with sorted keys)
``python channel/reference/export_sim_default.py --check``   compare without writing; exit 1 and name the parameters that differ

Needs the sim-lab package: run it with the Python of the sim-lab virtual environment
(`pip install -c tools/sim-lab/constraints.txt -e tools/sim-lab`). Generator side only: estimators never read the profile.
"""
from __future__ import annotations

import argparse
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PROFILES_PATH = os.path.join(os.path.dirname(HERE), "profiles", "indooro-channel-profiles.json")
PROFILE_ID = "sim-default"
MODELLED_TERMS = ["log_distance", "obstacle_per_metre", "obstacle_count", "obstacle_cap", "body_loss", "offsets",
                  "received", "quantize", "shadow_field", "fast_fading", "beacon_offset", "packet_loss", "crowd_shadow", "carry"]
# Registry parameters that carry a common name of the profile schema (the others, e.g. timing and observation, do not).
EXPORTED = ("p1m_dbm", "path_loss_n", "d0_m", "sigma_shadow_db", "d_corr_m", "sigma_fast_db", "obstacle_model",
            "shelf_loss_db", "max_shelf_loss_db", "shelf_loss_db_per_m", "body_loss_db", "device_offset_db",
            "beacon_offset_sigma_db", "loss_base", "sensitivity_dbm",
            # EP-59 crowd group (crowd off: density 0, carry hand)
            "crowd_density_per_100m2", "crowd_loss_db", "crowd_loss_cap_db", "crowd_body_radius_m", "crowd_edge_m",
            "crowd_exclude_radius_m", "carry_mode", "pocket_loss_db")
CROWD_BUSY_ID = "sim-crowd-busy"


def build_profile() -> dict:
    from indooro_sim.params import all_params
    PARAMS = all_params()
    params = {name: PARAMS[name].value for name in EXPORTED}
    classes = ", ".join(f"{n} {PARAMS[n].source_class}" for n in EXPORTED)
    return {
        "id": PROFILE_ID,
        "origin": "simulated",
        "usedBy": ["tools/sim-lab/indooro_sim/signal.py"],
        "sourceClass": "assumption",
        "reason": ("Generated from tools/sim-lab/indooro_sim/params.py. The profile carries the weakest class because "
                   "the parameters differ; per parameter: " + classes + ". See tools/sim-lab/docs/MODEL.md."),
        "modelledTerms": MODELLED_TERMS,
        "params": params,
    }


def build_crowd_busy() -> dict:
    """Profile `sim-crowd-busy`: sim-default with the density of the `busy` crowd profile (the term in use)."""
    import json as _json
    profile = build_profile()
    busy = _json.loads(open(os.path.join(os.path.dirname(os.path.dirname(HERE)), "tools", "sim-lab", "scenarios", "crowd", "busy.json"), encoding="utf-8").read())["params"]
    profile.update({
        "id": CROWD_BUSY_ID,
        "usedBy": ["tools/sim-lab/scenarios/crowd-busy.json"],
        "reason": ("sim-default with the crowd switched on at the density of the `busy` profile (EP-59). Density, radius, edge, exclusion, "
                   "cap are assumptions; crowd_loss_db and pocket_loss_db are literature (lower bound only). Simulated, not a claim about a real store."),
    })
    profile["params"] = {**profile["params"], **busy}
    return profile


def dump(document: dict) -> str:
    return json.dumps(document, indent=1, sort_keys=True) + "\n"


def load() -> dict:
    with open(PROFILES_PATH, encoding="utf-8") as handle:
        return json.load(handle)


def differences(current: dict, generated: dict) -> list[str]:
    """Names of the parameters (or fields) that differ between the committed and the generated profile."""
    out = []
    cp, gp = current.get("params", {}), generated["params"]
    for name in sorted(set(cp) | set(gp)):
        if cp.get(name) != gp.get(name):
            out.append(f"{name}: committed {cp.get(name)!r}, registry {gp.get(name)!r}")
    for key in ("origin", "usedBy", "sourceClass", "reason", "modelledTerms"):
        if current.get(key) != generated[key]:
            out.append(f"{key} differs")
    return out


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n", 1)[0])
    parser.add_argument("--check", action="store_true", help="compare without writing")
    args = parser.parse_args(argv)
    document = load()
    wanted = ((PROFILE_ID, build_profile()), (CROWD_BUSY_ID, build_crowd_busy()))
    if args.check:
        bad = 0
        for pid, generated in wanted:
            current = next((p for p in document["profiles"] if p["id"] == pid), None)
            if current is None:
                print(f"profile {pid} missing")
                bad = 1
                continue
            diffs = differences(current, generated)
            for line in diffs:
                print(f"{pid}: {line}")
            bad |= bool(diffs)
        return 1 if bad else 0
    for pid, generated in wanted:
        if any(p["id"] == pid for p in document["profiles"]):
            document["profiles"] = [generated if p["id"] == pid else p for p in document["profiles"]]
        else:
            document["profiles"].append(generated)
    with open(PROFILES_PATH, "w", encoding="utf-8") as handle:
        handle.write(dump(document))
    return 0


if __name__ == "__main__":
    sys.exit(main())
