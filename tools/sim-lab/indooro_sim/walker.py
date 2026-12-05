"""Virtual shoppers: piecewise-linear walks on the walkable grid with stops."""
from __future__ import annotations

import math
from dataclasses import dataclass
from typing import List, Optional, Sequence, Tuple

import numpy as np

from .layout import Cell, Point, StoreGrid


@dataclass
class Walk:
    """Ground truth: times and positions of path vertices; position is linear in between."""
    t: np.ndarray
    xy: np.ndarray
    label: str = ""

    @property
    def duration(self) -> float:
        return float(self.t[-1])

    def pose(self, t: float) -> Tuple[Point, Optional[float]]:
        t = min(max(t, 0.0), self.duration)
        i = int(np.searchsorted(self.t, t, side="right") - 1)
        i = min(i, len(self.t) - 2)
        t0, t1 = self.t[i], self.t[i + 1]
        a, b = self.xy[i], self.xy[i + 1]
        f = 0.0 if t1 <= t0 else (t - t0) / (t1 - t0)
        pos = (float(a[0] + (b[0] - a[0]) * f), float(a[1] + (b[1] - a[1]) * f))
        # heading: direction of the current moving segment, or the last moving segment while standing
        j = i
        while j >= 0 and np.allclose(self.xy[j], self.xy[j + 1]):
            j -= 1
        if j < 0:
            j = i
            while j < len(self.t) - 2 and np.allclose(self.xy[j], self.xy[j + 1]):
                j += 1
        d = self.xy[j + 1] - self.xy[j]
        heading = None if np.allclose(d, 0) else float(math.atan2(d[1], d[0]))
        return pos, heading

    def speed(self, t: float) -> float:
        i = min(int(np.searchsorted(self.t, t, side="right") - 1), len(self.t) - 2)
        dt = self.t[i + 1] - self.t[i]
        return 0.0 if dt <= 0 else float(np.hypot(*(self.xy[i + 1] - self.xy[i])) / dt)


def walk_through(grid: StoreGrid, stops: Sequence[Cell], speed_mps: float = 1.0, pause_s: float = 0.0,
                 start_pause_s: float = 0.0, label: str = "") -> Walk:
    """Walk along shortest paths between the given cells, pausing at each stop."""
    cells: List[Cell] = [stops[0]]
    stop_idx = {0}
    for a, b in zip(stops, stops[1:]):
        seg = grid.shortest_path(a, b)
        cells.extend(seg[1:])
        stop_idx.add(len(cells) - 1)
    t, ts, pts = 0.0, [], []

    def add(tt, c):
        ts.append(tt)
        pts.append((c[0] + 0.5, c[1] + 0.5))
    add(0.0, cells[0])
    if start_pause_s > 0:
        t += start_pause_s
        add(t, cells[0])
    for i in range(1, len(cells)):
        t += 1.0 / speed_mps
        add(t, cells[i])
        if i in stop_idx and pause_s > 0 and i != len(cells) - 1:
            t += pause_s
            add(t, cells[i])
    return Walk(np.array(ts), np.array(pts), label)


def random_tour(grid: StoreGrid, rng: np.random.Generator, n_stops: int = 6, speed_mps: float = 1.0,
                pause_s: float = 4.0, label: str = "") -> Walk:
    """Shopping tour: random walkable cells next to shelves, visited in random order."""
    cand = [c for c in grid.walkable_cells()
            if any(0 <= c[0] + dx < grid.width and 0 <= c[1] + dy < grid.height and grid.blocked[c[1] + dy, c[0] + dx]
                   for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))]
    comp = _largest_component(grid)
    cand = [c for c in cand if c in comp]
    idx = rng.choice(len(cand), size=n_stops, replace=False)
    return walk_through(grid, [cand[i] for i in idx], speed_mps, pause_s, start_pause_s=3.0, label=label)


def _largest_component(grid: StoreGrid) -> set:
    seen, best = set(), set()
    for c in grid.walkable_cells():
        if c in seen:
            continue
        comp, stack = {c}, [c]
        while stack:
            x, y = stack.pop()
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                n = (x + dx, y + dy)
                if n not in comp and grid.walkable(n):
                    comp.add(n)
                    stack.append(n)
        seen |= comp
        if len(comp) > len(best):
            best = comp
    return best
