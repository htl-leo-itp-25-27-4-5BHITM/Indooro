#!/usr/bin/env python3
"""Crowd (EP-59) versus the AR(1) stand-in (EP-08): spread over time of the people-induced loss at a standing receiver.

Every number is SIMULATED (model in indooro_sim/crowd.py and signal.py, all crowd parameters but the single-body loss are
assumptions). The table says how the two stand-ins differ, not which is right. Fixed seeds; rerun gives identical output.

Usage: python experiments/crowd_vs_ar1.py [--seeds 20] [--duration 600]   (prints a Markdown table)
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from indooro_sim import crowd, params as P, rng, scenario  # noqa: E402
from indooro_sim.layout import grid_from_layout  # noqa: E402
from indooro_sim.signal import Beacon, SignalSimulator  # noqa: E402

RADIUS_M = 12.0     # beacons within this distance of the receiver count as audible links


def setup():
    doc = json.loads(scenario.BUILTIN_LAYOUTS["demo-supermarket"].read_text(encoding="utf-8"))
    grid = grid_from_layout(doc, "demo-supermarket")
    cells = crowd.walkable_cells(grid)
    cx, cy = grid.width / 2, grid.height / 2
    cell = min(cells, key=lambda c: (c[0] + 0.5 - cx) ** 2 + (c[1] + 0.5 - cy) ** 2)
    rx = (cell[0] + 0.5, cell[1] + 0.5)
    from indooro_sim.layout import plan_beacons_grid
    beacons = [(x, y) for _, x, y in plan_beacons_grid(grid, 8.0) if np.hypot(x - rx[0], y - rx[1]) <= RADIUS_M]
    return grid, rx, beacons


def crowd_row(profile, grid, rx, beacons, seeds, duration):
    p = P.build_crowd(scenario.load_crowd_profile(profile))
    t = np.arange(0.0, duration, 1.0)
    rxs = np.tile(rx, (len(t), 1))
    stds, frac, corr = [], [], []
    for seed in range(1, seeds + 1):
        model = crowd.CrowdModel(p, crowd.build_agents(grid, p, seed, duration + 1))
        series = np.array([model.loss_series(rxs, b, t) for b in beacons])
        stds.append(series.std(axis=1).mean())
        frac.append((series > 0).mean())
        c = np.corrcoef(series[series.std(axis=1) > 0])
        corr.append(c[np.triu_indices_from(c, 1)].mean() if c.shape[0] > 1 else float("nan"))
    return len(crowd.build_agents(grid, p, 1, 1.0)), float(np.mean(stds)), float(np.mean(frac)), float(np.nanmean(corr))


def ar1_row(sigma, tau, n_beacons, seeds, duration):
    t = np.arange(0.0, duration, 1.0)
    stds, corr = [], []
    for seed in range(1, seeds + 1):
        sim = SignalSimulator([Beacon(f"B{i}", 0.0, 0.0) for i in range(n_beacons)], P.SignalParams(sigma_people_db=sigma, tau_people_s=tau), seed)
        series = np.array([sim._temporal(b, t, 0) for b in sim.beacons])
        stds.append(series.std(axis=1).mean())
        c = np.corrcoef(series)
        corr.append(c[np.triu_indices_from(c, 1)].mean())
    return float(np.mean(stds)), float(np.mean(corr))


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n", 1)[0])
    ap.add_argument("--seeds", type=int, default=20)
    ap.add_argument("--duration", type=float, default=600.0)
    a = ap.parse_args(argv)
    grid, rx, beacons = setup()
    print(f"SIMULATED. Standing receiver at {rx} on `builtin:demo-supermarket`, {len(beacons)} beacons within {RADIUS_M:.0f} m, "
          f"{a.duration:.0f} s at 1 Hz, mean over {a.seeds} seeds. Loss in dB (a positive loss lowers the RSSI).\n")
    print("| stand-in | agents | mean std over time per link (dB) | share of time with loss > 0 | mean correlation between links |")
    print("|---|---|---|---|---|")
    for profile in ("light", "normal", "busy"):
        n, s, f, c = crowd_row(profile, grid, rx, beacons, a.seeds, a.duration)
        print(f"| crowd `{profile}` | {n} | {s:.2f} | {f:.3f} | {c:.2f} |")
    for sigma, tau in ((4.0, 10.0),):
        s, c = ar1_row(sigma, tau, len(beacons), a.seeds, a.duration)
        print(f"| AR(1) `crowd-body` (sigma {sigma:g} dB, tau {tau:g} s) | n/a | {s:.2f} | n/a (zero-mean, both signs) | {c:.2f} |")
    return 0


if __name__ == "__main__":
    sys.exit(main())
