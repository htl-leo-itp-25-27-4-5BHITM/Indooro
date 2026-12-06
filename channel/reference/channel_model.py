"""Reference implementation of the deterministic part of the generator-side BLE channel model.

Standard library only. Normative text: channel/README.md. Distances in metres, levels in dBm, losses in dB.
Only generators use this model; estimators never import it (AD-6).
"""
from __future__ import annotations

import math
from typing import Iterable, Mapping, Sequence

# Registry of model terms. Vector cases and profiles name the terms they exercise or model.
DETERMINISTIC_TERMS = ("log_distance", "obstacle_per_metre", "obstacle_count", "obstacle_cap", "body_loss",
                       "offsets", "received", "quantize")
RANDOM_TERMS = ("shadow_field", "fast_fading", "beacon_offset", "packet_loss")
# EP-59: bystander shadowing and phone carry (simulated only). Agent positions are an input of the term.
CROWD_TERMS = ("crowd_shadow", "carry")
TERMS = DETERMINISTIC_TERMS + RANDOM_TERMS + CROWD_TERMS

# Parameters a case needs, by term. A case whose `params` lacks one of them is malformed.
REQUIRED_PARAMS = {
    "log_distance": ("p1m_dbm", "path_loss_n", "d0_m"),
    "obstacle_per_metre": ("obstacle_model", "shelf_loss_db_per_m", "max_shelf_loss_db"),
    "obstacle_count": ("obstacle_model", "shelf_loss_db", "max_shelf_loss_db"),
    "obstacle_cap": ("max_shelf_loss_db",),
    "body_loss": ("body_loss_db",),
    "offsets": (),
    "received": ("sensitivity_dbm",),
    "quantize": (),
    "crowd_shadow": ("crowd_loss_db", "crowd_loss_cap_db", "crowd_body_radius_m", "crowd_edge_m",
                     "crowd_exclude_radius_m"),
    "carry": ("pocket_loss_db",),
}


def path_loss_rssi(distance_m: float, p: Mapping[str, float]) -> float:
    """p1m - 10 n log10(max(d, d0))."""
    return p["p1m_dbm"] - 10.0 * p["path_loss_n"] * math.log10(max(distance_m, p["d0_m"]))


def obstacle_loss(p: Mapping[str, object], shelf_length_m: float = 0.0, crossings: int = 0) -> float:
    """Loss by shelving on the direct line. `per_metre`: dB/m times length, capped. `count`: dB per crossing, capped."""
    model = p.get("obstacle_model", "none")
    if model == "per_metre":
        return min(p["max_shelf_loss_db"], max(0.0, p["shelf_loss_db_per_m"] * shelf_length_m))
    if model == "count":
        return min(p["max_shelf_loss_db"], p["shelf_loss_db"] * crossings)
    return 0.0


def body_loss(delta_deg: float, p: Mapping[str, float]) -> float:
    """0 up to 90 degrees between heading and beacon bearing, then raised cosine up to body_loss_db at 180 degrees."""
    if p["body_loss_db"] <= 0:
        return 0.0
    delta = math.radians(abs(delta_deg))
    if delta <= math.pi / 2:
        return 0.0
    return p["body_loss_db"] * 0.5 * (1.0 - math.cos(2.0 * (delta - math.pi / 2)))


def mean_rssi(distance_m: float, p: Mapping[str, object], shelf_length_m: float = 0.0, crossings: int = 0,
              body_delta_deg: float = 0.0, offsets_db: Iterable[float] = ()) -> float:
    """Mean RSSI without random terms: path loss - obstacle loss - body loss + constant offsets."""
    rssi = path_loss_rssi(distance_m, p)
    rssi -= obstacle_loss(p, shelf_length_m, crossings)
    if p.get("body_loss_db", 0) > 0:
        rssi -= body_loss(body_delta_deg, p)
    return rssi + sum(offsets_db)


def is_received(rssi_dbm: float, p: Mapping[str, float]) -> bool:
    """Equality at the sensitivity limit is received."""
    return rssi_dbm >= p["sensitivity_dbm"]


def quantize(value: float) -> int:
    """Integer RSSI, round half to even (Python `round`)."""
    return int(round(value))


# ---------------------------------------------------------------- crowd_shadow and carry (EP-59)

def segment_distance(point: Sequence[float], a: Sequence[float], b: Sequence[float]) -> float:
    """Distance from `point` to the segment a-b (not to the line); a degenerate segment is the point a."""
    abx, aby = b[0] - a[0], b[1] - a[1]
    length2 = abx * abx + aby * aby
    if length2 == 0.0:
        return math.hypot(point[0] - a[0], point[1] - a[1])
    u = min(1.0, max(0.0, ((point[0] - a[0]) * abx + (point[1] - a[1]) * aby) / length2))
    return math.hypot(point[0] - (a[0] + u * abx), point[1] - (a[1] + u * aby))


def crowd_weight(s: float, p: Mapping[str, float]) -> float:
    """1 within the body radius r, raised cosine 0.5 (1 + cos(pi (s - r) / e)) over the edge e, 0 beyond."""
    r, e = p["crowd_body_radius_m"], p["crowd_edge_m"]
    if s <= r:
        return 1.0
    if s >= r + e:
        return 0.0
    return 0.5 * (1.0 + math.cos(math.pi * (s - r) / e))


def crowd_link_loss(receiver: Sequence[float], beacon: Sequence[float], agents: Iterable[Sequence[float]],
                    p: Mapping[str, float]) -> float:
    """min(cap, sum of crowd_loss_db * weight over agents); agents closer than crowd_exclude_radius_m to the receiver
    are ignored (the user's own body model covers that space)."""
    total = 0.0
    for agent in agents:
        if math.hypot(agent[0] - receiver[0], agent[1] - receiver[1]) < p["crowd_exclude_radius_m"]:
            continue
        total += p["crowd_loss_db"] * crowd_weight(segment_distance(agent, receiver, beacon), p)
    return min(p["crowd_loss_cap_db"], total)


def snapshot_blocking_probability(setup: Mapping[str, object], p: Mapping[str, float]) -> float:
    """1 - (1 - q)^N: q is the share of 1 m cell centres (x + 0.5, y + 0.5) of the open grid closer than r + e to the
    segment, N the number of uniformly placed agents."""
    width, height = int(setup["gridWidthM"]), int(setup["gridHeightM"])
    reach = p["crowd_body_radius_m"] + p["crowd_edge_m"]
    inside = sum(1 for y in range(height) for x in range(width)
                 if segment_distance((x + 0.5, y + 0.5), setup["receiver"], setup["beacon"]) < reach)
    return 1.0 - (1.0 - inside / (width * height)) ** int(setup["agents"])
