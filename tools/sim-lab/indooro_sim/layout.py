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

Point = Tuple[float, float]
Cell = Tuple[int, int]
BLOCKING_TYPES = {"shelf", "checkout", "counter", "wall", "cashier"}


@dataclass
class StoreGrid:
    name: str
    width: int
    height: int
    blocked: np.ndarray          # [h, w] bool
    obstacle_id: np.ndarray      # [h, w] int, -1 when free; index of the blocking element
    elements: List[dict]
    beacons: List[dict]

    def walkable(self, c: Cell) -> bool:
        x, y = c
        return 0 <= x < self.width and 0 <= y < self.height and not self.blocked[y, x]

    def walkable_cells(self) -> List[Cell]:
        ys, xs = np.nonzero(~self.blocked)
        return list(zip(xs.tolist(), ys.tolist()))

    def crossings(self, a: Point, b: Point) -> int:
        """Number of distinct blocking elements on the straight line a-b (sampled every 0.2 m)."""
        d = math.hypot(b[0] - a[0], b[1] - a[1])
        steps = max(2, int(d / 0.2))
        seen = set()
        for i in range(1, steps):
            t = i / steps
            x, y = a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t
            cx, cy = int(math.floor(x)), int(math.floor(y))
            if 0 <= cx < self.width and 0 <= cy < self.height:
                oid = int(self.obstacle_id[cy, cx])
                if oid >= 0:
                    seen.add(oid)
        return len(seen)

    def blocked_length(self, a: Point, b: Point) -> Tuple[float, Tuple[int, ...]]:
        """Metres of the straight line a-b that lie inside blocking elements, and the ids crossed."""
        d = math.hypot(b[0] - a[0], b[1] - a[1])
        steps = max(2, int(d / 0.1))
        inside, seen = 0, set()
        for i in range(1, steps):
            t = i / steps
            cx, cy = int(math.floor(a[0] + (b[0] - a[0]) * t)), int(math.floor(a[1] + (b[1] - a[1]) * t))
            if 0 <= cx < self.width and 0 <= cy < self.height and self.obstacle_id[cy, cx] >= 0:
                inside += 1
                seen.add(int(self.obstacle_id[cy, cx]))
        return inside * d / steps, tuple(sorted(seen))

    def aisle_labels(self) -> np.ndarray:
        if getattr(self, "_labels", None) is None:
            self._labels = self._aisle_labels()
        return self._labels

    def _aisle_labels(self) -> np.ndarray:
        """Label walkable cells by corridor segment.

        A cell belongs to a vertical aisle when blocked cells or the border lie within `reach` cells on
        both left and right; horizontal likewise. Cells of one orientation are grouped by connectivity.
        Cells in open areas get label 0. Used for the aisle-correctness metric.
        """
        h, w = self.blocked.shape
        reach = 3
        kind = np.zeros((h, w), dtype=np.int8)  # 1 vertical aisle, 2 horizontal aisle

        def wall(x, y):
            return not (0 <= x < w and 0 <= y < h) or self.blocked[y, x]

        def shelf(x, y):
            return 0 <= x < w and 0 <= y < h and self.blocked[y, x]
        for y in range(h):
            for x in range(w):
                if self.blocked[y, x]:
                    continue
                l = next((k for k in range(1, reach + 1) if wall(x - k, y)), None)
                r = next((k for k in range(1, reach + 1) if wall(x + k, y)), None)
                u = next((k for k in range(1, reach + 1) if wall(x, y - k)), None)
                d = next((k for k in range(1, reach + 1) if wall(x, y + k)), None)
                lr = l is not None and r is not None and (shelf(x - l, y) or shelf(x + r, y))
                ud = u is not None and d is not None and (shelf(x, y - u) or shelf(x, y + d))
                if lr and not ud:
                    kind[y, x] = 1
                elif ud and not lr:
                    kind[y, x] = 2
                elif lr and ud:
                    kind[y, x] = 1 if (l + r) <= (u + d) else 2
        labels = np.zeros((h, w), dtype=np.int32)
        nxt = 1
        for y in range(h):
            for x in range(w):
                if kind[y, x] and not labels[y, x]:
                    stack = [(x, y)]
                    labels[y, x] = nxt
                    while stack:
                        cx, cy = stack.pop()
                        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                            nx, ny = cx + dx, cy + dy
                            if 0 <= nx < w and 0 <= ny < h and kind[ny, nx] == kind[y, x] and not labels[ny, nx]:
                                labels[ny, nx] = nxt
                                stack.append((nx, ny))
                    nxt += 1
        return labels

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


def load_layout(path: str | Path) -> StoreGrid:
    data = json.loads(Path(path).read_text(encoding="utf-8"))
    layout = data.get("layout", data)
    gs = layout["gridSize"]
    w, h = int(gs["width"]), int(gs["height"])
    blocked = np.zeros((h, w), dtype=bool)
    oid = -np.ones((h, w), dtype=np.int32)
    beacons = []
    for i, e in enumerate(layout.get("elements", [])):
        t = e.get("type")
        if t == "beacon":
            beacons.append(e)
        elif t in BLOCKING_TYPES:
            x0, y0 = int(math.floor(e["x"])), int(math.floor(e["y"]))
            x1 = int(math.ceil(e["x"] + e.get("width", 1)))
            y1 = int(math.ceil(e["y"] + e.get("height", 1)))
            blocked[max(0, y0):min(h, y1), max(0, x0):min(w, x1)] = True
            oid[max(0, y0):min(h, y1), max(0, x0):min(w, x1)] = i
    return StoreGrid(layout.get("shopName", Path(path).stem), w, h, blocked, oid, layout.get("elements", []), beacons)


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
