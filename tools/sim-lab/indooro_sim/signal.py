"""BLE RSSI signal model.

Model (all terms in dB, distance in metres):

    rssi = p1m - 10 n log10(max(d, d0)) - L_obstacle - L_body + S(x) + F(t) + offset_device + offset_beacon

    p1m            mean RSSI at 1 m in free line of sight
    n              path-loss exponent
    L_obstacle     attenuation by shelving on the direct line: default dB per metre inside shelving
                   plus a constant random extra per shelf element; alternative: dB per crossed element
    L_body         loss when the user's body is between phone and beacon (smooth function of angle)
    S(x)           slow shadowing: zero-mean Gaussian field, std sigma_shadow, exponential spatial
                   correlation with decorrelation distance d_corr (Gudmundson model), one field per beacon
    F(t)           fast fading per received packet: zero-mean, std sigma_fast, independent per packet
    offsets        constant per receiver model and per beacon unit

Packets are sent every `adv_interval_s` (plus 0-10 ms random delay as in the Bluetooth Core
Specification). A packet is lost with base probability `loss_base`, and always when its RSSI is
below the receiver sensitivity. The receiver model `ios_ranging` aggregates the packets of each
1 s window into one integer RSSI value (mean), like CoreLocation ranging reports about once per
second; a window without packets gives no sample.

Parameter values and their sources: see docs/engineering/research/beacon-signal/PARAMETERS.md.
"""
from __future__ import annotations

import math
from dataclasses import dataclass, field, replace
from typing import Callable, Dict, List, Optional, Sequence, Tuple

import numpy as np

Point = Tuple[float, float]


@dataclass(frozen=True)
class SignalParams:
    p1m_dbm: float = -65.0
    path_loss_n: float = 2.3
    d0_m: float = 0.3
    sigma_shadow_db: float = 5.0
    d_corr_m: float = 3.0
    sigma_fast_db: float = 3.5
    shelf_loss_db: float = 6.0          # obstacle_model "count": loss per crossed blocking element
    max_shelf_loss_db: float = 24.0
    obstacle_model: str = "per_metre"   # "per_metre" | "count" | "none"
    shelf_loss_db_per_m: float = 2.0    # obstacle_model "per_metre": loss per metre inside shelving
    shelf_loss_var_db: float = 1.5      # std of a constant extra loss per crossed element (stock differs)
    body_loss_db: float = 10.0
    device_offset_db: float = 0.0
    beacon_offset_sigma_db: float = 1.5
    adv_interval_s: float = 0.5
    loss_base: float = 0.1
    sensitivity_dbm: float = -95.0
    ranging_period_s: float = 1.0

    def with_(self, **kw) -> "SignalParams":
        return replace(self, **kw)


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


@dataclass
class Beacon:
    name: str
    x: float
    y: float
    minor: int = 0
    alive: Callable[[float], bool] = lambda t: True
    extra_offset_db: float = 0.0


@dataclass
class Sample:
    t: float
    beacon: str
    rssi: int
    packets: int


class SignalSimulator:
    """Generates per-packet and per-ranging-window RSSI for a moving receiver."""

    def __init__(self, beacons: Sequence[Beacon], params: SignalParams, seed: int,
                 grid=None):
        self.beacons = list(beacons)
        self.p = params
        self.grid = grid
        self._elem_extra: Dict[int, float] = {}
        root = np.random.SeedSequence(seed)
        env_seed, unit_seed, self._run_seed = root.spawn(3)
        env_rng = np.random.default_rng(env_seed)
        self._elem_rng = np.random.default_rng(env_seed.spawn(1)[0])
        unit_rng = np.random.default_rng(unit_seed)
        self.fields: Dict[str, ShadowField] = {
            b.name: ShadowField(env_rng, params.sigma_shadow_db, params.d_corr_m) for b in self.beacons}
        self.unit_offset: Dict[str, float] = {
            b.name: float(unit_rng.normal(0, params.beacon_offset_sigma_db)) for b in self.beacons}

    def obstacle_loss(self, pos: Point, beacon: Point) -> float:
        p = self.p
        if self.grid is None or p.obstacle_model == "none":
            return 0.0
        if p.obstacle_model == "count":
            return min(p.max_shelf_loss_db, p.shelf_loss_db * self.grid.crossings(pos, beacon))
        length, ids = self.grid.blocked_length(pos, beacon)
        loss = p.shelf_loss_db_per_m * length
        for i in ids:
            if i not in self._elem_extra:
                self._elem_extra[i] = float(np.random.default_rng([i, int(self._elem_rng.bit_generator.seed_seq.entropy) % (2**32)]).normal(0, p.shelf_loss_var_db))
            loss += self._elem_extra[i]
        return float(min(p.max_shelf_loss_db, max(0.0, loss)))

    def mean_rssi(self, b: Beacon, pos: Point, heading: Optional[float]) -> float:
        p = self.p
        d = math.hypot(pos[0] - b.x, pos[1] - b.y)
        rssi = float(path_loss_rssi(d, p))
        rssi -= self.obstacle_loss(pos, (b.x, b.y))
        if heading is not None:
            rssi -= body_loss(heading, pos, (b.x, b.y), p)
        rssi += self.fields[b.name].at(*pos)
        rssi += p.device_offset_db + self.unit_offset[b.name] + b.extra_offset_db
        return rssi

    def packets(self, pose_at: Callable[[float], Tuple[Point, Optional[float]]], t0: float, t1: float,
                run: int = 0) -> List[Tuple[float, str, float]]:
        """Per-packet stream [(t, beacon, rssi_float)] between t0 and t1."""
        p = self.p
        rng = np.random.default_rng(np.random.SeedSequence(entropy=self._run_seed.entropy,
                                                           spawn_key=self._run_seed.spawn_key + (run,)))
        out: List[Tuple[float, str, float]] = []
        for b in self.beacons:
            t = t0 + float(rng.uniform(0, p.adv_interval_s))
            while t < t1:
                if b.alive(t) and rng.random() >= p.loss_base:
                    pos, heading = pose_at(t)
                    rssi = self.mean_rssi(b, pos, heading) + float(rng.normal(0, p.sigma_fast_db))
                    if rssi >= p.sensitivity_dbm:
                        out.append((t, b.name, rssi))
                t += p.adv_interval_s + float(rng.uniform(0, 0.010))
        out.sort(key=lambda r: r[0])
        return out

    def ios_ranging(self, pose_at: Callable[[float], Tuple[Point, Optional[float]]], t0: float, t1: float,
                    run: int = 0) -> List[Sample]:
        """One integer RSSI per beacon and ranging window (mean of the window's packets)."""
        p = self.p
        buckets: Dict[Tuple[int, str], List[float]] = {}
        for t, name, rssi in self.packets(pose_at, t0, t1, run):
            buckets.setdefault((int((t - t0) / p.ranging_period_s), name), []).append(rssi)
        out = [Sample(t0 + (k + 1) * p.ranging_period_s, name, int(round(float(np.mean(v)))), len(v))
               for (k, name), v in buckets.items()]
        out.sort(key=lambda s: (s.t, s.beacon))
        return out
