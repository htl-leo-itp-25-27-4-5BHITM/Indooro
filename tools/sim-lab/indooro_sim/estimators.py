"""RESEARCH PROTOTYPE, not the iOS implementation. Research estimators (Python).

The `simlab` command line never imports this module (tests/test_cli.py). Needs the extra `proto` (scipy).
The real metric and estimator definitions of the program live in the benchmark harness and the Swift pipeline.

`TrilaterationBaseline` approximates the structure of the current app pipeline (per-beacon RSSI
Kalman filter -> log-distance inversion -> weighted least squares -> exponential smoothing with a
jump gate -> projection onto the nearest walkable cell) with the app's constants. It exists to
study failure modes; numbers for the real app pipeline come from the Swift replay.

`GridBayesFilter` is the candidate studied for the engineering program: a discrete Bayes filter
(hidden Markov model) over walkable cells with an RSSI likelihood. No distance inversion.
"""
from __future__ import annotations

PROTOTYPE = True  # research prototype, see the module notice

import math
from dataclasses import dataclass, field
from typing import Dict, List, Optional, Sequence, Tuple

import numpy as np
from scipy.special import log_ndtr

from .layout import StoreGrid

Obs = Dict[str, float]  # beacon name -> RSSI of this epoch


@dataclass
class Estimate:
    t: float
    x: Optional[float]
    y: Optional[float]
    confidence: float = 0.0
    aisle: int = 0
    aisle_prob: float = 0.0


def _nearest_walkable(grid: StoreGrid, cells_xy: np.ndarray, x: float, y: float) -> Tuple[float, float]:
    d = (cells_xy[:, 0] - x) ** 2 + (cells_xy[:, 1] - y) ** 2
    j = int(np.argmin(d))
    return float(cells_xy[j, 0]), float(cells_xy[j, 1])


class TrilaterationBaseline:
    def __init__(self, grid: StoreGrid, beacons: Sequence[Tuple[str, float, float]], p1m: float = -72.0,
                 n: float = 2.8, min_beacons: int = 3, min_d: float = 0.35, max_d: float = 11.0,
                 kalman_q: float = 0.5, kalman_r: float = 9.0, alpha: float = 0.35, stale_s: float = 4.0,
                 jump_speed: float = 2.5, jump_margin: float = 0.85, project: bool = True):
        self.grid, self.b = grid, {name: (x, y) for name, x, y in beacons}
        self.p1m, self.n, self.min_beacons, self.min_d, self.max_d = p1m, n, min_beacons, min_d, max_d
        self.q, self.r, self.alpha, self.stale = kalman_q, kalman_r, alpha, stale_s
        self.jump_speed, self.jump_margin, self.project = jump_speed, jump_margin, project
        self.state: Dict[str, Tuple[float, float, float]] = {}  # name -> (x, P, t_last)
        self.pos: Optional[np.ndarray] = None
        self.t_pos = 0.0
        cells = grid.walkable_cells()
        self.cells_xy = np.array([(c[0] + 0.5, c[1] + 0.5) for c in cells])
        self.labels = grid.aisle_labels()

    def step(self, t: float, obs: Obs) -> Estimate:
        for name, z in obs.items():
            if name not in self.b:
                continue
            if name in self.state:
                x, P, _ = self.state[name]
                P += self.q
                k = P / (P + self.r)
                self.state[name] = (x + k * (z - x), (1 - k) * P, t)
            else:
                self.state[name] = (z, self.r, t)
        rows = []
        for name, (x, P, tl) in self.state.items():
            if t - tl > self.stale:
                continue
            d = 10 ** ((self.p1m - x) / (10 * self.n))
            if d > self.max_d:
                continue
            rows.append((self.b[name][0], self.b[name][1], max(d, self.min_d)))
        if len(rows) < self.min_beacons:
            return Estimate(t, None, None)
        a = np.array(rows)
        w = 1.0 / np.maximum(a[:, 2], 0.5) ** 2
        p = np.average(a[:, :2], axis=0, weights=w)
        for _ in range(15):  # Gauss-Newton on weighted range residuals
            diff = p - a[:, :2]
            rng = np.maximum(np.hypot(diff[:, 0], diff[:, 1]), 1e-6)
            J = diff / rng[:, None]
            res = rng - a[:, 2]
            H = (J * w[:, None]).T @ J + 1e-6 * np.eye(2)
            step = np.linalg.solve(H, (J * w[:, None]).T @ res)
            p = p - step
            if np.hypot(*step) < 1e-3:
                break
        if self.pos is None:
            self.pos = p
        else:
            dt = max(t - self.t_pos, 1e-3)
            limit = self.jump_speed * dt + self.jump_margin
            delta = p - self.pos
            dist = float(np.hypot(*delta))
            if dist > limit:
                delta *= limit / dist
            self.pos = self.pos + self.alpha * delta
        self.t_pos = t
        x, y = float(self.pos[0]), float(self.pos[1])
        if self.project:
            x, y = _nearest_walkable(self.grid, self.cells_xy, x, y)
        lab = int(self.labels[min(int(y), self.grid.height - 1), min(int(x), self.grid.width - 1)])
        return Estimate(t, x, y, confidence=min(1.0, len(rows) / 5.0), aisle=lab, aisle_prob=1.0 if lab else 0.0)


class GridBayesFilter:
    """Discrete Bayes filter over walkable cells.

    predict: lazy random walk on the 4-connected walkable graph (shelves block movement)
    update:  Gaussian likelihood of each heard beacon's RSSI given the cell, under a log-distance
             model; with `offset_free` the common offset of all beacons in an epoch (device gain,
             TX power miscalibration) is removed before scoring; beacons that should be loud but
             are silent count as weak negative evidence.
    output:  posterior mean projected to the most likely cell near it, probability mass of the
             most likely aisle, confidence = mass within `conf_radius` of the estimate.
    """

    def __init__(self, grid: StoreGrid, beacons: Sequence[Tuple[str, float, float]], p1m: float = -62.0,
                 n: float = 2.2, sigma_db: float = 7.0, shelf_loss_db: float = 0.0, max_shelf_loss_db: float = 24.0,
                 offset_free: bool = True, offset_sigma_db: float = 8.0, speed_mps: float = 1.3,
                 miss_rssi: float = -92.0, miss_weight: float = 0.3, conf_radius: float = 3.0,
                 floor_prob: float = 1e-4, d0: float = 0.3,
                 offset_learn_rate: float = 0.05):
        self.grid = grid
        cells = grid.walkable_cells()
        self.cells = cells
        self.xy = np.array([(c[0] + 0.5, c[1] + 0.5) for c in cells])
        index = {c: i for i, c in enumerate(cells)}
        self.names = [b[0] for b in beacons]
        self.bidx = {n_: i for i, n_ in enumerate(self.names)}
        bxy = np.array([(b[1], b[2]) for b in beacons])
        d = np.maximum(np.hypot(self.xy[None, :, 0] - bxy[:, None, 0], self.xy[None, :, 1] - bxy[:, None, 1]), d0)
        self.mu = p1m - 10 * n * np.log10(d)  # [beacon, cell]
        if shelf_loss_db > 0:
            cache = grid.__dict__.setdefault("_crossing_cache", {})
            key = tuple((round(float(x), 3), round(float(y), 3)) for x, y in bxy)
            if key not in cache:
                cache[key] = np.array([[grid.crossings((self.xy[ci, 0], self.xy[ci, 1]), (bxy[bi, 0], bxy[bi, 1]))
                                        for ci in range(len(cells))] for bi in range(len(beacons))], dtype=float)
            self.mu -= np.minimum(max_shelf_loss_db, shelf_loss_db * cache[key])
        self.sigma, self.offset_free, self.offset_sigma = sigma_db, offset_free, offset_sigma_db
        self.miss_rssi, self.miss_weight, self.conf_radius, self.floor = miss_rssi, miss_weight, conf_radius, floor_prob
        self.speed = speed_mps
        self.offset_db, self.offset_rate = 0.0, offset_learn_rate
        nb = -np.ones((len(cells), 4), dtype=np.int64)
        for i, (x, y) in enumerate(cells):
            for k, (dx, dy) in enumerate(((1, 0), (-1, 0), (0, 1), (0, -1))):
                nb[i, k] = index.get((x + dx, y + dy), -1)
        self.nb = nb
        labels = grid.aisle_labels()
        self.cell_label = np.array([labels[c[1], c[0]] for c in cells])
        self.n_labels = int(labels.max()) + 1
        self.belief = np.full(len(cells), 1.0 / len(cells))
        self.t_last: Optional[float] = None

    def _predict(self, dt: float) -> None:
        # variance of a 2D random walk per step with move prob a per direction: a per axis-step -> 2a per axis
        # target per-axis std: speed*dt (generous; the user may walk, stand or turn)
        steps = max(1, int(math.ceil(self.speed * dt / 0.7)))
        a = min(0.2, (self.speed * dt) ** 2 / (2.0 * steps))
        b = self.belief
        for _ in range(steps):
            new = b * (1 - 4 * a)
            for k in range(4):
                idx = self.nb[:, k]
                ok = idx >= 0
                np.add.at(new, idx[ok], a * b[ok])
                new[~ok] += a * b[~ok]  # blocked direction: stay
            b = new
        self.belief = b

    def step(self, t: float, obs: Obs) -> Estimate:
        if self.t_last is not None:
            self._predict(max(t - self.t_last, 0.0))
        self.t_last = t
        heard = [(self.bidx[k], v) for k, v in obs.items() if k in self.bidx]
        if heard:
            idx = np.array([h[0] for h in heard])
            z = np.array([h[1] for h in heard])
            res = z[:, None] - self.offset_db - self.mu[idx, :]  # [heard, cell]
            m = len(heard)
            if self.offset_free and m >= 2:
                # marginalise a common offset c ~ N(0, s_o^2): removes the mean residual, keeps a weak prior on it
                mean = res.mean(axis=0)
                centred = res - mean
                s2, so2 = self.sigma ** 2, self.offset_sigma ** 2
                ll = -0.5 * (centred ** 2).sum(axis=0) / s2 - 0.5 * mean ** 2 / (so2 + s2 / m)
            else:
                ll = -0.5 * (res ** 2).sum(axis=0) / self.sigma ** 2
            if self.miss_weight > 0:
                silent = np.ones(len(self.names), dtype=bool)
                silent[idx] = False
                if silent.any():
                    excess = np.maximum(self.mu[silent, :] + self.offset_db - self.miss_rssi, 0.0)  # should have been heard this loudly
                    ll -= self.miss_weight * 0.5 * (np.minimum(excess, 2.5 * self.sigma) ** 2).sum(axis=0) / self.sigma ** 2
            ll -= ll.max()
            self.belief = self.belief * np.exp(ll)
            s = self.belief.sum()
            self.belief = self.belief / s if s > 0 else np.full(len(self.cells), 1.0 / len(self.cells))
            if self.offset_rate > 0 and m >= 3:
                # slow online estimate of the common offset (device gain, TX power setting): posterior-weighted mean residual
                self.offset_db += self.offset_rate * float(self.belief @ res.mean(axis=0))
            # never let a cell die completely: recovery after wrong convergence or teleport
            self.belief = (1 - self.floor) * self.belief + self.floor / len(self.cells)
        b = self.belief
        mean = b @ self.xy
        aisle_mass = np.bincount(self.cell_label, weights=b, minlength=self.n_labels)
        # point estimate: belief-weighted cell near the mean (keeps the estimate on walkable ground)
        near = (self.xy[:, 0] - mean[0]) ** 2 + (self.xy[:, 1] - mean[1]) ** 2
        j = int(np.argmin(near - 4.0 * b / b.max()))
        est = self.xy[j]
        conf = float(b[((self.xy[:, 0] - est[0]) ** 2 + (self.xy[:, 1] - est[1]) ** 2) <= self.conf_radius ** 2].sum())
        lab = int(self.cell_label[j])
        return Estimate(t, float(est[0]), float(est[1]), confidence=conf, aisle=lab,
                        aisle_prob=float(aisle_mass[lab]) if lab else 0.0)


class OffsetGridBayesFilter(GridBayesFilter):
    """Grid Bayes filter with a joint hypothesis over a common RSSI offset and a censored likelihood.

    State: (offset hypothesis, cell). The offset (device gain, TX power setting, mean model error)
    is static apart from a tiny diffusion. Heard beacons score with a Gaussian density, silent
    beacons with the probability of being below the receiver threshold (Tobit / censored model).
    This removes the bias of learning an offset only from the beacons that happened to be heard.
    """

    def __init__(self, *a, offsets: Sequence[float] = (-12, -9, -6, -3, 0, 3, 6, 9, 12), threshold_dbm: float = -95.0,
                 miss_sigma_db: float = 6.0, offset_diffusion: float = 0.002, **k):
        k.setdefault("offset_learn_rate", 0.0)
        super().__init__(*a, **k)
        self.offsets = np.array(offsets, dtype=float)
        self.threshold, self.miss_sigma, self.odiff = threshold_dbm, miss_sigma_db, offset_diffusion
        self.joint = np.full((len(self.offsets), len(self.cells)), 1.0 / (len(self.offsets) * len(self.cells)))

    def step(self, t: float, obs: Obs) -> Estimate:
        if self.t_last is not None:
            dt = max(t - self.t_last, 0.0)
            for o in range(len(self.offsets)):
                self.belief = self.joint[o]
                self._predict(dt)
                self.joint[o] = self.belief
            j = self.joint
            mixed = (1 - 2 * self.odiff) * j
            mixed[1:] += self.odiff * j[:-1]
            mixed[:-1] += self.odiff * j[1:]
            mixed[0] += self.odiff * j[0]
            mixed[-1] += self.odiff * j[-1]
            self.joint = mixed
        self.t_last = t
        heard = [(self.bidx[kk], v) for kk, v in obs.items() if kk in self.bidx]
        idx = np.array([h[0] for h in heard], dtype=int)
        z = np.array([h[1] for h in heard], dtype=float)
        silent = np.ones(len(self.names), dtype=bool)
        silent[idx] = False
        ll = np.zeros_like(self.joint)
        for o, c in enumerate(self.offsets):
            if len(heard):
                res = z[:, None] - c - self.mu[idx, :]
                ll[o] = -0.5 * (res ** 2).sum(axis=0) / self.sigma ** 2
            if silent.any() and self.miss_weight > 0:
                ll[o] += self.miss_weight * log_ndtr((self.threshold - c - self.mu[silent, :]) / self.miss_sigma).sum(axis=0)
        ll -= ll.max()
        self.joint = self.joint * np.exp(ll)
        self.joint /= self.joint.sum()
        self.joint = (1 - self.floor) * self.joint + self.floor / self.joint.size
        self.belief = self.joint.sum(axis=0)
        self.offset_db = float(self.joint.sum(axis=1) @ self.offsets)
        b = self.belief
        mean = b @ self.xy
        aisle_mass = np.bincount(self.cell_label, weights=b, minlength=self.n_labels)
        near = (self.xy[:, 0] - mean[0]) ** 2 + (self.xy[:, 1] - mean[1]) ** 2
        jx = int(np.argmin(near - 4.0 * b / b.max()))
        est = self.xy[jx]
        conf = float(b[((self.xy[:, 0] - est[0]) ** 2 + (self.xy[:, 1] - est[1]) ** 2) <= self.conf_radius ** 2].sum())
        lab = int(self.cell_label[jx])
        return Estimate(t, float(est[0]), float(est[1]), confidence=conf, aisle=lab,
                        aisle_prob=float(aisle_mass[lab]) if lab else 0.0)
