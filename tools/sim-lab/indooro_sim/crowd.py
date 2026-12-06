"""Bystander crowd and phone-carry shadowing (EP-59, design D1 to D4). Opt-in, simulated, every parameter but the
single-body loss an assumption (see params.py and docs/MODEL.md).

Agents are seeded random tours on the walkable grid (stream `crowd`, keyed by the agent index alone). A body on the
receiver-beacon segment adds `crowd_loss_db` with a raised-cosine soft edge; the sum over agents is capped. Pure
functions: no wall clock, no global state. The planar model has no beacon height, no reflection or diffraction, and the
agents ignore each other and the shopper (declared limits).
"""
from __future__ import annotations

import math
from dataclasses import dataclass, field
from typing import Dict, List, Optional, Sequence, Tuple

import numpy as np

from . import params as P
from . import rng
from .layout import Cell, StoreGrid
from .walker import Walk, _main_cells


@dataclass(frozen=True)
class CrowdSpec:
    """Resolved crowd configuration: profile name, effective parameters and the explicit overrides."""
    profile: str
    params: P.CrowdParams
    overrides: Dict[str, object] = field(default_factory=dict)

    @property
    def active(self) -> bool:
        return self.params.crowd_density_per_100m2 > 0.0 or self.params.carry_mode != "hand"


def spec_json(spec: CrowdSpec, n_agents: Optional[int] = None, walkable_area_m2: Optional[int] = None) -> dict:
    """Effective configuration for world.json and the parameter hash (every crowd parameter with unit and class)."""
    out = {"profile": spec.profile, "overrides": dict(sorted(spec.overrides.items())), "origin": "simulated",
           "parameters": {k: {"value": getattr(spec.params, k), "unit": P.CROWD_PARAMS[k].unit,
                              "class": P.CROWD_PARAMS[k].source_class} for k in P.CROWD_FIELDS}}
    if n_agents is not None:
        out["agentCount"] = n_agents
        out["walkableAreaM2"] = walkable_area_m2
    return out


def walkable_cells(grid: StoreGrid) -> List[Cell]:
    """Cells agents start on and travel between: the largest connected walkable component (row-major order)."""
    return _main_cells(grid)


def agent_count(n_cells: int, p: P.CrowdParams) -> int:
    """N = round(density per 100 m2 * walkable area / 100); 1 cell = 1 m2."""
    return int(round(p.crowd_density_per_100m2 * n_cells / 100.0))


def _first_draws(r: np.random.Generator, n_cells: int, p: P.CrowdParams) -> Tuple[int, float, float]:
    """Draw order of every agent stream: start cell, speed, initial pause. Later draws are tour legs."""
    start = int(r.integers(n_cells))
    speed = float(np.clip(r.normal(p.crowd_speed_mean_mps, p.crowd_speed_sd_mps), p.crowd_speed_min_mps, p.crowd_speed_max_mps))
    pause0 = float(r.uniform(0.0, p.crowd_pause_max_s))
    return start, speed, pause0


def start_cells(grid: StoreGrid, p: P.CrowdParams, seed: int, n: Optional[int] = None) -> List[Cell]:
    """Start cell of every agent (the draw is the first of each agent's stream; cheap, no tour is built)."""
    cells = walkable_cells(grid)
    n = agent_count(len(cells), p) if n is None else n
    return [cells[_first_draws(rng.stream(seed, "crowd", k), len(cells), p)[0]] for k in range(n)]


def _tour(grid: StoreGrid, cells: Sequence[Cell], k: int, p: P.CrowdParams, seed: int, duration_s: float) -> Walk:
    r = rng.stream(seed, "crowd", k)
    start, speed, pause0 = _first_draws(r, len(cells), p)
    cur = cells[start]
    t = max(pause0, 1e-3)
    ts, pts = [0.0, t], [(cur[0] + 0.5, cur[1] + 0.5)] * 2
    step = 1.0 / speed
    while t < duration_s:
        target = cells[int(r.integers(len(cells)))]
        pause = float(r.uniform(p.crowd_pause_min_s, p.crowd_pause_max_s))
        for c in grid.shortest_path(cur, target)[1:]:
            t += step
            ts.append(t)
            pts.append((c[0] + 0.5, c[1] + 0.5))
        cur = target
        t += max(pause, 1e-3)
        ts.append(t)
        pts.append((cur[0] + 0.5, cur[1] + 0.5))
    return Walk(np.array(ts), np.array(pts, dtype=float), f"crowd-agent-{k}")


def build_agents(grid: StoreGrid, p: P.CrowdParams, seed: int, duration_s: float) -> List[Walk]:
    """`N` independent random tours covering `duration_s`. Agent k depends on (seed, k) only: raising the density keeps
    agents 0..N1-1 unchanged and a longer duration only extends the tours (common random numbers)."""
    cells = walkable_cells(grid)
    return [_tour(grid, cells, k, p, seed, duration_s) for k in range(agent_count(len(cells), p))]


def agent_positions(agents: Sequence[Walk], times: np.ndarray) -> np.ndarray:
    """Positions [n_agents, n_times, 2] (vectorised `np.interp` per agent, clamped outside the tour)."""
    t = np.asarray(times, dtype=float)
    out = np.empty((len(agents), len(t), 2))
    for i, a in enumerate(agents):
        out[i, :, 0] = np.interp(t, a.t, a.xy[:, 0])
        out[i, :, 1] = np.interp(t, a.t, a.xy[:, 1])
    return out


def link_loss_series(rx_xy: np.ndarray, beacon_xy: Tuple[float, float], agent_xy: np.ndarray, p: P.CrowdParams) -> np.ndarray:
    """Crowd loss in dB per packet. rx_xy [n, 2] receiver positions, agent_xy [n_agents, n, 2] agent positions at the
    packet times. Distance is to the segment receiver-beacon; agents closer than `crowd_exclude_radius_m` to the receiver
    are ignored; weights are 1 inside `crowd_body_radius_m`, a raised cosine over `crowd_edge_m`, 0 beyond; capped."""
    n = rx_xy.shape[0]
    if agent_xy.shape[0] == 0:
        return np.zeros(n)
    rx = rx_xy[None, :, :]
    seg = np.asarray(beacon_xy, dtype=float)[None, None, :] - rx
    length2 = (seg ** 2).sum(axis=2)
    rel = agent_xy - rx
    u = np.where(length2 > 0, (rel * seg).sum(axis=2) / np.where(length2 > 0, length2, 1.0), 0.0)
    u = np.clip(u, 0.0, 1.0)
    s = np.hypot(rel[..., 0] - u * seg[..., 0], rel[..., 1] - u * seg[..., 1])
    r, e = p.crowd_body_radius_m, p.crowd_edge_m
    w = np.where(s <= r, 1.0, np.where(s >= r + e, 0.0, 0.5 * (1.0 + np.cos(np.pi * (s - r) / e))))
    w = np.where(np.hypot(rel[..., 0], rel[..., 1]) < p.crowd_exclude_radius_m, 0.0, w)
    return np.minimum(p.crowd_loss_cap_db, p.crowd_loss_db * w.sum(axis=0))


def link_loss(rx: Tuple[float, float], beacon: Tuple[float, float], agents_xy: Sequence[Tuple[float, float]], p: P.CrowdParams) -> float:
    """Scalar form of `link_loss_series` (one receiver position, agent positions [(x, y)])."""
    a = np.asarray(agents_xy, dtype=float).reshape(-1, 1, 2)
    return float(link_loss_series(np.asarray([rx], dtype=float), beacon, a, p)[0])


class CrowdModel:
    """Agents plus parameters for one run; attached to `SignalSimulator`."""

    def __init__(self, params: P.CrowdParams, agents: Sequence[Walk], n_cells: int = 0):
        self.params = params
        self.agents = list(agents)
        self.n_cells = n_cells

    @property
    def carry_loss_db(self) -> float:
        return self.params.carry_loss_db

    def loss_series(self, rx_xy: np.ndarray, beacon_xy: Tuple[float, float], t: np.ndarray) -> np.ndarray:
        if not self.agents:
            return np.zeros(len(t))
        return link_loss_series(rx_xy, beacon_xy, agent_positions(self.agents, t), self.params)


def build_model(grid: StoreGrid, spec: CrowdSpec, seed: int, duration_s: float) -> CrowdModel:
    cells = walkable_cells(grid)
    return CrowdModel(spec.params, build_agents(grid, spec.params, seed, duration_s), len(cells))
