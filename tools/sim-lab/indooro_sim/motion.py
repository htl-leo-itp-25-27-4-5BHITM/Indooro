"""Motion simulation for pedestrian dead reckoning (EP-27, design D3 and D4): `step` and `heading` lines.

Pure functions of a `Walk`, a resolved `MotionSpec` and the seed. Random draws come from the named stream `motion`
with the sub-keys `person`, `step` and `heading` (a second key part names the draw kind, so no draw depends on the
walk length or on any BLE stream). No wall clock and no global state. Every number is an assumption (see params.py);
the output is simulated.

Conventions: positions in layout metres (x right, y down). The bearing is measured clockwise from layout up (-y):
a walk along +x has bearing 90. `north_offset_deg` is added to every reported bearing.
"""
from __future__ import annotations

import math
from dataclasses import dataclass, field
from typing import Dict, List, Tuple

import numpy as np

from . import params as P
from . import rng
from .walker import Walk

STEP_SOURCE = "pedometer"
HEADING_SOURCE = "compass"
SPEED_STANDING_MPS = 0.05


@dataclass(frozen=True)
class Zone:
    x: float
    y: float
    w: float
    h: float
    bias_deg: float = 0.0
    extra_noise_deg: float = 0.0
    accuracy_add_deg: float = 0.0
    invalid: bool = False

    def contains(self, x: np.ndarray, y: np.ndarray) -> np.ndarray:
        return (x >= self.x) & (x < self.x + self.w) & (y >= self.y) & (y < self.y + self.h)


@dataclass(frozen=True)
class MotionSpec:
    profile: str
    params: P.MotionParams
    overrides: Dict[str, float] = field(default_factory=dict)
    cart: bool = False
    facing_bearing_deg: float = 0.0
    zones: Tuple[Zone, ...] = ()
    reset_times_s: Tuple[float, ...] = ()

    @property
    def effective_p_miss(self) -> float:
        return self.params.cart_p_miss if self.cart else self.params.p_miss


def spec_json(spec: MotionSpec) -> dict:
    """Effective motion configuration for world.json and the parameter hash (every registry parameter, with class)."""
    vals = {k: getattr(spec.params, k) for k in P.MOTION_FIELDS}
    return {"profile": spec.profile, "overrides": dict(sorted(spec.overrides.items())), "cart": spec.cart,
            "facingBearingDeg": spec.facing_bearing_deg,
            "parameters": {k: {"value": vals[k], "unit": P.MOTION_PARAMS[k].unit, "class": P.MOTION_PARAMS[k].source_class}
                           for k in P.MOTION_FIELDS},
            "disturbanceZones": [{"x": z.x, "y": z.y, "w": z.w, "h": z.h, "biasDeg": z.bias_deg,
                                  "extraNoiseDeg": z.extra_noise_deg, "accuracyAddDeg": z.accuracy_add_deg,
                                  "invalid": z.invalid} for z in spec.zones],
            "stepCounterResetsS": list(spec.reset_times_s)}


def wrap180(a):
    return (np.asarray(a) + 180.0) % 360.0 - 180.0


# ---------------------------------------------------------------- person

def person_draws(seed: int) -> Tuple[float, float, float]:
    """(step length z, heading bias z, report phase u): fixed order, independent of the walk."""
    g = rng.stream(seed, "motion", "person")
    z_len = float(g.normal())
    z_bias = float(g.normal())
    u_phase = float(g.random())
    return z_len, z_bias, u_phase


# ---------------------------------------------------------------- steps

def _path(walk: Walk, duration: float) -> Tuple[np.ndarray, np.ndarray]:
    seg = np.hypot(*(walk.xy[1:] - walk.xy[:-1]).T)
    s = np.concatenate([[0.0], np.cumsum(seg)])
    return walk.t.astype(float), s


def _speed_at(walk: Walk, t: np.ndarray) -> np.ndarray:
    dt = np.diff(walk.t)
    seg = np.hypot(*(walk.xy[1:] - walk.xy[:-1]).T)
    v = np.where(dt > 0, seg / np.where(dt > 0, dt, 1.0), 0.0)
    i = np.minimum(np.searchsorted(walk.t, t, side="right") - 1, len(v) - 1)
    out = v[np.maximum(i, 0)]
    return np.where(t >= walk.t[-1], 0.0, out)


def step_lines(walk: Walk, spec: MotionSpec, seed: int, duration: float, start_epoch: float) -> List[dict]:
    p = spec.params
    z_len, _z_bias, u_phase = person_draws(seed)
    s_lo, s_hi = P.MOTION_PARAMS["step_length_m"].low, P.MOTION_PARAMS["step_length_m"].high
    l_person = float(np.clip(p.step_length_m * (1.0 + p.step_length_person_sd * z_len), s_lo, s_hi))
    t_v, s_v = _path(walk, duration)
    total = float(s_v[-1])
    # true steps: cumulative thresholds from per-step lengths (prefix-consistent draws, independent of the walk length)
    n = int(math.ceil(total / (0.5 * l_person))) + 2
    gl = rng.stream(seed, "motion", "step", "length")
    lengths = l_person * np.maximum(0.5, 1.0 + p.step_length_within_sd * gl.normal(size=n))
    cum = np.cumsum(lengths)
    keep = cum <= total + 1e-12
    cum, lengths = cum[keep], lengths[keep]
    idx = np.searchsorted(s_v, cum, side="left")
    idx = np.clip(idx, 1, len(s_v) - 1)
    ds = s_v[idx] - s_v[idx - 1]
    frac = np.where(ds > 0, (cum - s_v[idx - 1]) / np.where(ds > 0, ds, 1.0), 1.0)
    t_true = t_v[idx - 1] + frac * (t_v[idx] - t_v[idx - 1])
    # detection and latency (draws sized to the true step count; prefix-consistent)
    miss = rng.stream(seed, "motion", "step", "miss").random(size=len(cum))
    lat = rng.stream(seed, "motion", "step", "latency").normal(size=len(cum))
    counted = miss >= spec.effective_p_miss
    t_vis = t_true + np.maximum(0.0, p.step_latency_s + p.step_latency_sd * lat)
    vis_t, vis_d = t_vis[counted], lengths[counted]
    # false steps while standing
    if p.false_step_rate_hz > 0:
        gf = rng.stream(seed, "motion", "step", "false")
        times, tt = [], 0.0
        while True:
            tt += float(gf.exponential(1.0 / p.false_step_rate_hz))
            if tt > duration:
                break
            times.append(tt)
        f_t = np.array(times)
        if len(f_t):
            f_lat = rng.stream(seed, "motion", "step", "falselatency").normal(size=len(f_t))
            ok = _speed_at(walk, f_t) < SPEED_STANDING_MPS
            f_vis = f_t + np.maximum(0.0, p.step_latency_s + p.step_latency_sd * f_lat)
            vis_t = np.concatenate([vis_t, f_vis[ok]])
            vis_d = np.concatenate([vis_d, np.full(int(ok.sum()), l_person)])
    order = np.argsort(vis_t, kind="stable")
    vis_t, vis_d = vis_t[order], vis_d[order]
    cum_dist = np.concatenate([[0.0], np.cumsum(vis_d)]) * (1.0 + p.distance_bias)
    # batching: reports on phase + k * period
    period = p.step_report_period_s
    phase = round(u_phase * period, 3)
    n_rep = int(math.floor((duration - phase) / period + 1e-9)) + 1 if duration >= phase else 0
    reports = np.round(phase + np.arange(max(n_rep, 0)) * period, 3)
    counts = np.searchsorted(vis_t, reports, side="right")        # visible steps per report
    resets = sorted(spec.reset_times_s)
    base_n, base_d = np.zeros(len(reports), dtype=int), np.zeros(len(reports))
    for r_t in resets:
        j = int(np.searchsorted(reports, r_t, side="left"))
        if j < len(reports):
            base_n[j:] = counts[j]
            base_d[j:] = cum_dist[counts[j]]
    shown_n = counts - base_n
    shown_d = cum_dist[counts] - base_d
    lines = [{"type": "step", "t": start_epoch, "steps": 0, "distance": 0.0, "source": STEP_SOURCE}]
    last = 0
    for t, k, d in zip(reports, shown_n, shown_d):
        if int(k) != last:
            lines.append({"type": "step", "t": start_epoch + float(t), "steps": int(k),
                          "distance": round(float(d), 2) + 0.0, "source": STEP_SOURCE})
            last = int(k)
    return lines


# ---------------------------------------------------------------- heading

def true_bearing_deg(walk: Walk, t: np.ndarray, facing_deg: float) -> Tuple[np.ndarray, np.ndarray]:
    """(positions, bearing in degrees clockwise from layout up): atan2(dx, -dy) of the moving direction."""
    xy, ang = walk.pose_many(t)
    b = np.degrees(np.arctan2(np.cos(ang), -np.sin(ang)))
    b = np.where(np.isnan(ang), facing_deg, b)
    return xy, b


def heading_lines(walk: Walk, spec: MotionSpec, seed: int, duration: float, start_epoch: float) -> List[dict]:
    p = spec.params
    _z_len, z_bias, _u = person_draws(seed)
    bias = p.heading_bias_sd_deg * z_bias
    dt = 1.0 / p.heading_rate_hz
    n = int(math.floor(duration * p.heading_rate_hz + 1e-9)) + 1
    t = np.arange(n) * dt
    xy, b = true_bearing_deg(walk, t, spec.facing_bearing_deg)
    drift_z = rng.stream(seed, "motion", "heading", "drift").normal(size=n)
    noise_z = rng.stream(seed, "motion", "heading", "noise").normal(size=n)
    zone_z = rng.stream(seed, "motion", "heading", "zone").normal(size=n)
    drop_u = rng.stream(seed, "motion", "heading", "dropout").random(size=n)
    k_lag = 1.0 - math.exp(-dt / p.heading_lag_s)
    phi = math.exp(-dt / p.heading_drift_tau_s)
    innov = p.heading_drift_sd_deg * math.sqrt(1.0 - phi * phi)
    h = float(b[0])
    x = p.heading_drift_sd_deg * float(drift_z[0])
    zone_bias = np.zeros(n)
    zone_noise = np.zeros(n)
    acc_add = np.zeros(n)
    invalid = np.zeros(n, dtype=bool)
    for z in spec.zones:
        inside = z.contains(xy[:, 0], xy[:, 1])
        zone_bias += np.where(inside, z.bias_deg, 0.0)
        zone_noise += np.where(inside, z.extra_noise_deg * zone_z, 0.0)
        acc_add += np.where(inside, z.accuracy_add_deg, 0.0)
        invalid |= inside & z.invalid
    lines: List[dict] = []
    for i in range(n):
        if i > 0:
            h += k_lag * float(wrap180(b[i] - h))
            x = phi * x + innov * float(drift_z[i])
        if drop_u[i] < p.heading_dropout_prob:
            continue
        deg = (h + bias + x + p.heading_noise_sd_deg * float(noise_z[i]) + float(zone_bias[i]) + float(zone_noise[i])
               + p.north_offset_deg) % 360.0
        deg = round(deg, 2)
        if deg >= 360.0:
            deg = 0.0
        acc = -1.0 if invalid[i] else p.heading_accuracy_base_deg + float(acc_add[i])
        lines.append({"type": "heading", "t": start_epoch + float(t[i]), "degrees": deg + 0.0, "accuracy": acc + 0.0,
                      "source": HEADING_SOURCE})
    return lines


def motion_lines(walk: Walk, spec: MotionSpec, seed: int, duration: float, start_epoch: float) -> List[dict]:
    return (step_lines(walk, spec, seed, duration, start_epoch)
            + heading_lines(walk, spec, seed, duration, start_epoch))
