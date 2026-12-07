"""Generates the cross-check vectors of the Swift GridBayesEstimator (change add-grid-bayes-position-estimator).

RESEARCH TOOL, simulated data only. Runs the Python prototype `indooro_sim.estimators.OffsetGridBayesFilter` with
explicit parameters on small layouts and seeded traces and writes one JSON file per vector. The Swift tests
(`GridBayesCrossCheckTests`) replay the same observations and compare per step; `tests/test_gridbayes_vectors.py`
regenerates the files into a temp directory and compares them with the committed ones (1e-12).

Pinned library versions (see tools/sim-lab/constraints.txt): numpy 2.5.5, scipy 1.18.1.

    python -I tools/sim-lab/experiments/make_gridbayes_vectors.py --out <dir>

Layouts: `store` 12 x 8 (two shelf rows made of two elements each, outer aisles and a 2 m corridor), `hall` 24 x 6
(teleport), `free` 10 x 3 (no shelves, the examples of the spec), `wall` 12 x 6 (one wall element with a gap),
`single` (store with one beacon). Every number is SIMULATED model output.
"""
from __future__ import annotations

import argparse
import json
import math
import sys
from pathlib import Path

import numpy as np
import scipy
from scipy.special import log_ndtr

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

from indooro_sim.estimators import OffsetGridBayesFilter  # noqa: E402
from indooro_sim.layout import grid_from_layout  # noqa: E402

SCHEMA = "indooro-gridbayes-vectors/1"
PINNED = {"numpy": "2.5.5", "scipy": "1.18.1"}

# explicit parameters of the vectors (design D10); not the library defaults
PARAMS = dict(
    offsets=[float(o) for o in range(-12, 13, 3)], p1m=-65.0, n=2.3, sigma_db=7.0, shelf_loss_db=3.0,
    max_shelf_loss_db=24.0, miss_weight=1.0, threshold_dbm=-95.0, miss_sigma_db=6.0, speed_mps=1.3,
    floor_prob=1e-4, offset_diffusion=0.002, conf_radius=3.0, d0=0.3,
)


def shelf(x, y, w, h):
    return {"type": "shelf", "x": x, "y": y, "width": w, "height": h}


def layout(width, height, elements):
    return {"shopName": "vector", "gridSize": {"width": width, "height": height}, "elements": elements}


LAYOUTS = {
    "store": layout(12, 8, [shelf(2, 2, 4, 1), shelf(6, 2, 4, 1), shelf(2, 5, 4, 1), shelf(6, 5, 4, 1)]),
    "hall": layout(24, 6, [shelf(3, 1, 8, 1), shelf(12, 1, 8, 1)]),
    "free": layout(10, 3, []),
    "wall": layout(12, 6, [{"type": "wall", "x": 6, "y": 0, "width": 1, "height": 5}]),
}

BEACONS = {
    "store": [("B1", 0.5, 3.5), ("B2", 11.5, 3.5), ("B3", 6.5, 0.5), ("B4", 6.5, 7.5)],
    "hall": [("B1", 0.5, 3.5), ("B2", 23.5, 3.5), ("B3", 12.5, 5.5), ("B4", 12.5, 0.5)],
    "free": [("B1", 0.5, 1.5), ("B2", 9.5, 1.5)],
    "wall": [("B1", 0.5, 2.5), ("B2", 11.5, 2.5), ("B3", 3.5, 5.5)],
    "single": [("B1", 0.5, 3.5)],
    "shelf": [("B1", 0.5, 3.5), ("B2", 3.5, 2.5), ("B3", 11.5, 3.5), ("B4", 6.5, 7.5)],
}


def build(layout_name: str, beacons):
    key = "store" if layout_name in ("single", "shelf") else layout_name
    grid = grid_from_layout(LAYOUTS[key], layout_name)
    filt = OffsetGridBayesFilter(grid, beacons, **PARAMS)
    return grid, filt


def model_obs(filt, cell_xy, offset=0.0, names=None, extra=None):
    """Noise-free observation at a point: the prototype's mu table at the nearest cell centre, plus `offset`."""
    d = [(filt.xy[i, 0] - cell_xy[0]) ** 2 + (filt.xy[i, 1] - cell_xy[1]) ** 2 for i in range(len(filt.xy))]
    i = int(np.argmin(d))
    out = {}
    for j, name in enumerate(filt.names):
        if names is not None and name not in names:
            continue
        out[name] = float(filt.mu[j, i]) + offset + (extra or {}).get(name, 0.0)
    return out


def readout(filt):
    b = filt.belief
    xy = filt.xy
    mean = b @ xy
    near = (xy[:, 0] - mean[0]) ** 2 + (xy[:, 1] - mean[1]) ** 2
    score = near - 4.0 * b / b.max()
    order = np.argsort(score, kind="stable")
    j = int(order[0])
    margin = float(score[order[1]] - score[order[0]]) if len(order) > 1 else float("inf")
    second = int(order[1]) if len(order) > 1 else j
    est = xy[j]
    conf = float(b[((xy[:, 0] - est[0]) ** 2 + (xy[:, 1] - est[1]) ** 2) <= filt.conf_radius ** 2].sum())
    aisle_mass = np.bincount(filt.cell_label, weights=b, minlength=filt.n_labels)
    dx, dy = xy[:, 0] - mean[0], xy[:, 1] - mean[1]
    spread = math.sqrt(float((b * dx * dx).sum() + (b * dy * dy).sum()))
    return {
        "marginal": b.tolist(), "offsetMarginal": filt.joint.sum(axis=1).tolist(), "mean": [float(mean[0]), float(mean[1])],
        "estimateIndex": j, "estimateSecondIndex": second, "estimateMargin": margin, "confidence": conf, "aisleMass": aisle_mass.tolist(),
        "spreadRadius": spread, "offsetMeanDb": float(filt.joint.sum(axis=1) @ filt.offsets),
    }


def run(name, description, layout_name, beacons, trace, extra=None, initial_point_mass=None, params=None):
    """trace: list of (t, observations dict)."""
    grid, filt = build(layout_name, beacons)
    overrides = {}
    if params:
        for k, v in params.items():
            setattr(filt, k, v)
            overrides[{"floor": "floor_prob", "odiff": "offset_diffusion"}.get(k, k)] = v
    cells = filt.cells
    steps = []
    if initial_point_mass is not None:
        filt.joint[:] = 0.0
        filt.joint[:, cells.index(tuple(initial_point_mass))] = 1.0 / len(filt.offsets)
        filt.t_last = 0.0
    for t, obs in trace:
        obs = {k: round(float(v), 4) for k, v in obs.items()}
        filt.step(t, obs)
        steps.append({"t": t, "observations": obs, "expected": readout(filt)})
    flat = lambda a: [int(v) for v in a.reshape(-1).tolist()]  # noqa: E731
    doc = {
        "schema": SCHEMA, "name": name, "description": description,
        "generator": {"script": "tools/sim-lab/experiments/make_gridbayes_vectors.py", "pinned": PINNED,
                      "origin": "simulated"},
        "grid": {"width": grid.width, "height": grid.height, "blocked": flat(grid.blocked.astype(np.int64)),
                 "blockedElementId": flat(grid.obstacle_id), "aisleLabel": flat(filt.grid.aisle_labels())},
        "beacons": [{"name": n, "x": x, "y": y} for n, x, y in beacons],
        "parameters": {**PARAMS, **overrides, "initialPointMass": initial_point_mass, "initialTime": 0.0 if initial_point_mass is not None else None},
        "cells": [[int(c[0]), int(c[1])] for c in cells],
        "mu": filt.mu.tolist(),
        "crossings": [[grid.crossings((float(filt.xy[i, 0]), float(filt.xy[i, 1])), (bx, by))
                       for i in range(len(cells))] for _, bx, by in beacons],
        "steps": steps,
    }
    if extra:
        doc["extra"] = extra
    return doc


def vectors():
    out = {}
    # 1 corridor, clean model data
    _, f = build("store", BEACONS["store"])
    pts = [(1.5 + i, 3.5) for i in range(10)]
    out["corridor-clean"] = run("corridor-clean", "walk along the corridor of the 12 x 8 store, noise-free model data, 4 beacons",
                                "store", BEACONS["store"], [(float(i), model_obs(f, p)) for i, p in enumerate(pts)])
    # 2 noisy: sigma 4 dB, fixed seed
    rng = np.random.default_rng(20261206)
    trace = []
    for i, p in enumerate(pts + [(10.5, 3.5), (10.5, 3.5)]):
        o = model_obs(f, p)
        trace.append((float(i), {k: v + float(rng.normal(0.0, 4.0)) for k, v in o.items()}))
    out["corridor-noisy"] = run("corridor-noisy", "same walk, Gaussian noise sigma 4 dB (seed 20261206)", "store",
                                BEACONS["store"], trace)
    # 3 silence of 5 epochs
    tr = [(float(i), model_obs(f, (5.5, 3.5))) for i in range(5)]
    tr += [(float(5 + i), {}) for i in range(5)]
    tr += [(float(10 + i), model_obs(f, (5.5, 3.5))) for i in range(2)]
    out["silence-5-epochs"] = run("silence-5-epochs", "converged at (5.5, 3.5), five epochs without any heard beacon, then recovery",
                                  "store", BEACONS["store"], tr)
    # 4 teleport of 15 m on the hall layout
    _, fh = build("hall", BEACONS["hall"])
    a, b = (2.5, 3.5), (17.5, 3.5)
    tr = [(float(i), model_obs(fh, a)) for i in range(6)] + [(float(6 + i), model_obs(fh, b)) for i in range(14)]
    doc = run("teleport-15m", "converged at (2.5, 3.5), then clean observations of (17.5, 3.5), 15 m away", "hall",
              BEACONS["hall"], tr)
    cells = [tuple(c) for c in doc["cells"]]
    near = [i for i, c in enumerate(cells) if (c[0] + .5 - b[0]) ** 2 + (c[1] + .5 - b[1]) ** 2 <= 9.0]
    mass = [sum(s["expected"]["marginal"][i] for i in near) for s in doc["steps"]]
    first = next((k for k in range(6, len(mass)) if mass[k] > 0.5), None)
    doc["extra"] = {"target": list(b), "radius": 3.0, "firstEpochAbove": first,
                    "epochsAfterTeleport": None if first is None else first - 5, "massWithinRadius": mass}
    out["teleport-15m"] = doc
    # 5 single beacon (layout with one beacon)
    _, fs = build("single", BEACONS["single"])
    out["single-beacon"] = run("single-beacon", "one beacon only, walking away from it", "single", BEACONS["single"],
                               [(float(i), model_obs(fs, (1.5 + 2 * i, 3.5))) for i in range(5)])
    # 6 no beacon heard
    out["no-beacon-heard"] = run("no-beacon-heard", "four beacons in the layout, none heard in 5 epochs (silent term and prediction only)",
                                 "store", BEACONS["store"], [(float(i), {}) for i in range(5)])
    # 7 wall between user and beacons (the wall counts as one crossing; the data adds 6 dB for the beacons behind it)
    _, fw = build("wall", BEACONS["wall"])
    p = (3.5, 2.5)
    extra_loss = {"B2": -6.0}
    out["wall-between"] = run("wall-between", "user at (3.5, 2.5), B2 behind the wall (x = 6) gets 6 dB additional loss", "wall",
                              BEACONS["wall"], [(float(i), model_obs(fw, p, extra=extra_loss)) for i in range(5)])
    # 8 shelf-mounted beacon (B2 sits on a shelf cell)
    _, fm = build("shelf", BEACONS["shelf"])
    out["shelf-mounted-beacon"] = run("shelf-mounted-beacon", "B2 at the centre of a shelf cell (3.5, 2.5); user in the corridor and in the outer aisle",
                                      "shelf", BEACONS["shelf"],
                                      [(float(i), model_obs(fm, p)) for i, p in enumerate([(3.5, 3.5), (4.5, 3.5), (5.5, 3.5), (3.5, 1.5), (3.5, 1.5)])])
    # 9 prediction from a point mass (spec example: 10 x 3, cell (5, 1), dt 1.0), single offset, no floor
    out["prediction-point-mass"] = run(
        "prediction-point-mass", "10 x 3 free grid, all mass in cell (5, 1), dt = 1.0, no observation (spec example)", "free",
        BEACONS["free"], [(1.0, {})], initial_point_mass=(5, 1),
        params={"floor": 0.0, "miss_weight": 0.0, "odiff": 0.0})
    # 10 offset +9 identified
    _, ff = build("free", BEACONS["free"])
    out["offset-plus-9"] = run("offset-plus-9", "10 x 3 free grid, observations of (2.5, 1.5) plus 9 dB for both beacons, one update from the uniform prior",
                               "free", BEACONS["free"], [(0.0, model_obs(ff, (2.5, 1.5), offset=9.0))])
    # 11 two-beacon corridor (spec: -72 and -84 dB)
    out["two-beacon-corridor"] = run("two-beacon-corridor", "10 x 3 free grid, observations -72 and -84 dB (model at (2.5, 1.5), rounded)", "free",
                                     BEACONS["free"], [(0.0, {"B1": -72.0, "B2": -84.0})])
    # 12 logPhi table
    xs = [float(x) for x in range(-40, 6)] + [-1.5, -0.5, 0.5, -4.99, -5.0, -5.01]
    out["logphi-table"] = {"schema": SCHEMA, "name": "logphi-table", "description": "log of the standard normal CDF (scipy.special.log_ndtr)",
                           "generator": {"script": "tools/sim-lab/experiments/make_gridbayes_vectors.py", "pinned": PINNED, "origin": "simulated"},
                           "table": [{"x": x, "logPhi": float(log_ndtr(x))} for x in xs]}
    return out


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--out", required=True, type=Path)
    args = ap.parse_args(argv)
    for name, ver in PINNED.items():
        have = {"numpy": np.__version__, "scipy": scipy.__version__}[name]
        if have != ver:
            print(f"warning: {name} {have} differs from the pinned {ver}", file=sys.stderr)
    args.out.mkdir(parents=True, exist_ok=True)
    for name, doc in vectors().items():
        (args.out / f"{name}.json").write_text(json.dumps(doc, indent=1, sort_keys=True) + "\n", encoding="utf-8")
    print(f"wrote {len(vectors())} vectors to {args.out}")


if __name__ == "__main__":
    main()
