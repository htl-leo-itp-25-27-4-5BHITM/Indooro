"""Indooro layout JSON -> grid model for the simulator.

Uses the same layout JSON as the admin editor, the backend and the iOS app
(`shopName`, `gridSize {width,height}`, `elements[] {type,x,y,width,height,...}`), 1 cell = 1 m.
"""
from __future__ import annotations

import heapq
import json
import math
from dataclasses import dataclass
from pathlib import Path
from typing import Dict, List, Optional, Sequence, Tuple

import numpy as np

from . import spatial

Point = Tuple[float, float]
Cell = Tuple[int, int]


@dataclass
class StoreGrid:
    """Adapter over `spatial.build` (capability spatial-store-model); 1 cell = 1 m.

    blocked      [h, w] bool, True where a customer cannot walk (element or outside the outline)
    obstacle_id  [h, w] int, index of the layout element that blocks the cell, -1 when none (shelf loss uses it)
    """
    name: str
    width: int
    height: int
    blocked: np.ndarray
    obstacle_id: np.ndarray
    elements: List[dict]
    beacons: List[dict]
    model: Optional[spatial.SpatialModel] = None
    layout: Optional[dict] = None

    def walkable(self, c: Cell) -> bool:
        x, y = c
        return 0 <= x < self.width and 0 <= y < self.height and not self.blocked[y, x]

    def walkable_cells(self) -> List[Cell]:
        ys, xs = np.nonzero(~self.blocked)
        return list(zip(xs.tolist(), ys.tolist()))

    def _samples(self, a: Point, b: Point, spacing: float):
        d = math.hypot(b[0] - a[0], b[1] - a[1])
        steps = max(2, int(d / spacing))
        t = np.arange(1, steps) / steps
        cx = np.floor(a[0] + (b[0] - a[0]) * t).astype(np.int64)
        cy = np.floor(a[1] + (b[1] - a[1]) * t).astype(np.int64)
        ok = (cx >= 0) & (cx < self.width) & (cy >= 0) & (cy < self.height)
        ids = np.full(cx.shape, -1, dtype=np.int64)
        ids[ok] = self.obstacle_id[cy[ok], cx[ok]]
        return d, steps, ids

    def crossings(self, a: Point, b: Point) -> int:
        """Number of distinct blocking elements on the straight line a-b (sampled every 0.2 m)."""
        _, _, ids = self._samples(a, b, 0.2)
        return int(np.unique(ids[ids >= 0]).size)

    def blocked_length(self, a: Point, b: Point) -> Tuple[float, Tuple[int, ...]]:
        """Metres of the straight line a-b inside blocking elements (sampled every 0.1 m), and the ids crossed."""
        d, steps, ids = self._samples(a, b, 0.1)
        hit = ids[ids >= 0]
        return float(hit.size) * d / steps, tuple(int(i) for i in np.unique(hit))

    def aisle_labels(self) -> np.ndarray:
        """Aisle number per cell (0 = no aisle), numbering follows the aisle order of the spatial model."""
        return self.model.aisle_index

    def aisle_id_at(self, x: float, y: float) -> Optional[str]:
        return self.model.aisle_id(x, y)

    def shortest_path(self, a: Cell, b: Cell) -> List[Cell]:
        """A* on the 4-connected walkable grid with a small turn penalty (deterministic)."""
        if not (self.walkable(a) and self.walkable(b)):
            raise ValueError(f"cell not walkable: {a} or {b}")
        start = (a, (0, 0))
        dist = {start: 0.0}
        prev: Dict = {}
        heap = [(abs(a[0] - b[0]) + abs(a[1] - b[1]), 0.0, a, (0, 0))]
        while heap:
            _, g, c, dirn = heapq.heappop(heap)
            if c == b:
                path = [c]
                key = (c, dirn)
                while key in prev:
                    key = prev[key]
                    path.append(key[0])
                return path[::-1]
            if g > dist.get((c, dirn), math.inf):
                continue
            for d in ((1, 0), (0, 1), (-1, 0), (0, -1)):
                n = (c[0] + d[0], c[1] + d[1])
                if not self.walkable(n):
                    continue
                ng = g + 1.0 + (0.5 if dirn != (0, 0) and d != dirn else 0.0)
                if ng < dist.get((n, d), math.inf):
                    dist[(n, d)] = ng
                    prev[(n, d)] = (c, dirn)
                    heapq.heappush(heap, (ng + abs(n[0] - b[0]) + abs(n[1] - b[1]), ng, n, d))
        raise ValueError(f"no path {a} -> {b}")


def grid_from_layout(data: dict, name: str = "layout") -> StoreGrid:
    layout = data.get("layout", data)
    m = spatial.build(layout)
    elements = list(layout.get("elements", []))
    beacons = [e for e in elements if isinstance(e, dict) and e.get("type") == "beacon"]
    return StoreGrid(layout.get("shopName", name), m.cols, m.rows, ~m.walkable, m.obstacle_id, elements, beacons, m, layout)


def load_layout(path: str | Path) -> StoreGrid:
    data = json.loads(Path(path).read_text(encoding="utf-8"))
    return grid_from_layout(data, Path(path).stem)


def plan_beacons_grid(grid: StoreGrid, spacing_m: float, mount: str = "shelf_top") -> List[Tuple[str, float, float]]:
    """Deterministic beacon plan: hexagonal-ish lattice with the given spacing, each lattice point
    snapped to the nearest shelf cell centre (mount on top of shelves) within spacing/2, otherwise to
    the nearest cell. Returns [(name, x, y)]. Synthetic plan, not a deployment recommendation."""
    pts = []
    row = 0
    y = spacing_m / 2
    while y < grid.height:
        x = spacing_m / 2 + (spacing_m / 2 if row % 2 else 0)
        while x < grid.width:
            pts.append((x, y))
            x += spacing_m
        y += spacing_m * 0.866
        row += 1
    ys, xs = np.nonzero(grid.blocked)
    shelf = np.stack([xs + 0.5, ys + 0.5], axis=1) if len(xs) else np.zeros((0, 2))
    out, used = [], set()
    for (x, y) in pts:
        px, py = x, y
        if mount == "shelf_top" and len(shelf):
            d = np.hypot(shelf[:, 0] - x, shelf[:, 1] - y)
            j = int(np.argmin(d))
            if d[j] <= spacing_m / 2:
                px, py = float(shelf[j, 0]), float(shelf[j, 1])
        key = (round(px, 2), round(py, 2))
        if key in used:
            continue
        used.add(key)
        out.append((f"B{len(out) + 1:02d}", px, py))
    return out
