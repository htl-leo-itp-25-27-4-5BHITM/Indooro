"""Structural fingerprint and distance (design D5).

Computed from the derived spatial model of the layout only (`indooro_sim.spatial.derive`), never from the
generator's own parameters, so it works on the demo layout and on any other layout.
"""
from __future__ import annotations

from collections import deque
from typing import Dict, Optional

from .. import spatial

FEATURES = ("walkableCells", "shelfCount", "verticalAisles", "horizontalAisles", "aisleWidthMean", "aisleWidthMax",
            "aisleLengthMean", "aisleLengthMax", "deadEndAisles", "meanEntranceToShelfSteps",
            "maxEntranceToShelfSteps", "checkoutCount", "aspectRatio")

# Scale s_i per feature: a difference of s_i or more counts as "completely different" (the term is capped at 1).
# A documented choice of the order of magnitude of a feature across the five archetypes, not data.
SCALE: Dict[str, float] = {
    "walkableCells": 2000.0, "shelfCount": 60.0, "verticalAisles": 30.0, "horizontalAisles": 30.0,
    "aisleWidthMean": 1.0, "aisleWidthMax": 1.0, "aisleLengthMean": 20.0, "aisleLengthMax": 40.0,
    "deadEndAisles": 10.0, "meanEntranceToShelfSteps": 30.0, "maxEntranceToShelfSteps": 60.0,
    "checkoutCount": 6.0, "aspectRatio": 1.0,
}


def _round(v: float) -> float:
    return round(float(v), 4)


def _is_dead_end(aisle: dict, walkable: set) -> bool:
    """An aisle is a dead end when all cells of one of its two end rows (columns for horizontal aisles) have a
    blocked or outside neighbour in the aisle direction."""
    cells = [(x, y) for (y, x0, x1) in aisle["runs"] for x in range(x0, x1 + 1)]
    if aisle["orientation"] == "vertical":
        ys = [c[1] for c in cells]
        lo, hi = min(ys), max(ys)
        ends = (([(x, y - 1) for (x, y) in cells if y == lo]), ([(x, y + 1) for (x, y) in cells if y == hi]))
    else:
        xs = [c[0] for c in cells]
        lo, hi = min(xs), max(xs)
        ends = (([(x - 1, y) for (x, y) in cells if x == lo]), ([(x + 1, y) for (x, y) in cells if x == hi]))
    return any(all(c not in walkable for c in end) for end in ends)


def compute(layout: dict, model: Optional[dict] = None) -> Dict[str, float]:
    model = model if model is not None else spatial.derive(layout)
    cols, rows = model["grid"]["cols"], model["grid"]["rows"]
    walkable = {(x, y) for y, row in enumerate(model["blockedRows"]) for x, ch in enumerate(row) if ch == "."}
    aisles = model["aisles"]
    elements = layout.get("elements", []) if isinstance(layout, dict) else []
    vertical = [a for a in aisles if a["orientation"] == "vertical"]
    horizontal = [a for a in aisles if a["orientation"] == "horizontal"]
    total_cells = sum(a["cellCount"] for a in aisles)
    width_mean = (sum(a["cellCount"] * (a["minWidth"] + a["maxWidth"]) / 2 for a in aisles) / total_cells
                  if total_cells else 0.0)
    lengths = []
    for a in aisles:
        if a["orientation"] == "vertical":
            ys = [y for (y, _, _) in a["runs"]]
            lengths.append(max(ys) - min(ys) + 1)
        else:
            lengths.append(max(x1 for (_, _, x1) in a["runs"]) - min(x0 for (_, x0, _) in a["runs"]) + 1)

    # shortest 4-neighbour walk from the entrance cells to every target access cell
    dist: Dict[tuple, int] = {}
    queue: deque = deque()
    for en in model["entrances"]:
        if en["cell"] is not None and tuple(en["cell"]) not in dist:
            dist[tuple(en["cell"])] = 0
            queue.append(tuple(en["cell"]))
    while queue:
        cx, cy = queue.popleft()
        for n in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
            if n in walkable and n not in dist:
                dist[n] = dist[(cx, cy)] + 1
                queue.append(n)
    steps = [dist[tuple(t["accessCell"])] for t in model["targets"]
             if t["accessCell"] is not None and tuple(t["accessCell"]) in dist]

    fp = {
        "walkableCells": len(walkable),
        "shelfCount": len(model["targets"]),
        "verticalAisles": len(vertical),
        "horizontalAisles": len(horizontal),
        "aisleWidthMean": _round(width_mean),
        "aisleWidthMax": max((a["maxWidth"] for a in aisles), default=0),
        "aisleLengthMean": _round(sum(lengths) / len(lengths)) if lengths else 0.0,
        "aisleLengthMax": max(lengths, default=0),
        "deadEndAisles": sum(1 for a in aisles if _is_dead_end(a, walkable)),
        "meanEntranceToShelfSteps": _round(sum(steps) / len(steps)) if steps else 0.0,
        "maxEntranceToShelfSteps": max(steps, default=0),
        "checkoutCount": sum(1 for e in elements if isinstance(e, dict) and e.get("type") == "checkout"),
        "aspectRatio": _round(max(cols, rows) / min(cols, rows)) if cols and rows else 0.0,
    }
    return fp


def distance(a: Dict[str, float], b: Dict[str, float]) -> float:
    """Mean of the per-feature terms min(1, |a_i - b_i| / s_i): in [0, 1], 0 for equal, symmetric."""
    return sum(min(1.0, abs(a[f] - b[f]) / SCALE[f]) for f in FEATURES) / len(FEATURES)
