"""BLE RSSI signal model.

Model (all terms in dB, distance in metres):

    rssi = p1m - 10 n log10(max(d, d0)) - L_obstacle - L_body - L_crowd - L_carry + S(x) + T(t) + F + offset_device + offset_beacon + extra

    p1m            mean RSSI at 1 m in free line of sight
    n              path-loss exponent
    L_obstacle     attenuation by shelving on the direct line: default dB per metre inside shelving
                   plus a constant random extra per shelf element; alternative: dB per crossed element
    L_body         loss when the user's body is between phone and beacon (smooth function of angle)
    L_crowd        opt-in (EP-59): bystander bodies on the receiver-beacon segment, per packet time (crowd.py)
    L_carry        opt-in (EP-59): constant loss with the phone in a pocket (carry_mode)
    S(x)           slow shadowing: zero-mean Gaussian field, std sigma_shadow, exponential spatial
                   correlation with decorrelation distance d_corr (Gudmundson model), one field per beacon
    T(t)           optional AR(1) temporal term per beacon (std sigma_people_db, time constant tau_people_s), off by default
    F              fast fading per received packet: zero-mean, std sigma_fast, independent per packet
    offsets        constant per receiver model and per beacon unit

Packets are sent every `adv_interval_s` (plus 0-10 ms random delay as in the Bluetooth Core
Specification). A packet is lost with base probability `loss_base`, and always when its RSSI is
below the receiver sensitivity. The receiver model `ios_ranging` aggregates the packets of each
1 s window into one integer RSSI value (mean), like CoreLocation ranging reports about once per
second; a window without packets gives no sample.

Parameter values and their sources: indooro_sim/params.py and docs/MODEL.md. Randomness: indooro_sim/rng.py keyed streams.
"""
from __future__ import annotations

import math
from dataclasses import dataclass, field
from typing import Callable, Dict, List, Optional, Sequence, Tuple

import numpy as np

from . import params as _params
from . import rng as _rng

Point = Tuple[float, float]


# SignalParams is built from the parameter registry (indooro_sim/params.py); re-exported here for compatibility.
SignalParams = _params.SignalParams


def path_loss_rssi(d: np.ndarray | float, p: SignalParams) -> np.ndarray | float:
    d = np.maximum(d, p.d0_m)
    return p.p1m_dbm - 10.0 * p.path_loss_n * np.log10(d)


def invert_distance(rssi: np.ndarray | float, p1m: float, n: float) -> np.ndarray | float:
    return 10.0 ** ((p1m - np.asarray(rssi, dtype=float)) / (10.0 * n))


def body_loss(heading_rad: float, user: Point, beacon: Point, p: SignalParams) -> float:
    """Loss when the beacon is behind the user. Phone is held in front of the body.

    0 dB when the beacon is ahead, full `body_loss_db` when directly behind, raised-cosine in between.
    """
    if p.body_loss_db <= 0:
        return 0.0
    bearing = math.atan2(beacon[1] - user[1], beacon[0] - user[0])
    delta = abs((bearing - heading_rad + math.pi) % (2 * math.pi) - math.pi)
    if delta <= math.pi / 2:
        return 0.0
    return p.body_loss_db * 0.5 * (1 - math.cos(2 * (delta - math.pi / 2)))


class ShadowField:
    """Spatially correlated Gaussian shadowing for one beacon.

    Sum-of-sinusoids approximation of a Gaussian field with exponential autocorrelation
    exp(-|dx| / d_corr). Deterministic for a given seed, defined for every position, so two walks
    through the same place see the same shadowing (as in a real building).
    """

    def __init__(self, rng: np.random.Generator, sigma_db: float, d_corr_m: float, waves: int = 64):
        self.sigma = sigma_db
        # Spectral density of exp(-r/dc) in 2D: radial wavenumber k with pdf ~ k dc^2 / (1 + k^2 dc^2)^(3/2)
        u = rng.random(waves)
        k = np.sqrt(1.0 / (1.0 - u) ** 2 - 1.0) / max(d_corr_m, 1e-6)
        theta = rng.uniform(0, 2 * np.pi, waves)
        self.kx = k * np.cos(theta)
        self.ky = k * np.sin(theta)
        self.phase = rng.uniform(0, 2 * np.pi, waves)
        self.scale = math.sqrt(2.0 / waves)

    def at(self, x: float, y: float) -> float:
        if self.sigma <= 0:
            return 0.0
        return float(self.sigma * self.scale * np.sum(np.cos(self.kx * x + self.ky * y + self.phase)))

    def at_many(self, x: np.ndarray, y: np.ndarray) -> np.ndarray:
        if self.sigma <= 0:
            return np.zeros(len(x))
        arg = np.outer(x, self.kx) + np.outer(y, self.ky) + self.phase
        return self.sigma * self.scale * np.cos(arg).sum(axis=1)


Window = Tuple[float, float]


@dataclass
class Beacon:
    name: str
    x: float
    y: float
    minor: int = 0
    dead: Tuple[Window, ...] = ()                       # (from_s, to_s): no packets
    flaky: Tuple[Tuple[float, float, float], ...] = ()  # (from_s, to_s, extra loss probability)
    extra_offset_db: float = 0.0
    alive: Optional[Callable[[float], bool]] = None     # legacy scalar hook, used in addition to `dead`

    def alive_at(self, t: float) -> bool:
        if any(a <= t < b for a, b in self.dead):
            return False
        return True if self.alive is None else bool(self.alive(t))


@dataclass
class Sample:
    t: float
    beacon: str
    rssi: int
    packets: int


class SignalSimulator:
    """Generates per-packet and per-ranging-window RSSI for a moving receiver.

    All random draws come from `rng.stream(seed, name, beacon id, ...)`: removing or adding a beacon does not change
    the draws of any other beacon (design D5).
    """

    def __init__(self, beacons: Sequence[Beacon], params: SignalParams, seed: int, grid=None, crowd=None):
        self.beacons = list(beacons)
        self.p = params
        self.grid = grid
        self.crowd = crowd                      # crowd.CrowdModel or None (off: no code path of this term runs)
        self.seed = int(seed)
        self._elem_extra: Dict[Tuple[str, int], float] = {}
        self._loss_cache: Dict[Tuple[str, float, float], float] = {}
        self.fields: Dict[str, ShadowField] = {
            b.name: ShadowField(_rng.stream(self.seed, "shadow", b.name), params.sigma_shadow_db, params.d_corr_m)
            for b in self.beacons}
        self.unit_offset: Dict[str, float] = {
            b.name: float(_rng.stream(self.seed, "unit", b.name).normal(0, params.beacon_offset_sigma_db))
            for b in self.beacons}

    # ---- obstacles
    def _extra(self, beacon: str, element_id: int) -> float:
        key = (beacon, element_id)
        if key not in self._elem_extra:
            self._elem_extra[key] = float(_rng.stream(self.seed, "element", beacon, element_id).normal(0, self.p.shelf_loss_var_db))
        return self._elem_extra[key]

    def obstacle_loss(self, pos: Point, beacon: Point, name: str = "") -> float:
        p = self.p
        if self.grid is None or p.obstacle_model == "none":
            return 0.0
        key = (name, round(pos[0], 4), round(pos[1], 4))
        if key in self._loss_cache:
            return self._loss_cache[key]
        if p.obstacle_model == "count":
            loss = min(p.max_shelf_loss_db, p.shelf_loss_db * self.grid.crossings(pos, beacon))
        else:
            length, ids = self.grid.blocked_length(pos, beacon)
            loss = p.shelf_loss_db_per_m * length + sum(self._extra(name, i) for i in ids)
            loss = float(min(p.max_shelf_loss_db, max(0.0, loss)))
        self._loss_cache[key] = float(loss)
        return float(loss)

    def mean_rssi(self, b: Beacon, pos: Point, heading: Optional[float], t: Optional[float] = None) -> float:
        """Mean RSSI without fast fading and temporal term (path loss, shelves, body, shadowing, offsets)."""
        p = self.p
        d = math.hypot(pos[0] - b.x, pos[1] - b.y)
        rssi = float(path_loss_rssi(d, p))
        rssi -= self.obstacle_loss(pos, (b.x, b.y), b.name)
        if heading is not None:
            rssi -= body_loss(heading, pos, (b.x, b.y), p)
        if self.crowd is not None and t is not None:
            rssi -= float(self.crowd.loss_series(np.asarray([pos], dtype=float), (b.x, b.y), np.asarray([t]))[0])
            rssi -= self.crowd.carry_loss_db
        rssi += self.fields[b.name].at(*pos)
        rssi += p.device_offset_db + self.unit_offset[b.name] + b.extra_offset_db
        return rssi

    # ---- packets
    def packets_vec(self, pose_many: Callable[[np.ndarray], Tuple[np.ndarray, np.ndarray]], t0: float, t1: float,
                    run: int = 0) -> List[Tuple[float, str, float]]:
        """Per-packet stream [(t, beacon, rssi_float)]. `pose_many(t[n]) -> (xy[n, 2], heading[n])`, NaN heading = unknown."""
        p = self.p
        out: List[Tuple[float, str, float]] = []
        n = int((t1 - t0) / p.adv_interval_s) + 2
        for b in self.beacons:
            r = _rng.stream(self.seed, "packets", b.name, run)
            start = r.uniform(0, p.adv_interval_s)
            delay = r.uniform(0, 0.010, n)
            lost = r.random(n)
            fast = r.normal(0, p.sigma_fast_db, n)
            flaky_u = _rng.stream(self.seed, "failures", b.name, run).random(n)
            t = t0 + start + np.concatenate(([0.0], np.cumsum(p.adv_interval_s + delay[:-1])))
            keep = (t < t1) & (lost >= p.loss_base)
            for a, z, prob in b.flaky:
                keep &= ~((t >= a) & (t < z) & (flaky_u < prob))
            for a, z in b.dead:
                keep &= ~((t >= a) & (t < z))
            if b.alive is not None:
                keep &= np.array([bool(b.alive(float(x))) for x in t])
            idx = np.nonzero(keep)[0]
            if idx.size == 0:
                continue
            t = t[idx]
            xy, heading = pose_many(t)
            rssi = self._mean_many(b, xy, heading, t) + fast[idx]
            if p.sigma_people_db > 0:
                rssi = rssi + self._temporal(b, t, run)
            ok = rssi >= p.sensitivity_dbm
            out.extend((float(tt), b.name, float(rr)) for tt, rr in zip(t[ok], rssi[ok]))
        out.sort(key=lambda r: (r[0], r[1]))
        return out

    def _mean_many(self, b: Beacon, xy: np.ndarray, heading: np.ndarray, t: Optional[np.ndarray] = None) -> np.ndarray:
        p = self.p
        dx, dy = xy[:, 0] - b.x, xy[:, 1] - b.y
        d = np.maximum(np.hypot(dx, dy), p.d0_m)
        rssi = p.p1m_dbm - 10.0 * p.path_loss_n * np.log10(d)
        if self.grid is not None and p.obstacle_model != "none":
            rssi = rssi - np.array([self.obstacle_loss((float(x), float(y)), (b.x, b.y), b.name) for x, y in xy])
        if p.body_loss_db > 0:
            bearing = np.arctan2(-dy, -dx)  # direction user -> beacon
            delta = np.abs((bearing - heading + np.pi) % (2 * np.pi) - np.pi)
            loss = p.body_loss_db * 0.5 * (1 - np.cos(2 * (delta - np.pi / 2)))
            loss = np.where(np.isnan(heading) | (delta <= np.pi / 2), 0.0, loss)
            rssi = rssi - loss
        if self.crowd is not None and t is not None:
            rssi = rssi - self.crowd.loss_series(xy, (b.x, b.y), t) - self.crowd.carry_loss_db
        rssi = rssi + self.fields[b.name].at_many(xy[:, 0], xy[:, 1])
        return rssi + p.device_offset_db + self.unit_offset[b.name] + b.extra_offset_db

    def _temporal(self, b: Beacon, t: np.ndarray, run: int) -> np.ndarray:
        """AR(1) term T_b(t) sampled at the packet times: exact discretisation of an OU process."""
        p = self.p
        eps = _rng.stream(self.seed, "people", b.name, run).normal(0, 1, len(t))
        out = np.empty(len(t))
        cur = p.sigma_people_db * eps[0]
        out[0] = cur
        for k in range(1, len(t)):
            phi = math.exp(-(t[k] - t[k - 1]) / p.tau_people_s)
            cur = phi * cur + math.sqrt(max(0.0, 1.0 - phi * phi)) * p.sigma_people_db * eps[k]
            out[k] = cur
        return out

    def packets(self, pose_at: Callable[[float], Tuple[Point, Optional[float]]], t0: float, t1: float,
                run: int = 0) -> List[Tuple[float, str, float]]:
        """Scalar-pose compatibility wrapper around `packets_vec`."""
        def many(t):
            xy = np.empty((len(t), 2))
            hd = np.empty(len(t))
            for k, tt in enumerate(t):
                (x, y), h = pose_at(float(tt))
                xy[k] = (x, y)
                hd[k] = np.nan if h is None else h
            return xy, hd
        return self.packets_vec(many, t0, t1, run)

    def ios_ranging(self, pose_at: Callable[[float], Tuple[Point, Optional[float]]], t0: float, t1: float,
                    run: int = 0) -> List[Sample]:
        """One integer RSSI per beacon and ranging window (mean of the window's packets)."""
        from .observation import aggregate
        return [Sample(t, name, rssi, n) for t, name, rssi, n in
                aggregate(self.packets(pose_at, t0, t1, run), t0, 1.0)]
