"""Candidate mounting positions (design D3): exactly the planner's `generate_candidates`, loaded read-only by path.

The planner modules import each other by bare name (`from layout import ...`). The loader puts the planner directory on
`sys.path` for the import only, removes it and the planner's modules from `sys.modules` afterwards and refuses when a
foreign top-level module `layout` is already loaded. Fallback: a CSV with header `id,x_m,y_m,mount,notes`.
"""
from __future__ import annotations

import csv
import hashlib
import importlib
import json
import sys
from dataclasses import dataclass
from pathlib import Path
from types import SimpleNamespace
from typing import List, Optional, Sequence, Tuple

from .. import scenario as sc
from ..plan_eval import inputs as PI
from ..plan_eval.inputs import PlanBeacon, PlanEvalError
from . import E_NO_CANDIDATES

PLANNER_DIR = sc.REPO_ROOT / "scripts" / "beacon-planner"
PLANNER_MODULES = ("layout", "candidates", "coverage", "rule", "selection")
CSV_HEADER = ("id", "x_m", "y_m", "mount", "notes")
DEFAULT_RULE = sc.REPO_ROOT / "backend/indooro_server/src/main/resources/readiness/coverage-rule.json"


@dataclass(frozen=True)
class Candidate:
    id: int                      # stable index in the list sorted by (x, y, mount)
    x: float
    y: float
    mount: str
    notes: str = ""


@dataclass(frozen=True)
class CandidateSet:
    source: str                  # "planner" or the base name of the CSV
    items: Tuple[Candidate, ...]
    sha256: str
    thinned: bool = False

    def __len__(self) -> int:
        return len(self.items)


def _hash(items: Sequence[Candidate]) -> str:
    text = "\n".join(f"{c.id},{c.x!r},{c.y!r},{c.mount}" for c in items)
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def _sorted(items: Sequence[Candidate]) -> Tuple[Candidate, ...]:
    ordered = sorted(items, key=lambda c: (c.x, c.y, c.mount))
    return tuple(Candidate(i, c.x, c.y, c.mount, c.notes) for i, c in enumerate(ordered))


def load_planner(planner_dir=None) -> SimpleNamespace:
    """Imports the planner modules by path. Raises E_NO_CANDIDATES when that is not possible."""
    pdir = Path(planner_dir) if planner_dir else PLANNER_DIR
    if not (pdir / "candidates.py").is_file() or not (pdir / "layout.py").is_file():
        raise PlanEvalError(E_NO_CANDIDATES, f"planner directory {pdir.name} has no candidates.py and layout.py; give --candidates-csv")
    foreign = sys.modules.get("layout")
    if foreign is not None and Path(getattr(foreign, "__file__", "") or "").resolve().parent != pdir.resolve():
        raise PlanEvalError(E_NO_CANDIDATES, "a different top-level module 'layout' is already loaded; give --candidates-csv")
    before = {n: sys.modules.get(n) for n in PLANNER_MODULES}
    path_entry = str(pdir.resolve())
    sys.path.insert(0, path_entry)
    try:
        for n in PLANNER_MODULES:
            sys.modules.pop(n, None)
        mods = {n: importlib.import_module(n) for n in PLANNER_MODULES}
    except Exception as e:                       # import failure of the planner is a missing candidate source, not a crash
        raise PlanEvalError(E_NO_CANDIDATES, f"cannot load the planner from {pdir.name}: {e}") from e
    finally:
        try:
            sys.path.remove(path_entry)
        except ValueError:
            pass
        for n in PLANNER_MODULES:
            sys.modules.pop(n, None)
            if before[n] is not None:
                sys.modules[n] = before[n]
    return SimpleNamespace(**mods, directory=pdir)


def planner_candidates(layout_path, planner_dir=None) -> CandidateSet:
    p = load_planner(planner_dir)
    try:
        lay = p.layout.load_layout(str(layout_path))
        raw = p.candidates.generate_candidates(lay)
    except Exception as e:
        raise PlanEvalError(E_NO_CANDIDATES, f"the planner cannot read the layout: {e}") from e
    items = _sorted([Candidate(0, float(c.x), float(c.y), c.mount, c.notes) for c in raw])
    if not items:
        raise PlanEvalError(E_NO_CANDIDATES, "the planner produced no candidate positions for this layout")
    return CandidateSet("planner", items, _hash(items))


def csv_candidates(path) -> CandidateSet:
    p = Path(path)
    try:
        rows = list(csv.reader(p.read_text(encoding="utf-8-sig").splitlines()))
    except (OSError, ValueError) as e:
        raise PlanEvalError(E_NO_CANDIDATES, f"cannot read candidates {p.name}: {e}") from e
    if not rows or tuple(h.strip() for h in rows[0]) != CSV_HEADER:
        raise PlanEvalError(E_NO_CANDIDATES, f"{p.name}: header must be {','.join(CSV_HEADER)}")
    raw: List[Candidate] = []
    for row in rows[1:]:
        if not row or not any(c.strip() for c in row):
            continue
        row = (row + [""] * 5)[:5]
        try:
            raw.append(Candidate(0, float(row[1]), float(row[2]), row[3], row[4]))
        except ValueError as e:
            raise PlanEvalError(E_NO_CANDIDATES, f"{p.name}: x or y is not a number in row {row!r}") from e
    if not raw:
        raise PlanEvalError(E_NO_CANDIDATES, f"{p.name} holds no candidate")
    items = _sorted(raw)
    return CandidateSet(p.name, items, _hash(items))


def load_candidates(layout_path, planner_dir=None, candidates_csv=None) -> CandidateSet:
    """Planner first (the default); `--candidates-csv` replaces it, and is the fallback when the planner cannot be loaded."""
    if candidates_csv:
        return csv_candidates(candidates_csv)
    return planner_candidates(layout_path, planner_dir)


def planner_baseline(layout_path, planner_dir=None) -> Tuple[PI.Plan, dict]:
    """The planner run in process with the rule defaults (design D2). Returns (plan, info)."""
    p = load_planner(planner_dir)
    try:
        lay = p.layout.load_layout(str(layout_path))
        rule = p.rule.load_rule(str(DEFAULT_RULE) if DEFAULT_RULE.is_file() else None)
        cands = p.candidates.generate_candidates(lay)
        params = p.selection.PlanParams(radius_m=rule.radius_m, k=rule.min_beacons_per_cell)
        result = p.selection.plan_beacons(lay, rule, params, cands)
    except Exception as e:
        raise PlanEvalError(E_NO_CANDIDATES, f"the planner baseline cannot be computed: {e}") from e
    beacons = tuple(PlanBeacon(i + 1, float(c.x), float(c.y), c.mount, c.notes) for i, c in enumerate(result.beacons))
    text = json.dumps([[b.x, b.y, b.mount] for b in beacons])
    plan = PI.Plan("baseline", "planner (in process)", "planner-run", beacons, hashlib.sha256(text.encode("utf-8")).hexdigest())
    return plan, {"reached": bool(result.reached), "beaconCount": len(beacons), "okShare": float(result.ok_share)}


def snap_to_candidate(cands: CandidateSet, x: float, y: float, exclude: Optional[set] = None) -> Candidate:
    """Nearest candidate (ties: lower index), skipping the ids in `exclude`."""
    best = None
    for c in cands.items:
        if exclude and c.id in exclude:
            continue
        d = (c.x - x) ** 2 + (c.y - y) ** 2
        if best is None or d < best[0] - 1e-12:
            best = (d, c)
    if best is None:
        raise PlanEvalError(E_NO_CANDIDATES, "no unused candidate left to snap to")
    return best[1]
