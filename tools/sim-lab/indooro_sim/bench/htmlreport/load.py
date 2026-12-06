"""Loads and validates one benchmark result; the only module (with `epochs.py`) that knows the EP-09 field names."""
from __future__ import annotations

import json
from dataclasses import dataclass
from pathlib import Path
from typing import Dict, List, Optional

from . import provenance as P

SCHEMA = "indooro-benchmark-result/1"
REQUIRED = ("schema", "origin", "label", "suite", "corpus", "simlab", "replay", "strategies", "cells", "aggregates", "audit")


class InputError(ValueError):
    """Invalid input (exit 2): the message names the problem."""


@dataclass
class Loaded:
    doc: dict
    prov: P.Provenance
    strategy_ids: List[str]          # order of `strategies[]`
    style: Dict[str, int]            # id -> index in the sorted id list (marker and colour)


def _origins(doc: dict) -> set:
    found = set()
    for key in ("strategies", "cells", "aggregates", "comparisons"):
        for row in doc.get(key) or []:
            if isinstance(row, dict) and "origin" in row:
                found.add(row["origin"])
            runs = row.get("runs") if isinstance(row, dict) else None
            for run in runs if isinstance(runs, list) else []:
                if isinstance(run, dict) and "origin" in run:
                    found.add(run["origin"])
    return found


def dataset_name(doc: dict) -> Optional[str]:
    version = str(doc.get("corpus", {}).get("version", ""))
    parts = version.split("/")
    return parts[1] if doc.get("origin") == "external" and len(parts) > 1 and parts[1] else None


def load_doc(doc: object) -> Loaded:
    if not isinstance(doc, dict):
        raise InputError("the result is not a JSON object")
    schema = doc.get("schema")
    if schema != SCHEMA:
        raise InputError(f"unknown schema {schema!r}; this report reads {SCHEMA}")
    origin = doc.get("origin")
    if origin not in P.ORIGINS:
        raise InputError(f"unknown origin {origin!r}; expected one of {', '.join(P.ORIGINS)}")
    foreign = _origins(doc) - {origin}
    if foreign:
        raise InputError(f"mixed origins: result is {origin!r} but contains {', '.join(sorted(repr(o) for o in foreign))}")
    missing = [k for k in REQUIRED if k not in doc]
    if missing:
        raise InputError(f"result lacks {', '.join(missing)}")
    from ..cli import validate_result
    problems = validate_result(doc)
    if problems:
        raise InputError("result does not conform to the schema: " + "; ".join(problems[:5]))
    ids = [s["id"] for s in doc["strategies"]]
    style = {sid: i for i, sid in enumerate(sorted(ids))}
    prov = P.make(origin, doc["suite"], doc["corpus"]["sha256"], doc["label"], dataset_name(doc))
    return Loaded(doc, prov, ids, style)


def load_result(path: str) -> Loaded:
    try:
        text = Path(path).read_text(encoding="utf-8")
        doc = json.loads(text)
    except (OSError, ValueError) as e:
        raise InputError(f"cannot read result {path}: {e}") from e
    return load_doc(doc)
