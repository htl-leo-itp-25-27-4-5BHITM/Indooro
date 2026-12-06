"""Scenario files `indooro-sim-scenario/1`: load, validate, resolve (design D7).

`declared` changes only what a recording exposes to an estimator (beacon positions, measured power); `world`
changes only the radio and propagation parameters. Unknown keys are errors. The validator here implements the
JSON Schema keywords used by `scenarios/schema/indooro-sim-scenario-1.schema.json` (standard library only, so the
CLI needs no dev dependency); tests cross-check it against `jsonschema`.
"""
from __future__ import annotations

import csv
import json
import math
import re
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

from . import crowd as C
from . import motion as M
from . import params as P
from .layout import StoreGrid, grid_from_layout, plan_beacons_grid

PACKAGE_ROOT = Path(__file__).resolve().parents[1]          # tools/sim-lab
REPO_ROOT = PACKAGE_ROOT.parents[1]
SCENARIO_DIR = PACKAGE_ROOT / "scenarios"
SCHEMA_PATH = SCENARIO_DIR / "schema" / "indooro-sim-scenario-1.schema.json"
BUILTIN_LAYOUTS = {
    "demo-supermarket": REPO_ROOT / "backend/indooro_server/src/main/resources/default-layout.json",
    "testroom": REPO_ROOT / "swift/indooro-EinkaeuferFinal/NavigationFixtures/synthetic/layout-synthetic-testraum.json",
}
PROJECT_UUID = "B5CAA23B-BB89-4040-99D2-FCED3EA4A62B"
DEFAULT_START_EPOCH = 1800000000.0
DEFAULT_GRID_SPACING_M = 8.0


class ScenarioError(ValueError):
    """Invalid input (file, schema, argument): exit code 2. `path` is the JSON path of the offending key."""

    def __init__(self, message: str, path: str = ""):
        super().__init__(f"{path}: {message}" if path else message)
        self.path = path


# ---------------------------------------------------------------- schema validator

def _type_ok(name: str, v: Any) -> bool:
    if name == "object":
        return isinstance(v, dict)
    if name == "array":
        return isinstance(v, list)
    if name == "string":
        return isinstance(v, str)
    if name == "boolean":
        return isinstance(v, bool)
    if name == "integer":
        return isinstance(v, int) and not isinstance(v, bool)
    if name == "number":
        return isinstance(v, (int, float)) and not isinstance(v, bool) and math.isfinite(v)
    if name == "null":
        return v is None
    raise ValueError(name)


def validate_schema(instance: Any, schema: dict, path: str = "", root: Optional[dict] = None) -> List[Tuple[str, str]]:
    """Returns [(json path, message)]; empty when valid."""
    root = root or schema
    errs: List[Tuple[str, str]] = []
    if "const" in schema and instance != schema["const"]:
        errs.append((path, f"must equal {schema['const']!r}"))
    if "enum" in schema and instance not in schema["enum"]:
        errs.append((path, f"must be one of {schema['enum']}"))
    if "type" in schema:
        names = schema["type"] if isinstance(schema["type"], list) else [schema["type"]]
        if not any(_type_ok(n, instance) for n in names):
            return errs + [(path, f"must be of type {'/'.join(names)}")]
    if isinstance(instance, str):
        if "minLength" in schema and len(instance) < schema["minLength"]:
            errs.append((path, "is too short"))
        if "pattern" in schema and not re.search(schema["pattern"], instance):
            errs.append((path, f"does not match {schema['pattern']}"))
    if isinstance(instance, (int, float)) and not isinstance(instance, bool):
        if "minimum" in schema and instance < schema["minimum"]:
            errs.append((path, f"must be >= {schema['minimum']}"))
        if "maximum" in schema and instance > schema["maximum"]:
            errs.append((path, f"must be <= {schema['maximum']}"))
        if "exclusiveMinimum" in schema and instance <= schema["exclusiveMinimum"]:
            errs.append((path, f"must be > {schema['exclusiveMinimum']}"))
    if isinstance(instance, list):
        if "minItems" in schema and len(instance) < schema["minItems"]:
            errs.append((path, f"needs at least {schema['minItems']} items"))
        if "maxItems" in schema and len(instance) > schema["maxItems"]:
            errs.append((path, f"allows at most {schema['maxItems']} items"))
        if "items" in schema:
            for i, item in enumerate(instance):
                errs += validate_schema(item, schema["items"], f"{path}[{i}]", root)
    if isinstance(instance, dict):
        for key in schema.get("required", []):
            if key not in instance:
                errs.append((f"{path}.{key}" if path else key, "is required"))
        props = schema.get("properties", {})
        extra = schema.get("additionalProperties", True)
        for key, value in instance.items():
            sub = f"{path}.{key}" if path else key
            if key in props:
                errs += validate_schema(value, props[key], sub, root)
            elif extra is False:
                errs.append((sub, "unknown key"))
            elif isinstance(extra, dict):
                errs += validate_schema(value, extra, sub, root)
    if "oneOf" in schema:
        matching = sum(1 for s in schema["oneOf"] if not validate_schema(instance, s, path, root))
        if matching != 1:
            errs.append((path, f"must match exactly one alternative ({matching} matched)"))
    for sub_schema in schema.get("allOf", []):
        if "if" in sub_schema:
            if not validate_schema(instance, sub_schema["if"], path, root) and "then" in sub_schema:
                errs += validate_schema(instance, sub_schema["then"], path, root)
        else:
            errs += validate_schema(instance, sub_schema, path, root)
    return errs


def load_schema() -> dict:
    return json.loads(SCHEMA_PATH.read_text(encoding="utf-8"))


def validate_scenario(doc: Any) -> List[Tuple[str, str]]:
    return validate_schema(doc, load_schema())


# ---------------------------------------------------------------- catalogue and files

def catalogue_ids() -> List[str]:
    return sorted(p.stem for p in SCENARIO_DIR.glob("*.json"))


def world_names() -> List[str]:
    return sorted(p.stem for p in (SCENARIO_DIR / "worlds").glob("*.json"))


def load_scenario_file(path: str | Path) -> dict:
    try:
        doc = json.loads(Path(path).read_text(encoding="utf-8"))
    except (OSError, ValueError) as e:
        raise ScenarioError(f"cannot read scenario {path}: {e}") from e
    errs = validate_scenario(doc)
    if errs:
        raise ScenarioError("; ".join(f"{p or '$'} {m}" for p, m in errs), errs[0][0])
    return doc


def load_scenario(ref: str) -> dict:
    """`ref` is a catalogue id or a path to a scenario JSON file."""
    if ref in catalogue_ids():
        return load_scenario_file(SCENARIO_DIR / f"{ref}.json")
    if Path(ref).is_file():
        return load_scenario_file(ref)
    raise ScenarioError(f"unknown scenario {ref!r}; available: {', '.join(catalogue_ids())}")


def load_world(name: str) -> dict:
    path = SCENARIO_DIR / "worlds" / f"{name}.json"
    if not path.is_file():
        raise ScenarioError(f"unknown world {name!r}; available: {', '.join(world_names())}")
    return json.loads(path.read_text(encoding="utf-8"))["params"]


def motion_profile_names() -> List[str]:
    return sorted(p.stem for p in (SCENARIO_DIR / "motion").glob("*.json"))


def load_motion_profile(name: str) -> dict:
    path = SCENARIO_DIR / "motion" / f"{name}.json"
    if not path.is_file():
        raise ScenarioError(f"unknown motion profile {name!r}; available: {', '.join(motion_profile_names())}, off",
                            "motion.profile")
    return json.loads(path.read_text(encoding="utf-8"))["params"]


def resolve_motion(scenario: dict, cli_motion: Optional[str]) -> Optional[M.MotionSpec]:
    """Motion off (None) unless the scenario has a `motion` object or the command line names a profile.
    The command line wins: `off` disables the object, a profile name replaces the object's profile."""
    block = scenario.get("motion")
    if cli_motion == "off" or (cli_motion is None and block is None):
        return None
    block = dict(block or {})
    profile = cli_motion if cli_motion is not None else block.get("profile", "nominal")
    values = load_motion_profile(profile)
    overrides = {k: v for k, v in block.items() if k in P.MOTION_FIELDS}
    try:
        params = P.build_motion({**values, **overrides})
    except ValueError as e:
        raise ScenarioError(str(e), "motion") from e
    zones = tuple(M.Zone(float(z["x"]), float(z["y"]), float(z["w"]), float(z["h"]), float(z.get("biasDeg", 0.0)),
                         float(z.get("extraNoiseDeg", 0.0)), float(z.get("accuracyAddDeg", 0.0)),
                         bool(z.get("invalid", False))) for z in block.get("disturbanceZones", []))
    resets = tuple(sorted(float(e["atS"]) for e in scenario.get("events", []) if e["kind"] == "step_counter_reset"))
    return M.MotionSpec(profile, params, {k: float(v) for k, v in overrides.items()}, bool(block.get("cart", False)),
                        float(block.get("facingBearingDeg", 0.0)), zones, resets)


def crowd_profile_names() -> List[str]:
    return sorted(p.stem for p in (SCENARIO_DIR / "crowd").glob("*.json"))


def load_crowd_profile(name: str) -> dict:
    path = SCENARIO_DIR / "crowd" / f"{name}.json"
    if not path.is_file():
        raise ScenarioError(f"unknown crowd profile {name!r}; allowed: {', '.join(crowd_profile_names())}, off", "crowd.profile")
    return json.loads(path.read_text(encoding="utf-8"))["params"]


CARRY_MODES = ("hand", "pocket")


def resolve_crowd(scenario: dict, cli_crowd: Optional[str], cli_carry: Optional[str]) -> Optional[C.CrowdSpec]:
    """Crowd off (None) unless the scenario has a `crowd` object with density > 0, the command line names a profile, or
    a carry mode other than `hand` is selected (`device.carry`, `--carry`). The command line wins: `--crowd off`
    disables the object, `--crowd PROFILE` replaces its profile, `--carry` replaces `device.carry`."""
    block = dict(scenario.get("crowd") or {})
    carry = cli_carry if cli_carry is not None else scenario.get("device", {}).get("carry", "hand")
    if carry not in CARRY_MODES:
        raise ScenarioError(f"unknown carry mode {carry!r}; allowed: {', '.join(CARRY_MODES)}", "device.carry")
    if cli_crowd == "off":
        block = {}
        profile = "off"
    else:
        profile = cli_crowd if cli_crowd is not None else block.get("profile", "")
    values = load_crowd_profile(profile) if profile and profile != "off" else {}
    overrides = {k: v for k, v in block.items() if k in P.CROWD_FIELDS} if cli_crowd != "off" else {}
    if carry != "hand":
        overrides["carry_mode"] = carry
    try:
        params = P.build_crowd({**values, **overrides})
    except ValueError as e:
        raise ScenarioError(str(e), "crowd") from e
    spec = C.CrowdSpec(profile if profile != "off" else "", params, overrides)
    return spec if spec.active else None


# ---------------------------------------------------------------- resolution

@dataclass
class PlanBeacon:
    id: str
    x: float
    y: float
    minor: int


@dataclass
class Resolved:
    scenario: dict
    layout_id: str
    layout_doc: dict
    grid: StoreGrid
    beacons: List[PlanBeacon]                 # true positions (radio)
    declared: List[dict]                      # [{id, x, y, measuredPower, intervalMs}] (what the estimator is told)
    signal: P.SignalParams
    obs: P.ObservationParams
    device: dict
    events: List[dict]
    start_epoch: float
    world_name: str
    world_overrides: dict = field(default_factory=dict)
    motion: Optional[M.MotionSpec] = None     # None = motion off: no step and heading lines (EP-27)
    crowd: Optional[C.CrowdSpec] = None       # None = crowd and carry off: output unchanged (EP-59)


def _read_layout(ref: Optional[str], block: dict) -> Tuple[str, dict]:
    if ref is None:
        ref = f"builtin:{block['builtin']}" if "builtin" in block else block["file"]
    if ref.startswith("builtin:"):
        name = ref[len("builtin:"):]
        if name not in BUILTIN_LAYOUTS:
            raise ScenarioError(f"unknown built-in layout {name!r}; available: {', '.join(BUILTIN_LAYOUTS)}", "layout")
        path, layout_id = BUILTIN_LAYOUTS[name], name
    else:
        path, layout_id = Path(ref), re.sub(r"[^A-Za-z0-9_.:-]", "-", Path(ref).stem)[:64] or "layout"
    try:
        return layout_id, json.loads(Path(path).read_text(encoding="utf-8"))
    except (OSError, ValueError) as e:
        raise ScenarioError(f"cannot read layout {ref}: {e}", "layout") from e


def _plan(grid: StoreGrid, block: dict, plan_file: Optional[str]) -> List[PlanBeacon]:
    kind = "csv" if plan_file else block.get("plan", "auto")
    if kind == "auto":
        kind = "layout" if grid.beacons else "grid"
    out: List[PlanBeacon] = []
    if kind == "grid":
        for i, (_, x, y) in enumerate(plan_beacons_grid(grid, float(block.get("spacingM", DEFAULT_GRID_SPACING_M))), 1):
            out.append(PlanBeacon(f"SIM{i:02d}", x, y, i))
    elif kind == "layout":
        for i, e in enumerate(grid.beacons, 1):
            out.append(PlanBeacon(f"SIM{i:02d}", float(e["x"]), float(e["y"]), int(e.get("beaconMinor", i))))
    else:  # csv: minor,x_m,y_m,mount,notes
        path = plan_file or block.get("path")
        if not path:
            raise ScenarioError("plan csv needs beacons.path or --plan", "beacons.path")
        try:
            with open(path, newline="", encoding="utf-8") as fh:
                rows = list(csv.DictReader(fh))
            for i, row in enumerate(rows, 1):
                out.append(PlanBeacon(f"SIM{i:02d}", float(row["x_m"]), float(row["y_m"]), int(row["minor"])))
        except (OSError, KeyError, ValueError) as e:
            raise ScenarioError(f"cannot read beacon plan {path}: {e}", "beacons.path") from e
    if "maxCount" in block:
        out = out[:int(block["maxCount"])]
    if not out:
        raise ScenarioError("the beacon plan is empty", "beacons")
    return out


def resolve(scenario: dict, layout: Optional[str] = None, plan: Optional[str] = None,
            world: Optional[str] = None, motion: Optional[str] = None, crowd: Optional[str] = None,
            carry: Optional[str] = None) -> Resolved:
    layout_id, doc = _read_layout(layout, scenario["layout"])
    grid = grid_from_layout(doc, layout_id)
    beacons = _plan(grid, scenario.get("beacons", {}), plan)
    ids = {b.id for b in beacons}
    # world: registry defaults < named world < scenario world
    named = load_world(world) if world else {}
    overrides = {**named, **scenario.get("world", {})}
    device = {"profile": "profile-ios-default", "offsetDb": 0.0, "rangingPeriodS": 1.0, "mode": "ranging",
              **scenario.get("device", {})}
    obs_keys = {k: v for k, v in overrides.items() if k in P.OBSERVATION_FIELDS}
    signal_keys = {k: v for k, v in overrides.items() if k in P.SIGNAL_FIELDS}
    signal = P.build(P.SignalParams, {**signal_keys, "device_offset_db": float(device["offsetDb"])})
    obs = P.build(P.ObservationParams, {**obs_keys, "ranging_period_s": float(device["rangingPeriodS"])})
    declared_block = scenario.get("declared", {})
    offsets = declared_block.get("positionOffsetsM", {})
    deltas = declared_block.get("measuredPowerDeltaDb", {})
    for key in list(offsets) + [k for k in deltas if k != "*"]:
        if key not in ids:
            raise ScenarioError(f"unknown beacon {key!r}; plan has {', '.join(sorted(ids))}",
                                f"declared.{'positionOffsetsM' if key in offsets else 'measuredPowerDeltaDb'}.{key}")
    declared = []
    for b in beacons:
        dx, dy = offsets.get(b.id, (0.0, 0.0))
        delta = float(deltas.get(b.id, deltas.get("*", 0.0)))
        declared.append({"id": b.id, "x": b.x + float(dx), "y": b.y + float(dy),
                         "measuredPower": int(round(signal.p1m_dbm)) + int(round(delta)),
                         "intervalMs": int(round(signal.adv_interval_s * 1000))})
    events = scenario.get("events", [])
    for i, ev in enumerate(events):
        if ev["kind"] != "step_counter_reset" and ev["beacon"] not in ids:
            raise ScenarioError(f"unknown beacon {ev['beacon']!r}", f"events[{i}].beacon")
    return Resolved(scenario, layout_id, doc, grid, beacons, declared, signal, obs, device, list(events),
                    float(scenario.get("startEpoch", DEFAULT_START_EPOCH)), world or "", overrides,
                    resolve_motion(scenario, motion), resolve_crowd(scenario, crowd, carry))
