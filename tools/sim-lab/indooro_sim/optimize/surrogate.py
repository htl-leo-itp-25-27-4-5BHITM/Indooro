"""Stage 1 (design D4): a deterministic model-only surrogate and the start plans. No Swift, no random numbers.

Per design world, walkable cell centre c and column j (a candidate position or a fixed beacon) the audible probability is
`p[c, j] = Phi((mu - sensitivity) / sigma_total) * (1 - loss_base)`, exactly the term the plan evaluation sums in
`plan_eval.coverage.model_coverage` (its `Obstacles`, `signal_params`, `phi` and `path_loss_rssi` are reused). The cell score of a
column set S is `min(1, sum p / k) * (1 if hdopOk else 0.5)`, with `hdopOk` the planner's HDOP rule (limit 2.5) on the beacons
with `p >= 0.5`. The surrogate score is the mean over cells and design worlds. It is a pre-filter, not a predictor of
aisle correctness.
"""
from __future__ import annotations

import math
from dataclasses import dataclass
from typing import Dict, List, Optional, Sequence, Tuple

import numpy as np

from ..layout import StoreGrid
from ..plan_eval import coverage as C
from ..plan_eval.suite import World
from ..signal import path_loss_rssi
from .candidates import Candidate, CandidateSet, snap_to_candidate

HDOP_LIMIT = 2.5
AUDIBLE_P = 0.5
COLLINEAR_RELATIVE = 1e-9            # as scripts/beacon-planner/coverage.py
NO_HDOP_PENALTY = 0.5
EPS = 1e-12


class WorldMatrix:
    """p, unit vectors and the audible mask of one world: arrays of shape [cells, columns]."""

    def __init__(self, p: np.ndarray, ux: np.ndarray, uy: np.ndarray):
        self.p, self.ux, self.uy = p, ux, uy
        self.aud = (p >= AUDIBLE_P).astype(float)
        self.axx, self.ayy, self.axy = self.aud * ux * ux, self.aud * uy * uy, self.aud * ux * uy


def hdop_ok(sxx, syy, sxy, limit: float = HDOP_LIMIT):
    """Vectorised `scripts/beacon-planner/coverage.py::hdop_from_sums(...) <= limit` (infinite HDOP is not ok)."""
    trace = sxx + syy
    det = sxx * syy - sxy * sxy
    good = (trace > 0) & (det > COLLINEAR_RELATIVE * trace * trace)
    safe_det = np.where(good, det, 1.0)
    return good & (np.sqrt(np.where(good, trace, 0.0) / safe_det) <= limit)


class State:
    """Incremental sums over the selected columns, per world and cell."""

    def __init__(self, n_worlds: int, n_cells: int):
        shape = (n_worlds, n_cells)
        self.P, self.xx, self.yy, self.xy = (np.zeros(shape) for _ in range(4))

    def copy(self) -> "State":
        s = State.__new__(State)
        s.P, s.xx, s.yy, s.xy = self.P.copy(), self.xx.copy(), self.yy.copy(), self.xy.copy()
        return s


@dataclass
class Surrogate:
    cells: List[Tuple[int, int]]
    worlds: List[WorldMatrix]
    k: int
    columns: List[Tuple[str, int]]       # ("cand", candidate id) | ("fixed", index in the fixed list), column order
    thinned: bool

    # ---- construction
    @classmethod
    def build(cls, grid: StoreGrid, cands: CandidateSet, worlds: Sequence[World], k: int,
              fixed_xy: Sequence[Tuple[float, float]] = (), include: Sequence[int] = (),
              max_matrix_cells: int = 2_000_000) -> "Surrogate":
        cells = [(x, y) for x, y in grid.walkable_cells()]
        total = len(cells) * (len(cands) + len(fixed_xy))
        stride, thinned = 1, False
        if total > max_matrix_cells:
            stride = int(math.ceil(total / max_matrix_cells))
            thinned = True
        keep = sorted({c.id for c in cands.items if c.id % stride == 0} | set(include))
        columns: List[Tuple[str, int]] = [("cand", i) for i in keep] + [("fixed", i) for i in range(len(fixed_xy))]
        xy = [(cands.items[i].x, cands.items[i].y) for i in keep] + [tuple(map(float, p)) for p in fixed_xy]
        obstacles = C.Obstacles(grid, xy)
        cx = np.array([x + 0.5 for x, _ in cells])
        cy = np.array([y + 0.5 for _, y in cells])
        bx = np.array([p[0] for p in xy])
        by = np.array([p[1] for p in xy])
        dx, dy = bx[None, :] - cx[:, None], by[None, :] - cy[:, None]
        dist = np.hypot(dx, dy)
        safe = np.where(dist < 1e-12, 1.0, dist)
        ux = np.where(dist < 1e-12, 0.0, dx / safe)
        uy = np.where(dist < 1e-12, 0.0, dy / safe)
        mats = []
        for w in worlds:
            sp = C.signal_params(w.params, w.device_offset_db)
            sigma = math.sqrt(sp.sigma_shadow_db ** 2 + sp.sigma_fast_db ** 2)
            loss = np.array([[obstacles.loss(sp, ci, bi) for bi in range(len(xy))] for ci in range(len(cells))]) if len(xy) else np.zeros((len(cells), 0))
            mu = np.asarray(path_loss_rssi(dist, sp), dtype=float) + sp.device_offset_db - loss
            p = C.phi((mu - sp.sensitivity_dbm) / sigma) * (1.0 - sp.loss_base)
            mats.append(WorldMatrix(p, ux, uy))
        return cls(cells, mats, int(k), columns, thinned)

    # ---- helpers
    @property
    def n_cells(self) -> int:
        return len(self.cells)

    def col_of_candidate(self, cid: int) -> Optional[int]:
        for i, (kind, ref) in enumerate(self.columns):
            if kind == "cand" and ref == cid:
                return i
        return None

    def fixed_cols(self) -> List[int]:
        return [i for i, (kind, _) in enumerate(self.columns) if kind == "fixed"]

    def candidate_cols(self) -> List[int]:
        return [i for i, (kind, _) in enumerate(self.columns) if kind == "cand"]

    def candidate_id(self, col: int) -> int:
        kind, ref = self.columns[col]
        if kind != "cand":
            raise ValueError("column is a fixed beacon")
        return ref

    def new_state(self) -> State:
        return State(len(self.worlds), self.n_cells)

    def add(self, st: State, col: int, sign: float = 1.0) -> None:
        for w, m in enumerate(self.worlds):
            st.P[w] += sign * m.p[:, col]
            st.xx[w] += sign * m.axx[:, col]
            st.yy[w] += sign * m.ayy[:, col]
            st.xy[w] += sign * m.axy[:, col]

    def state_of(self, cols: Sequence[int]) -> State:
        st = self.new_state()
        for c in cols:
            self.add(st, c)
        return st

    def _cell_score(self, P, xx, yy, xy):
        ok = hdop_ok(xx, yy, xy)
        return np.minimum(1.0, P / self.k) * np.where(ok, 1.0, NO_HDOP_PENALTY)

    def state_score(self, st: State) -> float:
        return float(self._cell_score(st.P, st.xx, st.yy, st.xy).mean())

    def score(self, cols: Sequence[int]) -> float:
        return self.state_score(self.state_of(cols))

    def world_scores(self, cols: Sequence[int]) -> List[float]:
        st = self.state_of(cols)
        return [float(v) for v in self._cell_score(st.P, st.xx, st.yy, st.xy).mean(axis=1)]

    def share_covered(self, cols: Sequence[int]) -> float:
        """Share of (cell, world) pairs with a summed audible probability of at least k (the EP-17 model coverage)."""
        st = self.state_of(cols)
        return float(np.mean(st.P >= self.k - 1e-12))

    def gains(self, st: State, candidates: Sequence[int]) -> np.ndarray:
        """Surrogate score after adding each column of `candidates` to `st` (vectorised over columns)."""
        out = np.zeros(len(candidates))
        if not len(candidates):
            return out
        idx = np.asarray(candidates)
        for w, m in enumerate(self.worlds):
            P = st.P[w][:, None] + m.p[:, idx]
            xx = st.xx[w][:, None] + m.axx[:, idx]
            yy = st.yy[w][:, None] + m.ayy[:, idx]
            xy = st.xy[w][:, None] + m.axy[:, idx]
            out += self._cell_score(P, xx, yy, xy).mean(axis=0)
        return out / len(self.worlds)

    # ---- selection
    def greedy(self, fixed: Sequence[int], total: int) -> List[int]:
        """Fixed columns first, then forward selection by the largest surrogate gain (ties: lower candidate index)."""
        chosen = list(fixed)
        st = self.state_of(chosen)
        pool = [c for c in self.candidate_cols()]
        while len(chosen) < total:
            free = [c for c in pool if c not in chosen]
            if not free:
                break
            g = self.gains(st, free)
            best = free[int(np.argmax(g))]            # argmax returns the first maximum: ties go to the lower index
            chosen.append(best)
            self.add(st, best)
        return chosen

    def exchange_pass(self, sel: Sequence[int], fixed: Sequence[int]) -> List[int]:
        """One pass in index order: swap each non-fixed beacon for the best unused candidate while the score rises."""
        cur = list(sel)
        fixed_set = set(fixed)
        pool = self.candidate_cols()
        for col in sorted([c for c in cur if c not in fixed_set], key=self.candidate_id):
            rest = [c for c in cur if c != col]
            st = self.state_of(rest)
            free = [c for c in pool if c not in rest]
            g = self.gains(st, free)
            best = free[int(np.argmax(g))]
            if g[int(np.argmax(g))] > self.state_score(self.state_of(cur)) + EPS and best != col:
                cur[cur.index(col)] = best
        return cur

    def marginal_loss(self, sel: Sequence[int]) -> List[float]:
        """Surrogate loss of removing each member (parallel to `sel`)."""
        full = self.score(sel)
        return [full - self.score([c for c in sel if c != col]) for col in sel]

    def trim(self, sel: Sequence[int], fixed: Sequence[int], total: int) -> List[int]:
        """Remove the non-fixed beacon with the smallest surrogate loss until `total` remain (ties: lower index)."""
        cur = list(sel)
        fixed_set = set(fixed)
        while len(cur) > total:
            losses = self.marginal_loss(cur)
            movable = [(losses[i], self.candidate_id(c), c) for i, c in enumerate(cur) if c not in fixed_set]
            if not movable:
                break
            cur.remove(min(movable)[2])
        return cur

    def extend(self, sel: Sequence[int], total: int) -> List[int]:
        cur = list(sel)
        st = self.state_of(cur)
        while len(cur) < total:
            free = [c for c in self.candidate_cols() if c not in cur]
            if not free:
                break
            g = self.gains(st, free)
            best = free[int(np.argmax(g))]
            cur.append(best)
            self.add(st, best)
        return cur


# ------------------------------------------------------------------ start plans on candidate ids

def baseline_snapped(cands: CandidateSet, baseline_xy: Sequence[Tuple[float, float]], blocked_ids: Sequence[int] = ()) -> List[int]:
    """The baseline plan snapped to distinct candidates (nearest unused, ties by lower index)."""
    used = set(blocked_ids)
    out: List[int] = []
    for x, y in baseline_xy:
        c = snap_to_candidate(cands, x, y, exclude=used)
        used.add(c.id)
        out.append(c.id)
    return out


def start_plans(sur: Surrogate, cands: CandidateSet, fixed_n: int, baseline_xy: Sequence[Tuple[float, float]], total: int) -> Dict[str, List[int]]:
    """`surrogate-greedy` and `baseline-fitted` as lists of candidate ids (fixed beacons excluded; they are implicit)."""
    fixed = sur.fixed_cols()
    out: Dict[str, List[int]] = {}
    greedy = sur.exchange_pass(sur.greedy(fixed, total), fixed)
    out["surrogate-greedy"] = sorted(sur.candidate_id(c) for c in greedy if c not in fixed)
    snapped = baseline_snapped(cands, baseline_xy)
    cols = [sur.col_of_candidate(i) for i in snapped]
    cols = [c for c in cols if c is not None]
    sel = fixed + cols
    sel = sur.trim(sel, fixed, total) if len(sel) > total else sur.extend(sel, total)
    out["baseline-fitted"] = sorted(sur.candidate_id(c) for c in sel if c not in fixed)
    return out


# ------------------------------------------------------------------ uniform-grid reference (design D6)

def uniform_grid(grid: StoreGrid, cands: CandidateSet, total: int, fixed_xy: Sequence[Tuple[float, float]] = ()) -> List[int]:
    """Candidate ids of an even grid with exactly `total - len(fixed_xy)` free beacons.

    EP-08 `plan_beacons_grid` with the largest spacing that yields at least that many points (the densest tried spacing
    when none does), every lattice point snapped to the nearest unused candidate. Too many points are decimated evenly
    along the lattice order, too few are filled by the unused candidate farthest from all chosen beacons (ties: lower id)."""
    from ..layout import plan_beacons_grid
    want = total - len(fixed_xy)
    if want <= 0:
        return []
    spacings = [1.0 + 0.25 * i for i in range(0, 77)]
    pts = None
    for s in spacings:
        cand_pts = plan_beacons_grid(grid, s, "none")
        if len(cand_pts) >= want:
            pts = cand_pts
        else:
            break
    if pts is None:
        pts = plan_beacons_grid(grid, spacings[0], "none")
    if len(pts) > want:
        idx = sorted({int(round(i * (len(pts) - 1) / max(1, want - 1))) for i in range(want)}) if want > 1 else [len(pts) // 2]
        i = 0
        while len(idx) < want:                      # rounding collisions: take the next unused lattice point
            if i not in idx:
                idx.append(i)
            i += 1
        pts = [pts[i] for i in sorted(idx[:want])]
    used: set = set()
    chosen: List[int] = []
    for _name, x, y in pts:
        c = snap_to_candidate(cands, x, y, exclude=used)
        used.add(c.id)
        chosen.append(c.id)
    anchors = [(x, y) for x, y in fixed_xy] + [(cands.items[i].x, cands.items[i].y) for i in chosen]
    while len(chosen) < want:
        best = None
        for c in cands.items:
            if c.id in used:
                continue
            d = min((c.x - ax) ** 2 + (c.y - ay) ** 2 for ax, ay in anchors) if anchors else 0.0
            if best is None or d > best[0] + 1e-12:
                best = (d, c)
        if best is None:
            break
        used.add(best[1].id)
        chosen.append(best[1].id)
        anchors.append((best[1].x, best[1].y))
    return sorted(chosen)
