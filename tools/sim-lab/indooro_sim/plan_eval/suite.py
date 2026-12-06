"""Evaluation suites `plan_eval/suites/*.json` (design D4, D6): scenarios, worlds, seeds, thresholds. All values provisional."""
from __future__ import annotations

import hashlib
import json
from dataclasses import dataclass
from pathlib import Path
from typing import Dict, List, Optional, Sequence, Tuple

from .. import scenario as sc
from . import PLAN_EVAL_ROOT
from .inputs import PlanEvalError

TOUR = "coverage-tour"
SUITE_SCHEMA = "indooro-plan-eval-suite/1"


@dataclass(frozen=True)
class World:
    id: str
    params: dict
    device_offset_db: float
    file: str                 # path relative to the repository root (for the report: no absolute paths)
    sha256: str


@dataclass(frozen=True)
class Suite:
    id: str
    doc: dict
    worlds: Tuple[World, ...]
    scenarios: Tuple[str, ...]
    seeds: Tuple[int, ...]
    strategies: Tuple[str, ...]
    optional_strategies: Tuple[str, ...]
    loo: dict
    hotspot: dict
    bootstrap: dict
    speed_mps: float
    sha256: str

    def world(self, wid: str) -> World:
        return next(w for w in self.worlds if w.id == wid)


def canonical(obj) -> str:
    return json.dumps(obj, sort_keys=True, separators=(",", ":"), ensure_ascii=True)


def _rel(path: Path) -> str:
    try:
        return path.resolve().relative_to(sc.REPO_ROOT).as_posix()
    except ValueError:
        return path.name


def load_suite(ref: str, seeds_limit: Optional[int] = None) -> Suite:
    """`ref` is `default`, `quick` or a path to a suite JSON file."""
    path = PLAN_EVAL_ROOT / "suites" / f"{ref}.json" if (PLAN_EVAL_ROOT / "suites" / f"{ref}.json").is_file() else Path(ref)
    try:
        doc = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError) as e:
        raise PlanEvalError("E_SUITE_UNREADABLE", f"cannot read suite {ref}: {e}") from e
    if doc.get("schema") != SUITE_SCHEMA:
        raise PlanEvalError("E_SUITE_INVALID", f"suite {ref}: schema must be {SUITE_SCHEMA}")
    for key in ("id", "scenarios", "worlds", "seeds", "strategies", "loo", "hotspot", "bootstrap"):
        if key not in doc:
            raise PlanEvalError("E_SUITE_INVALID", f"suite {ref} lacks {key!r}")
    known = set(sc.catalogue_ids()) | {TOUR}
    for s in doc["scenarios"]:
        if s not in known:
            raise PlanEvalError("E_SUITE_INVALID", f"suite {ref}: unknown scenario {s!r}")
    worlds: List[World] = []
    h = hashlib.sha256(canonical({k: v for k, v in doc.items()}).encode("utf-8"))
    for w in doc["worlds"]:
        wp = (path.resolve().parent / w["file"]).resolve()
        try:
            raw = wp.read_bytes()
            wdoc = json.loads(raw.decode("utf-8"))
        except (OSError, ValueError) as e:
            raise PlanEvalError("E_SUITE_INVALID", f"suite {ref}: cannot read world file {w['file']}: {e}") from e
        h.update(f"\nworld/{w['id']}\n".encode("utf-8"))
        h.update(raw)
        worlds.append(World(w["id"], dict(wdoc["params"]), float(wdoc.get("deviceOffsetDb", 0.0)), _rel(wp),
                            hashlib.sha256(raw).hexdigest()))
    loo = doc["loo"]
    ids = {w.id for w in worlds}
    seeds = [int(s) for s in doc["seeds"]]
    if seeds_limit:
        seeds = seeds[:int(seeds_limit)]
    if loo.get("enabled", True) and any(wid not in ids for wid in loo["worlds"]):
        raise PlanEvalError("E_SUITE_INVALID", f"suite {ref}: loo.worlds must be worlds of the suite")
    if loo.get("enabled", True) and (loo["scenario"] not in doc["scenarios"] or not set(loo["seeds"]) <= set(seeds)):
        # the intact baseline of the leave-one-out comparison is taken from the main sweep (same walks)
        loo = {**loo, "enabled": False, "disabledReason": "loo scenario or seeds are not part of the sweep"}
    return Suite(doc["id"], doc, tuple(worlds), tuple(doc["scenarios"]), tuple(seeds), tuple(doc["strategies"]),
                 tuple(doc.get("optionalStrategies", [])), loo, doc["hotspot"], doc["bootstrap"],
                 float(doc.get("speedMps", 1.0)), h.hexdigest())
