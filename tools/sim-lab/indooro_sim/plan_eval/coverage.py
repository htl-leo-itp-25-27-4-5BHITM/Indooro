"""Geometry and coverage metrics without a radio simulation (design D3).

`rule_coverage` is the planner/readiness rule (count of beacons within a radius, cell centre distance squared <= R squared,
readiness walkable cells as in the Java `StoreReadinessEvaluator`); it reproduces `scripts/beacon-planner/fixtures/vectors.json`.
`model_coverage` is a deterministic expectation of the simulator's signal model, not a simulation.
"""
from __future__ import annotations

import json
import math
from dataclasses import dataclass
from pathlib import Path
from typing import Dict, List, Optional, Sequence, Tuple

import numpy as np

from .. import params as P
from .. import scenario as sc
from ..layout import StoreGrid
from ..signal import path_loss_rssi

RULE_PATH = sc.REPO_ROOT / "backend/indooro_server/src/main/resources/readiness/coverage-rule.json"
NON_BLOCKING = ("beacon", "entrance")
JAVA_EPS = 1e-9
JAVA_CLAMP = 1e9


@dataclass(frozen=True)
class Rule:
    radius_m: float
    min_beacons_per_cell: int
    max_low_coverage_share: float
    profile: str = "market"


def load_rule(path=None, profile: str = "market") -> Rule:
    p = Path(path) if path else RULE_PATH
    try:
        doc = json.loads(p.read_text(encoding="utf-8"))
        merged = dict(doc)
        if profile != "market":
            merged.update(doc["profiles"][profile])
        rule = Rule(float(merged["radiusMeters"]), int(merged["minBeaconsPerCell"]), float(merged["maxLowCoverageShare"]), profile)
    except (OSError, ValueError, KeyError, TypeError) as e:
        raise ValueError(f"E_RULE_UNREADABLE: cannot read coverage rule {p.name} (profile {profile}): {e}") from e
    if not (rule.radius_m > 0 and rule.min_beacons_per_cell >= 1 and 0.0 <= rule.max_low_coverage_share <= 1.0):
        raise ValueError(f"E_RULE_UNREADABLE: coverage rule {p.name} has invalid values")
    return rule


def _num(v) -> Optional[float]:
    if isinstance(v, bool) or not isinstance(v, (int, float)) or not math.isfinite(v):
        return None
    return float(v)


def _clamp(v: float) -> float:
    return max(-JAVA_CLAMP, min(JAVA_CLAMP, v))


def readiness_blocked(doc: dict) -> np.ndarray:
    """[rows, cols] bool, True where the readiness rule blocks the cell (only beacon and entrance are exempt;
    a rotated element blocks the bounding box of its rotated rectangle)."""
    grid = doc["gridSize"]
    cols, rows = int(grid["width"]), int(grid["height"])
    blocked = np.zeros((rows, cols), dtype=bool)
    for e in doc.get("elements", []):
        if not isinstance(e, dict) or e.get("type") in NON_BLOCKING:
            continue
        x, y = _num(e.get("x")), _num(e.get("y"))
        if x is None or y is None:
            continue
        w = _num(e.get("width")) if _num(e.get("width")) is not None else 1.0
        h = _num(e.get("height")) if _num(e.get("height")) is not None else 1.0
        rot = _num(e.get("rotation"))
        if rot:
            cx, cy = x + w / 2, y + h / 2
            c, s = math.cos(math.radians(rot)), math.sin(math.radians(rot))
            pts = [(cx + (px - cx) * c - (py - cy) * s, cy + (px - cx) * s + (py - cy) * c)
                   for px, py in ((x, y), (x + w, y), (x + w, y + h), (x, y + h))]
            x0, x1 = math.floor(min(p[0] for p in pts) + JAVA_EPS), math.ceil(max(p[0] for p in pts) - JAVA_EPS)
            y0, y1 = math.floor(min(p[1] for p in pts) + JAVA_EPS), math.ceil(max(p[1] for p in pts) - JAVA_EPS)
            if x1 <= x0:
                x1 = x0 + 1
            if y1 <= y0:
                y1 = y0 + 1
        else:
            x0 = math.floor(_clamp(x))
            x1 = x0 + max(1, math.ceil(_clamp(w)))
            y0 = math.floor(_clamp(y))
            y1 = y0 + max(1, math.ceil(_clamp(h)))
        blocked[max(0, y0):max(0, min(rows, y1)), max(0, x0):max(0, min(cols, x1))] = True
    return blocked


def rule_counts(cols: int, rows: int, beacons: Sequence[Tuple[float, float]], radius: float) -> np.ndarray:
    """[rows, cols] number of beacons within `radius` of each cell centre (squared distance <= radius squared)."""
    counts = np.zeros((rows, cols), dtype=int)
    xs = np.arange(cols) + 0.5
    ys = np.arange(rows) + 0.5
    r2 = radius * radius
    for bx, by in beacons:
        counts += ((ys[:, None] - by) ** 2 + (xs[None, :] - bx) ** 2 <= r2).astype(int)
    return counts


def rule_coverage(doc: dict, beacons: Sequence[Tuple[float, float]], radius: float, min_beacons: int) -> dict:
    """Rule coverage on the readiness walkable cells. `counts` holds None for non-walkable cells (vector shape)."""
    grid = doc["gridSize"]
    cols, rows = int(grid["width"]), int(grid["height"])
    walkable = ~readiness_blocked(doc)
    counts = rule_counts(cols, rows, beacons, radius)
    n = int(walkable.sum())
    covered = int((walkable & (counts >= min_beacons)).sum())
    share = covered / n if n else 0.0
    return {"counts": [[int(counts[j, i]) if walkable[j, i] else None for i in range(cols)] for j in range(rows)],
            "walkableCells": n, "coveredCells": covered, "ruleCoverage": share, "lowCoverageShare": 1.0 - share if n else 0.0,
            "radiusMeters": radius, "minBeaconsPerCell": min_beacons}


def beacons_per_100m2(count: int, walkable_cells: int) -> float:
    return count / (walkable_cells / 100.0) if walkable_cells else 0.0


# ------------------------------------------------------------------ model coverage

def signal_params(world_params: dict, device_offset_db: float = 0.0) -> P.SignalParams:
    keys = {k: v for k, v in world_params.items() if k in P.SIGNAL_FIELDS}
    return P.build(P.SignalParams, {**keys, "device_offset_db": float(device_offset_db)})


def phi(z: np.ndarray) -> np.ndarray:
    return 0.5 * (1.0 + np.vectorize(math.erf, otypes=[float])(np.asarray(z, dtype=float) / math.sqrt(2.0)))


class Obstacles:
    """Per (cell, beacon) shelf geometry of the direct line, computed once and reused for every world."""

    def __init__(self, grid: StoreGrid, beacons: Sequence[Tuple[float, float]]):
        self.grid = grid
        self.cells = [(x, y) for x, y in grid.walkable_cells()]
        self.beacons = list(beacons)
        self._length: Dict[Tuple[int, int], float] = {}
        self._cross: Dict[Tuple[int, int], int] = {}

    def length(self, ci: int, bi: int) -> float:
        key = (ci, bi)
        if key not in self._length:
            x, y = self.cells[ci]
            self._length[key] = self.grid.blocked_length((x + 0.5, y + 0.5), self.beacons[bi])[0]
        return self._length[key]

    def crossings(self, ci: int, bi: int) -> int:
        key = (ci, bi)
        if key not in self._cross:
            x, y = self.cells[ci]
            self._cross[key] = self.grid.crossings((x + 0.5, y + 0.5), self.beacons[bi])
        return self._cross[key]

    def loss(self, p: P.SignalParams, ci: int, bi: int) -> float:
        """Deterministic obstacle loss: the simulator's loss without the random per-element term."""
        if p.obstacle_model == "none":
            return 0.0
        if p.obstacle_model == "count":
            return float(min(p.max_shelf_loss_db, p.shelf_loss_db * self.crossings(ci, bi)))
        return float(min(p.max_shelf_loss_db, max(0.0, p.shelf_loss_db_per_m * self.length(ci, bi))))


def model_coverage(obstacles: Obstacles, p: P.SignalParams, min_beacons: int) -> dict:
    """Per walkable cell the sum over beacons of `Phi((mu - sensitivity) / sigma_total) * (1 - loss_base)`.

    mu is the simulator's mean RSSI without random terms (path loss, shelf loss on the direct line, receiver offset;
    no body loss, shadowing or fast fading). `share` is the share of cells whose sum is at least `min_beacons`."""
    sigma = math.sqrt(p.sigma_shadow_db ** 2 + p.sigma_fast_db ** 2)
    cells, beacons = obstacles.cells, obstacles.beacons
    sums = np.zeros(len(cells))
    for ci, (x, y) in enumerate(cells):
        cx, cy = x + 0.5, y + 0.5
        mus = []
        for bi, (bx, by) in enumerate(beacons):
            d = math.hypot(cx - bx, cy - by)
            mu = float(path_loss_rssi(d, p)) + p.device_offset_db
            mus.append(mu - obstacles.loss(p, ci, bi))
        sums[ci] = float(np.sum(phi((np.array(mus) - p.sensitivity_dbm) / sigma))) * (1.0 - p.loss_base) if mus else 0.0
    share = float(np.mean(sums >= min_beacons - 1e-12)) if len(sums) else 0.0
    return {"share": share, "sums": sums, "cells": cells, "sigmaTotal": sigma}


def model_map_doc(plan_id: str, world: str, result: dict, width: int, height: int, min_beacons: int, label: str, label_en: str) -> dict:
    return {"schema": "indooro-plan-model-coverage/1", "origin": "simulated", "advisory": True, "label": label, "labelEn": label_en,
            "plan": plan_id, "world": world, "width": width, "height": height, "minBeaconsPerCell": min_beacons,
            "share": round(result["share"], 6),
            "cells": [[int(x), int(y), round(float(v), 4)] for (x, y), v in zip(result["cells"], result["sums"])]}


def model_map_svg(grid: StoreGrid, plan_id: str, world: str, result: dict, beacons: Sequence[Tuple[int, float, float]],
                  min_beacons: int, label: str) -> str:
    from . import svg
    fills = {(int(x), int(y)): svg.green_ramp(float(v) / max(1, min_beacons)) for (x, y), v in zip(result["cells"], result["sums"])}
    return svg.render(grid.width, grid.height, grid.blocked.tolist(), fills, beacons,
                      f"Modellabdeckung {plan_id} / Welt {world}: {result['share'] * 100:.1f} % der begehbaren Zellen",
                      f"{label}. Summe der Hoerwahrscheinlichkeiten je Zelle, Ziel >= {min_beacons}.",
                      "gruen = Ziel erreicht, rot = zu wenige hoerbare Beacons (Modell, nicht gemessen)")
