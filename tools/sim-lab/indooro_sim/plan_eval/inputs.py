"""Plan inputs (design D2): planner CSV, Lab export CSV, layout JSON with beacon elements.

Files are read, never written. Errors carry a message code and map to exit code 2.
"""
from __future__ import annotations

import csv
import hashlib
import json
import math
import re
from dataclasses import dataclass
from pathlib import Path
from typing import List, Optional, Sequence, Tuple

PLANNER_HEADER = ("minor", "x_m", "y_m", "mount", "notes")
LAB_HEADER = ("minor", "x_le", "y_le", "mount", "notes")
MIN_BEACONS_WALKING = 3
PLAN_ID_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$")


def default_plan_id(path) -> str:
    """File stem with every character outside `[A-Za-z0-9_.-]` replaced by `-` (ids are used in output file names)."""
    stem = re.sub(r"[^A-Za-z0-9_.-]", "-", Path(path).stem).strip("-.") or "plan"
    return stem[:64]


class PlanEvalError(ValueError):
    """Invalid input (exit code 2). `code` is the message code, e.g. `E_PLAN_OUTSIDE_LAYOUT`."""

    def __init__(self, code: str, message: str):
        super().__init__(f"{code}: {message}")
        self.code = code


@dataclass(frozen=True)
class PlanBeacon:
    minor: int
    x: float
    y: float
    mount: str = ""
    notes: str = ""


@dataclass(frozen=True)
class Plan:
    id: str
    file: str                        # base name only (reports carry no absolute paths)
    kind: str                        # planner-csv | lab-csv | layout
    beacons: Tuple[PlanBeacon, ...]
    sha256: str


@dataclass(frozen=True)
class Layout:
    file: str
    path: str
    doc: dict
    sha256: str
    width: int
    height: int


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def load_layout(path) -> Layout:
    p = Path(path)
    try:
        raw = p.read_bytes()
        doc = json.loads(raw.decode("utf-8"))
    except (OSError, ValueError) as e:
        raise PlanEvalError("E_LAYOUT_UNREADABLE", f"cannot read layout {p.name}: {e}") from e
    inner = doc.get("layout", doc) if isinstance(doc, dict) else None
    grid = inner.get("gridSize") if isinstance(inner, dict) else None
    try:
        width, height = int(grid["width"]), int(grid["height"])
        if width < 1 or height < 1:
            raise ValueError
    except (TypeError, KeyError, ValueError) as e:
        raise PlanEvalError("E_LAYOUT_UNREADABLE", f"layout {p.name} has no usable gridSize") from e
    return Layout(p.name, str(p), inner, sha256_bytes(raw), width, height)


def _number(value: str, what: str, name: str) -> float:
    try:
        v = float(value)
    except (TypeError, ValueError) as e:
        raise PlanEvalError("E_PLAN_UNREADABLE", f"{name}: {what} is not a number: {value!r}") from e
    if not math.isfinite(v):
        raise PlanEvalError("E_PLAN_UNREADABLE", f"{name}: {what} is not finite")
    return v


def load_plan(path, plan_id: Optional[str] = None) -> Plan:
    p = Path(path)
    try:
        raw = p.read_bytes()
        rows = list(csv.reader(raw.decode("utf-8-sig").splitlines()))
    except (OSError, ValueError) as e:
        raise PlanEvalError("E_PLAN_UNREADABLE", f"cannot read plan {p.name}: {e}") from e
    header = tuple(h.strip() for h in rows[0]) if rows else ()
    if header == PLANNER_HEADER:
        kind = "planner-csv"
    elif header == LAB_HEADER:
        kind = "lab-csv"
    else:
        raise PlanEvalError("E_PLAN_HEADER", f"{p.name}: header must be {','.join(PLANNER_HEADER)} or {','.join(LAB_HEADER)}")
    beacons: List[PlanBeacon] = []
    for row in rows[1:]:
        if not row or not any(c.strip() for c in row):
            continue
        row = (row + [""] * 5)[:5]
        try:
            minor = int(row[0])
        except ValueError as e:
            raise PlanEvalError("E_PLAN_UNREADABLE", f"{p.name}: minor is not an integer: {row[0]!r}") from e
        beacons.append(PlanBeacon(minor, _number(row[1], "x", p.name), _number(row[2], "y", p.name), row[3], row[4]))
    return Plan(plan_id or default_plan_id(p), p.name, kind, tuple(beacons), sha256_bytes(raw))


def load_plan_layout(path, plan_id: Optional[str] = None) -> Plan:
    p = Path(path)
    layout = load_layout(p)
    beacons: List[PlanBeacon] = []
    for e in layout.doc.get("elements", []):
        if isinstance(e, dict) and e.get("type") == "beacon":
            order = len(beacons) + 1
            minor = e.get("beaconMinor")
            try:
                beacons.append(PlanBeacon(int(minor) if minor is not None else order, float(e["x"]), float(e["y"]),
                                          str(e.get("mount", "")), ""))
            except (KeyError, TypeError, ValueError) as ex:
                raise PlanEvalError("E_PLAN_UNREADABLE", f"{p.name}: beacon element without usable x, y or minor") from ex
    return Plan(plan_id or default_plan_id(p), p.name, "layout", tuple(beacons), layout.sha256)


def load_plans(plan_files: Sequence, layout_files: Sequence, ids: Sequence[str]) -> List[Plan]:
    """`--plan` files first, then `--plan-layout` files; `ids` name them in that order, the rest use the file stem."""
    sources = [(p, False) for p in plan_files] + [(p, True) for p in layout_files]
    if not sources:
        raise PlanEvalError("E_PLAN_NONE", "give at least one --plan or --plan-layout")
    if len(ids) > len(sources):
        raise PlanEvalError("E_PLAN_ID", "more --plan-id values than plans")
    plans: List[Plan] = []
    for i, (p, is_layout) in enumerate(sources):
        pid = ids[i] if i < len(ids) else None
        if pid is not None and not PLAN_ID_RE.match(pid):
            raise PlanEvalError("E_PLAN_ID", f"plan id {pid!r} must match {PLAN_ID_RE.pattern}")
        plans.append(load_plan_layout(p, pid) if is_layout else load_plan(p, pid))
    seen = set()
    for plan in plans:
        if plan.id in seen:
            raise PlanEvalError("E_PLAN_DUPLICATE_PLAN_ID", f"duplicate plan id {plan.id!r}; name them with --plan-id")
        seen.add(plan.id)
    return plans


def validate_plan(plan: Plan, layout: Layout) -> List[str]:
    """Raises on invalid input; returns warning codes (positions on shelves are fine: the planner mounts there)."""
    minors = set()
    for b in plan.beacons:
        if b.minor in minors:
            raise PlanEvalError("E_PLAN_DUPLICATE_ID", f"plan {plan.id}: duplicate minor {b.minor}")
        minors.add(b.minor)
        if not (0.0 <= b.x <= layout.width and 0.0 <= b.y <= layout.height):
            raise PlanEvalError("E_PLAN_OUTSIDE_LAYOUT",
                                f"plan {plan.id}: beacon minor {b.minor} at ({b.x:g}, {b.y:g}) is outside {layout.width} x {layout.height}")
    if not plan.beacons:
        raise PlanEvalError("E_PLAN_UNREADABLE", f"plan {plan.id} has no beacons")
    return ["W_TOO_FEW_BEACONS"] if len(plan.beacons) < MIN_BEACONS_WALKING else []


def write_normalised_csv(plan: Plan, path) -> None:
    """Planner-format copy (the simulator reads `x_m,y_m`); written into the work directory, never next to the input."""
    with open(path, "w", newline="", encoding="utf-8") as fh:
        w = csv.writer(fh, lineterminator="\n")
        w.writerow(PLANNER_HEADER)
        for b in plan.beacons:
            w.writerow([b.minor, repr(b.x), repr(b.y), b.mount, b.notes])
