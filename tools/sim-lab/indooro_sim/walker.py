"""Virtual shoppers: piecewise-linear walks on the walkable grid with stops.

The generators of design D6 (`stand`, `route`, `aisle_traverse`, `aisle_change`, `u_turn`, `pass_beacon`,
`pause_tour`, `random_tour`, `sparse_area_walk`) work on the derived spatial model (`StoreGrid` over
`indooro_sim.spatial`), never on raw coordinates. Positions are cell centres or linear interpolations between
walkable cell centres. "auto" selections are deterministic functions of the model. A request that cannot be
satisfied raises `WalkError` with code `E_WALK_NOT_WALKABLE`.
"""
from __future__ import annotations

import math
from dataclasses import dataclass
from typing import List, Optional, Sequence, Tuple

import numpy as np

from .layout import Cell, Point, StoreGrid


class WalkError(ValueError):
    code = "E_WALK_NOT_WALKABLE"

    def __init__(self, message: str):
        super().__init__(f"{self.code}: {message}")


@dataclass
class Walk:
    """Ground truth: times and positions of path vertices; position is linear in between."""
    t: np.ndarray
    xy: np.ndarray
    label: str = ""
    stops: Tuple[Tuple[float, float, float], ...] = ()   # (t_start, x, y) of scripted pauses (truth markers)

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

    def pose_many(self, t: np.ndarray) -> Tuple[np.ndarray, np.ndarray]:
        """Vectorised `pose`: (xy[n, 2], heading[n]) with NaN heading where the walk has no direction."""
        t = np.clip(np.asarray(t, dtype=float), 0.0, self.duration)
        i = np.minimum(np.searchsorted(self.t, t, side="right") - 1, len(self.t) - 2)
        t0, t1 = self.t[i], self.t[i + 1]
        f = np.where(t1 > t0, (t - t0) / np.where(t1 > t0, t1 - t0, 1.0), 0.0)
        a, b = self.xy[i], self.xy[i + 1]
        xy = a + (b - a) * f[:, None]
        seg = self.xy[1:] - self.xy[:-1]
        moving = np.hypot(seg[:, 0], seg[:, 1]) > 1e-9
        ang = np.where(moving, np.arctan2(seg[:, 1], seg[:, 0]), np.nan)
        # heading of the last moving segment up to i; before the first moving segment, the first moving one
        last = np.where(moving, np.arange(len(seg)), -1)
        last = np.maximum.accumulate(last)
        first = int(np.argmax(moving)) if moving.any() else -1
        j = last[i]
        if first >= 0:
            j = np.where(j < 0, first, j)
            heading = ang[j]
        else:
            heading = np.full(len(t), np.nan)
        return xy, heading

    def speed(self, t: float) -> float:
        i = min(int(np.searchsorted(self.t, t, side="right") - 1), len(self.t) - 2)
        dt = self.t[i + 1] - self.t[i]
        return 0.0 if dt <= 0 else float(np.hypot(*(self.xy[i + 1] - self.xy[i])) / dt)


def walk_through(grid: StoreGrid, stops: Sequence[Cell], speed_mps: float = 1.0, pause_s: float = 0.0,
                 start_pause_s: float = 0.0, label: str = "", end_pause_s: float = 0.0) -> Walk:
    """Walk along shortest paths between the given cells, pausing at each stop (`E_WALK_NOT_WALKABLE` otherwise)."""
    if not 0.0 < speed_mps:
        raise WalkError("speed must be positive")
    cells: List[Cell] = [_require(grid, stops[0])]
    stop_idx = {0}
    for a, b in zip(stops, stops[1:]):
        seg = _path(grid, a, b)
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
    if end_pause_s > 0:
        t += end_pause_s
        add(t, cells[-1])
    return Walk(np.array(ts), np.array(pts), label)


def _largest_component(grid: StoreGrid) -> set:
    comp = grid.model.component
    if comp.max() < 0:
        return set()
    best = int(np.argmax(np.bincount(comp[comp >= 0])))
    ys, xs = np.nonzero(comp == best)
    return set(zip(xs.tolist(), ys.tolist()))


def _main_cells(grid: StoreGrid) -> List[Cell]:
    """Walkable cells of the largest component in row-major order."""
    return sorted(_largest_component(grid), key=lambda c: (c[1], c[0]))


def _require(grid: StoreGrid, cell: Cell) -> Cell:
    cell = (int(cell[0]), int(cell[1]))
    if not grid.walkable(cell):
        raise WalkError(f"cell {cell} is not walkable")
    return cell


def _path(grid: StoreGrid, a: Cell, b: Cell) -> List[Cell]:
    try:
        return grid.shortest_path(_require(grid, a), _require(grid, b))
    except ValueError as e:
        if isinstance(e, WalkError):
            raise
        raise WalkError(str(e)) from e


def random_tour(grid: StoreGrid, rng: np.random.Generator, n_stops: int = 6, speed_mps: float = 1.0,
                pause_s: float = 4.0, label: str = "") -> Walk:
    """Shopping tour: random walkable cells next to shelves, visited in random order."""
    cand = _shelf_adjacent(grid)
    if len(cand) < n_stops:
        raise WalkError(f"only {len(cand)} shelf-adjacent cells for {n_stops} stops")
    idx = rng.choice(len(cand), size=n_stops, replace=False)
    return walk_through(grid, [cand[i] for i in idx], speed_mps, pause_s, start_pause_s=3.0, label=label)


def _shelf_adjacent(grid: StoreGrid) -> List[Cell]:
    comp = _largest_component(grid)
    out = []
    for c in sorted(comp, key=lambda c: (c[1], c[0])):
        if any(0 <= c[0] + dx < grid.width and 0 <= c[1] + dy < grid.height and grid.obstacle_id[c[1] + dy, c[0] + dx] >= 0
               for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
            out.append(c)
    return out


# ------------------------------------------------------------------ design D6 generators

def _aisle(grid: StoreGrid, aisle_id: str = "auto", rank: int = 0) -> dict:
    """The aisle with this id, or for "auto" the `rank`-th longest aisle (most cells) in the largest component
    (ties: model order)."""
    aisles = grid.model.model["aisles"]
    if aisle_id != "auto":
        for a in aisles:
            if a["id"] == aisle_id:
                return a
        raise WalkError(f"unknown aisle {aisle_id!r}")
    main = _largest_component(grid)
    pool = [a for a in aisles if (a["runs"][0][1], a["runs"][0][0]) in main]
    ranked = sorted(pool, key=lambda a: (-a["cellCount"], aisles.index(a)))
    if len(ranked) > rank:
        return ranked[rank]
    raise WalkError("the layout has no aisle for an automatic walk")


def _aisle_cells(a: dict) -> List[Cell]:
    return [(x, y) for (y, x0, x1) in a["runs"] for x in range(x0, x1 + 1)]


def _aisle_ends(grid: StoreGrid, a: dict) -> Tuple[Cell, Cell]:
    """The two end cells of the aisle's centre line (central column for vertical, central row for horizontal)."""
    cells = _aisle_cells(a)
    if a["orientation"] == "vertical":
        xs = sorted(c[0] for c in cells)
        cx = xs[len(xs) // 2]
        line = sorted(c for c in cells if c[0] == cx)
        line = sorted(line, key=lambda c: c[1])
    else:
        ys = sorted(c[1] for c in cells)
        cy = ys[len(ys) // 2]
        line = sorted((c for c in cells if c[1] == cy), key=lambda c: c[0])
    return line[0], line[-1]


def stand(grid: StoreGrid, cell="auto", duration_s: float = 120.0, label: str = "stand") -> Walk:
    if cell == "auto":
        a = _aisle(grid)
        s, e = _aisle_ends(grid, a)
        cell = ((s[0] + e[0]) // 2, (s[1] + e[1]) // 2)
        if not grid.walkable(cell):
            cell = s
    cell = _require(grid, cell)
    xy = np.array([(cell[0] + 0.5, cell[1] + 0.5)] * 2)
    return Walk(np.array([0.0, float(duration_s)]), xy, label)


def route(grid: StoreGrid, waypoints: Sequence[Cell], speed_mps: float = 1.0, start_pause_s: float = 2.0,
          label: str = "route") -> Walk:
    if len(waypoints) < 2:
        raise WalkError("a route needs at least two waypoints")
    return walk_through(grid, [_require(grid, c) for c in waypoints], speed_mps, 0.0, start_pause_s, label)


def aisle_traverse(grid: StoreGrid, aisle_id: str = "auto", speed_mps: float = 1.0, start_pause_s: float = 2.0,
                   until_s: Optional[float] = None) -> Walk:
    """End to end along the aisle; with `until_s` the walker turns round and repeats until that time is reached."""
    a = _aisle(grid, aisle_id)
    s, e = _aisle_ends(grid, a)
    stops = [s, e]
    if until_s is not None:
        leg = max(1.0, (len(_path(grid, s, e)) - 1) / speed_mps)
        legs = max(1, int(math.ceil((until_s - start_pause_s) / leg)))
        stops = [s if k % 2 == 0 else e for k in range(legs + 1)]
    return walk_through(grid, stops, speed_mps, 0.0, start_pause_s, f"aisle_traverse:{a['id']}")


def aisle_change(grid: StoreGrid, from_id: str = "auto", to_id: str = "auto", speed_mps: float = 1.0,
                 start_pause_s: float = 2.0) -> Walk:
    a = _aisle(grid, from_id, rank=0)
    b = _aisle(grid, to_id, rank=1) if to_id == "auto" else _aisle(grid, to_id)
    if a["id"] == b["id"]:
        raise WalkError("aisle_change needs two different aisles")
    a0, a1 = _aisle_ends(grid, a)
    b0, b1 = _aisle_ends(grid, b)
    # leave A at the end nearer to B, enter B there, traverse B to its far end
    near_a, far_a = (a1, a0) if abs(a1[0] - b0[0]) + abs(a1[1] - b0[1]) <= abs(a0[0] - b0[0]) + abs(a0[1] - b0[1]) else (a0, a1)
    near_b, far_b = (b0, b1) if abs(near_a[0] - b0[0]) + abs(near_a[1] - b0[1]) <= abs(near_a[0] - b1[0]) + abs(near_a[1] - b1[1]) else (b1, b0)
    return walk_through(grid, [far_a, near_a, near_b, far_b], speed_mps, 0.0, start_pause_s,
                        f"aisle_change:{a['id']}>{b['id']}")


def u_turn(grid: StoreGrid, aisle_id: str = "auto", speed_mps: float = 1.0, start_pause_s: float = 2.0) -> Walk:
    a = _aisle(grid, aisle_id)
    s, e = _aisle_ends(grid, a)
    n = _path(grid, s, e)
    turn = n[max(1, (2 * (len(n) - 1)) // 3)]
    return walk_through(grid, [s, turn, s], speed_mps, 0.0, start_pause_s, f"u_turn:{a['id']}")


def pass_beacon(grid: StoreGrid, beacon_xy: Sequence[Tuple[str, float, float]], beacon_id: str = "auto",
                side: str = "left", speed_mps: float = 1.0, start_pause_s: float = 2.0) -> Walk:
    """Walk through the walkable cell nearest to the beacon, along its aisle (or from the first to the last main cell)."""
    if not beacon_xy:
        raise WalkError("pass_beacon needs a beacon plan")
    if side not in ("left", "right"):
        raise WalkError(f"side must be left or right, got {side!r}")
    main = _main_cells(grid)

    def reach(b) -> float:  # distance from the beacon to the nearest walkable cell centre of the main component
        return min(math.hypot(c[0] + 0.5 - b[1], c[1] + 0.5 - b[2]) for c in main)
    if beacon_id == "auto":  # the beacon that a walker can get closest to (ties: plan order)
        chosen = min(beacon_xy, key=lambda b: (round(reach(b), 6), beacon_xy.index(b)))
    else:
        chosen = next((b for b in beacon_xy if b[0] == beacon_id), None)
    if chosen is None:
        raise WalkError(f"unknown beacon {beacon_id!r}")
    _, bx, by = chosen
    target = min(main, key=lambda c: ((c[0] + 0.5 - bx) ** 2 + (c[1] + 0.5 - by) ** 2, c[1], c[0]))
    aid = grid.aisle_id_at(target[0] + 0.5, target[1] + 0.5)
    if aid:
        s, e = _aisle_ends(grid, _aisle(grid, aid))
    else:
        s, e = main[0], main[-1]
    if side == "right":
        s, e = e, s
    if target in (s, e):
        s, e = (e, s) if target == s else (s, e)
    return walk_through(grid, [s, target, e], speed_mps, 0.0, start_pause_s, f"pass_beacon:{chosen[0]}")


def pause_tour(grid: StoreGrid, n_stops: int = 6, pause_s: float = 8.0, speed_mps: float = 1.0,
               start_pause_s: float = 3.0) -> Walk:
    """Deterministic stops evenly spaced over the shelf-adjacent cells (row-major order), visited in that order."""
    cand = _shelf_adjacent(grid)
    if len(cand) < n_stops:
        raise WalkError(f"only {len(cand)} shelf-adjacent cells for {n_stops} stops")
    step = len(cand) / n_stops
    stops = [cand[min(len(cand) - 1, int(step * k + step / 2))] for k in range(n_stops)]
    w = walk_through(grid, stops, speed_mps, pause_s, start_pause_s, f"pause_tour:{n_stops}x{pause_s:g}s",
                     end_pause_s=pause_s)
    return _with_stops(w)


def _with_stops(w: Walk) -> Walk:
    """Scripted pauses = the stationary intervals after the start pause: (t_start, x, y)."""
    stops = []
    for k in range(len(w.t) - 1):
        if k > 0 and np.allclose(w.xy[k], w.xy[k + 1]) and w.t[k + 1] > w.t[k]:
            stops.append((float(w.t[k]), float(w.xy[k][0]), float(w.xy[k][1])))
    return Walk(w.t, w.xy, w.label, tuple(stops))


def sparse_area_walk(grid: StoreGrid, beacon_xy: Sequence[Tuple[str, float, float]], max_beacons_audible: int = 2,
                     audible_radius_m: float = 10.0, speed_mps: float = 1.0, start_pause_s: float = 2.0) -> Walk:
    """Walk between two cells of the main component that hear at most `max_beacons_audible` beacons within the radius."""
    pts = np.array([(x, y) for _, x, y in beacon_xy]) if beacon_xy else np.zeros((0, 2))

    def audible(c: Cell) -> int:
        return int((np.hypot(pts[:, 0] - c[0] - 0.5, pts[:, 1] - c[1] - 0.5) <= audible_radius_m).sum()) if len(pts) else 0
    cells = [c for c in _main_cells(grid) if audible(c) <= max_beacons_audible]
    if len(cells) < 2:
        raise WalkError(f"no region with at most {max_beacons_audible} audible beacons in this plan")
    start = cells[0]
    end = max(cells, key=lambda c: ((c[0] - start[0]) ** 2 + (c[1] - start[1]) ** 2, -c[1], -c[0]))
    return walk_through(grid, [start, end], speed_mps, 0.0, start_pause_s, f"sparse_area_walk:{max_beacons_audible}")
