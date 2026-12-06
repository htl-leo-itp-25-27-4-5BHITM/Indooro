"""Writer for `indooro-recording/3` files (design D10, capability recording-format).

Field names and nesting follow recording/schema/indooro-recording-3.schema.json (the schema wins). Output is
deterministic: keys sorted, no whitespace, `t`, `x`, `y`, `accuracy` with 3 decimals, RSSI integer, LF line endings,
no absolute path and no generation timestamp. `origin` is always `simulated`.
"""
from __future__ import annotations

import copy
import hashlib
import json
from typing import Any, Dict, List, Sequence

from . import __version__, crowd as crowd_mod, motion
from .params import ObservationParams, SignalParams
from .scenario import PROJECT_UUID, Resolved

GENERATOR = "indooro-sim-lab"
SCHEMA = "indooro-recording/3"


def canonical(obj: Any) -> str:
    return json.dumps(obj, sort_keys=True, separators=(",", ":"), ensure_ascii=True)


def _round_floats(o: Any, ndigits: int = 3) -> Any:
    if isinstance(o, float):
        return round(o, ndigits) + 0.0
    if isinstance(o, dict):
        return {k: _round_floats(v, ndigits) for k, v in o.items()}
    if isinstance(o, list):
        return [_round_floats(v, ndigits) for v in o]
    return o


def dump_line(obj: dict) -> str:
    return canonical(_round_floats(obj))


def resolved_params(r: Resolved) -> dict:
    return {"signal": {k: getattr(r.signal, k) for k in sorted(r.signal.__dataclass_fields__)},
            "observation": {k: getattr(r.obs, k) for k in sorted(r.obs.__dataclass_fields__)}}


def parameter_hash(r: Resolved) -> str:
    """SHA-256 of the canonical JSON of resolved world parameters, declared block, walker spec, events, device and
    package version (the plan and layout enter through `declared` and the resolved beacon positions)."""
    payload = {"params": resolved_params(r), "declared": r.declared, "walker": r.scenario["walker"],
               "events": r.events, "device": r.device, "version": __version__,
               "beacons": [[b.id, b.x, b.y] for b in r.beacons]}
    if r.motion is not None:                  # only when motion is on: motion-free hashes stay as before (EP-27)
        payload["motion"] = motion.spec_json(r.motion)
    if r.crowd is not None:                   # only when crowd or carry is on: other hashes stay as before (EP-59)
        payload["crowd"] = crowd_mod.spec_json(r.crowd)
    return hashlib.sha256(canonical(payload).encode("utf-8")).hexdigest()


def session_line(r: Resolved, seed: int) -> dict:
    return {"type": "session", "t": r.start_epoch, "schema": SCHEMA, "origin": "simulated",
            "receiver": r.device["profile"], "role": "evaluation",
            "source": {"kind": "simulator", "generator": GENERATOR, "version": __version__, "seed": int(seed),
                       "scenarioId": r.scenario["id"], "parameterHash": parameter_hash(r)},
            "environment": {"layoutId": r.layout_id, "beaconCount": len(r.beacons)},
            "beacons": [dict(d) for d in r.declared]}


def layout_line(r: Resolved) -> dict:
    return {"type": "layout", "t": r.start_epoch, "layoutId": r.layout_id, "revision": 1}


def order_lines(lines: Sequence[dict]) -> List[dict]:
    """Sorted by t; ties: truth, heading, step, measurement (design D7), then beacon id (marker truth after continuous)."""
    rank = {"truth": 0, "heading": 1, "step": 2, "measurement": 3}
    return sorted(lines, key=lambda l: (round(l["t"], 6), rank[l["type"]], l.get("beacon", ""),
                                       0 if l.get("kind") == "continuous" else 1))


def recording_text(r: Resolved, seed: int, truth_and_measurements: Sequence[dict]) -> str:
    lines = [session_line(r, seed), layout_line(r)] + order_lines(truth_and_measurements)
    return "\n".join(dump_line(l) for l in lines) + "\n"


def replay_layout(r: Resolved) -> dict:
    """The layout with beacon elements at the DECLARED positions (replay needs it); existing beacons are replaced."""
    doc = copy.deepcopy(r.layout_doc)
    body = doc.get("layout", doc)
    body.pop("exportDate", None)
    doc.pop("exportDate", None)
    elements = [e for e in body.get("elements", []) if not (isinstance(e, dict) and e.get("type") == "beacon")]
    ints = [e["id"] for e in elements if isinstance(e, dict) and isinstance(e.get("id"), int)]
    next_id = (max(ints) if ints else 0) + 1
    by_id = {b.id: b for b in r.beacons}
    for d in r.declared:
        elements.append({"id": next_id, "type": "beacon", "beaconId": d["id"], "beaconUUID": PROJECT_UUID,
                         "beaconMajor": 1, "beaconMinor": by_id[d["id"]].minor, "x": round(d["x"], 3),
                         "y": round(d["y"], 3)})
        next_id += 1
    body["elements"] = elements
    return doc


def layout_text(r: Resolved) -> str:
    return json.dumps(replay_layout(r), sort_keys=True, indent=1, ensure_ascii=False) + "\n"


def world_doc(r: Resolved, seed: int, walk_summary: dict, crowd_model=None) -> dict:
    """Debug and harness-manifest companion: actual positions and resolved parameters. Never an estimator input."""
    doc = {"schema": "indooro-sim-world/1", "origin": "simulated", "note": "simulated data; not an estimator input",
            "scenarioId": r.scenario["id"], "seed": int(seed), "version": __version__,
            "parameterHash": parameter_hash(r), "layoutId": r.layout_id, "worldSet": r.world_name,
            "beaconsActual": [{"id": b.id, "x": b.x, "y": b.y, "minor": b.minor} for b in r.beacons],
            "beaconsDeclared": r.declared, "events": r.events, "device": r.device,
            "parameters": resolved_params(r), "walk": walk_summary}
    if r.motion is not None:
        doc["motion"] = motion.spec_json(r.motion)
    if r.crowd is not None:
        doc["crowd"] = crowd_mod.spec_json(r.crowd, len(crowd_model.agents) if crowd_model is not None else 0,
                                           crowd_model.n_cells if crowd_model is not None else 0)
    return doc


def world_text(r: Resolved, seed: int, walk_summary: dict, crowd_model=None) -> str:
    return json.dumps(_round_floats(world_doc(r, seed, walk_summary, crowd_model), 4), sort_keys=True, indent=1) + "\n"
