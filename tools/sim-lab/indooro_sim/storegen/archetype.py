"""Archetype files `indooro-storegen-archetype/1`: load, validate, hash (design D2).

Plain JSON, unknown keys are errors, all geometry in whole metres. The JSON Schema in
`storegen/schema/` is checked with the stdlib validator of `indooro_sim.scenario`; the cross-field rules the
schema cannot express live in `semantic_errors`.
"""
from __future__ import annotations

import hashlib
import json
from pathlib import Path
from typing import Any, List, Tuple

from ..scenario import validate_schema

PACKAGE_ROOT = Path(__file__).resolve().parents[2]            # tools/sim-lab
STOREGEN_DIR = PACKAGE_ROOT / "storegen"
ARCHETYPE_DIR = STOREGEN_DIR / "archetypes"
SCHEMA_DIR = STOREGEN_DIR / "schema"
ARCHETYPE_IDS = ("convenience", "discounter", "supermarket", "large-store", "island-market")

RANGE_KEYS = ("aisleWidthM", "crossAisleWidthM", "blockDepthM", "blockLengthM", "crossAisles", "frontZoneDepthM",
              "backZoneDepthM", "shelfCount")


class ArchetypeError(ValueError):
    """Invalid archetype input (CLI exit code 2). `problems` holds (json path, message)."""

    def __init__(self, message: str, problems: List[Tuple[str, str]] | None = None) -> None:
        super().__init__(message)
        self.problems = problems or []


def load_schema(name: str = "archetype") -> dict:
    return json.loads((SCHEMA_DIR / f"indooro-storegen-{name}-1.schema.json").read_text(encoding="utf-8"))


def canonical_json(doc: Any) -> bytes:
    """Sorted keys, no whitespace: the byte form that is hashed."""
    return json.dumps(doc, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode("utf-8")


def sha256(doc: Any) -> str:
    return hashlib.sha256(canonical_json(doc)).hexdigest()


def semantic_errors(doc: dict) -> List[Tuple[str, str]]:
    errs: List[Tuple[str, str]] = []

    def pair(path: str, value: Any) -> None:
        if isinstance(value, list) and len(value) == 2 and value[0] > value[1]:
            errs.append((path, f"range has lo > hi ({value[0]} > {value[1]})"))

    for key in RANGE_KEYS:
        pair(key, doc.get(key))
    for key in ("size", "entrance", "checkouts", "wallShelving"):
        sub = doc.get(key)
        if isinstance(sub, dict):
            for k, v in sub.items():
                if k not in ("position", "probability"):
                    pair(f"{key}.{k}", v)
    if errs:
        return errs
    back = doc.get("backZoneDepthM")
    if back and back[0] == 1:
        errs.append(("backZoneDepthM", "a 1 m band is not an aisle; use 0 or at least 2"))
    if doc.get("pattern") == "parallel" and doc.get("crossAisles", [0, 0])[1] > 1:
        errs.append(("crossAisles", "pattern parallel allows at most 1 cross aisle"))
    co = doc.get("checkouts")
    front = doc.get("frontZoneDepthM")
    if co and front and front[0] < co["depthM"][1] + 2:
        errs.append(("frontZoneDepthM", "front zone must be at least the deepest checkout plus 2 m"))
    ent = doc.get("entrance")
    if ent and front and front[0] < ent["depthM"][1]:
        errs.append(("frontZoneDepthM", "front zone must hold the entrance depth"))
    return errs


def validate(doc: Any) -> List[Tuple[str, str]]:
    """Returns [(json path, message)]; empty when valid."""
    errs = validate_schema(doc, load_schema())
    fixed: List[Tuple[str, str]] = []
    for path, message in errs:
        if path.split("[")[0] in ("aisleWidthM", "crossAisleWidthM") and message.startswith("must be"):
            message = "aisle widths must be 2 or 3 m"
        fixed.append((path, message))
    if fixed:
        return fixed
    return semantic_errors(doc)


def _read(path: Path) -> dict:
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError) as e:
        raise ArchetypeError(f"cannot read archetype {path.name}: {e}") from e


def known_ids() -> List[str]:
    return sorted(p.stem for p in ARCHETYPE_DIR.glob("*.json"))


def load(ref: str | Path) -> dict:
    """`ref` is a catalogue id or a path to an archetype file. Raises ArchetypeError (exit 2) when invalid."""
    text = str(ref)
    if text in known_ids():
        path = ARCHETYPE_DIR / f"{text}.json"
    elif Path(text).is_file():
        path = Path(text)
    else:
        raise ArchetypeError(f"unknown archetype {text!r}; known ids: {', '.join(known_ids())}")
    doc = _read(path)
    problems = validate(doc)
    if problems:
        raise ArchetypeError(f"invalid archetype {path.name}: " + "; ".join(f"{p or '$'}: {m}" for p, m in problems),
                             problems)
    return doc
