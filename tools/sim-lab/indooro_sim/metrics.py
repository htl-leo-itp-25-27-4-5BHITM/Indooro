"""RESEARCH PROTOTYPE, not the iOS implementation, and SUPERSEDED by `indooro_sim.bench.metrics`
(`add-positioning-benchmark-harness`), the authoritative metric definitions (its aisle-correct share counts failed
epochs in the denominator, this prototype's does not). Kept only because the experiments import it.
Needs the extra `proto` (scipy via estimators).

Benchmark metrics. Definitions follow tools/beacon-lab/docs/METRICS.md where they overlap
(failed epochs count as outside every threshold; percentiles type 7)."""
from __future__ import annotations

PROTOTYPE = True  # research prototype, see the module notice

from typing import Dict, List, Sequence

import numpy as np

from .estimators import Estimate
from .layout import StoreGrid
from .walker import Walk


def evaluate(grid: StoreGrid, walk: Walk, est: Sequence[Estimate], warmup_s: float = 5.0,
             jump_speed: float = 2.0) -> Dict[str, float]:
    labels = grid.aisle_labels()
    err, in_aisle, aisle_ok, wrong_aisle, conf = [], 0, 0, 0, []
    n_ref, n_fail = 0, 0
    prev, jumps, pairs = None, 0, 0
    stand: Dict[tuple, List[List[float]]] = {}
    for e in est:
        if e.t < warmup_s:
            continue
        (tx, ty), _ = walk.pose(e.t)
        n_ref += 1
        if e.x is None:
            n_fail += 1
            prev = None
            continue
        d = float(np.hypot(e.x - tx, e.y - ty))
        err.append(d)
        conf.append(e.confidence)
        tl = int(labels[min(int(ty), grid.height - 1), min(int(tx), grid.width - 1)])
        el = int(labels[min(int(e.y), grid.height - 1), min(int(e.x), grid.width - 1)])
        if tl:
            in_aisle += 1
            aisle_ok += int(el == tl)
            wrong_aisle += int(el != 0 and el != tl)
        if prev is not None and 0 < e.t - prev.t <= 2.0:
            pairs += 1
            jumps += int(np.hypot(e.x - prev.x, e.y - prev.y) / (e.t - prev.t) > jump_speed)
        prev = e
        if walk.speed(e.t) == 0.0:
            stand.setdefault((round(tx, 2), round(ty, 2)), []).append([e.x, e.y])
    a = np.array(err) if err else np.array([np.nan])
    jit = [float(np.sqrt(((np.array(v) - np.array(v).mean(axis=0)) ** 2).sum(axis=1).mean()))
           for v in stand.values() if len(v) >= 3]

    def within(th):
        return float((a <= th).sum() / n_ref) if n_ref else float("nan")
    return {
        "epochs": n_ref, "failure_rate": n_fail / n_ref if n_ref else float("nan"),
        "mean": float(np.nanmean(a)), "p50": float(np.nanpercentile(a, 50)), "p75": float(np.nanpercentile(a, 75)),
        "p90": float(np.nanpercentile(a, 90)), "p95": float(np.nanpercentile(a, 95)),
        "within_2m": within(2.0), "within_3m": within(3.0), "within_5m": within(5.0),
        "aisle_epochs": in_aisle, "aisle_correct": aisle_ok / in_aisle if in_aisle else float("nan"),
        "wrong_aisle": wrong_aisle / in_aisle if in_aisle else float("nan"),
        "jump_rate": jumps / pairs if pairs else float("nan"),
        "standing_jitter": float(np.mean(jit)) if jit else float("nan"),
    }


def run_estimator(estimator, samples, t0: float, t1: float, period: float = 1.0) -> List[Estimate]:
    """Feed ranging samples epoch by epoch (one epoch per ranging period)."""
    by_epoch: Dict[int, Dict[str, float]] = {}
    for s in samples:
        by_epoch.setdefault(int(round((s.t - t0) / period)), {})[s.beacon] = float(s.rssi)
    out = []
    k = 1
    while t0 + k * period <= t1 + 1e-9:
        out.append(estimator.step(t0 + k * period, by_epoch.get(k, {})))
        k += 1
    return out
