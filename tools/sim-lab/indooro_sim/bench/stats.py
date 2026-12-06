"""Aggregation and uncertainty (design D6).

A *cell* is (suite, layout, scenario, world, strategy); its replicates are the seeds. A *run* is a dict
`{"seed": int, "metrics": {...}, "errors": [metres, ...]}`. All intervals are 95 percent percentile bootstrap intervals
with `resamples` draws (default 2000) from a generator seeded by the manifest's `bootstrapSeed` and a stable key, so
the same result aggregated twice gives identical intervals and the order of aggregation does not matter.

Non-percentile metrics: mean over seeds per cell; aggregates weight cells equally (mean of cell means), the interval
resamples seeds within each cell (stratified) and recomputes the weighted mean. Error percentiles are *pooled*: the
percentile of all valid epochs of all runs of the group; intervals resample whole runs within cells and recompute the
pooled percentile. Paired differences resample matching runs (same seed) together.
"""
from __future__ import annotations

import math
import zlib
from typing import Dict, List, Optional, Sequence

import numpy as np

RESAMPLES = 2000
EXPLORATORY_BELOW = 10
POOLED = {"p50": 50.0, "p75": 75.0, "p90": 90.0, "p95": 95.0}
SCALARS = ("failureRate", "errorMean", "p50", "p75", "p90", "p95", "alongMean", "alongP90", "crossMean", "crossP90",
           "aisleCorrect", "wrongAisle", "aisleUndecided", "aisleFailed", "jumpRate", "standingJitter",
           "timeToFirstFix", "recoveryTime", "ece")


def rng_for(seed: int, key: str) -> np.random.Generator:
    return np.random.default_rng([int(seed) & 0xFFFFFFFF, zlib.crc32(key.encode("utf-8"))])


def _r(x: Optional[float]) -> Optional[float]:
    return None if x is None else round(float(x), 6) + 0.0


def run_value(run: dict, metric: str) -> Optional[float]:
    if metric == "ece":
        return ((run["metrics"].get("calibration") or {}).get("ece"))
    return run["metrics"].get(metric)


def _interval(samples: np.ndarray) -> List[Optional[float]]:
    return [_r(np.percentile(samples, 2.5)), _r(np.percentile(samples, 97.5))]


def _cell_arrays(cells: Sequence[Sequence[dict]], metric: str) -> List[np.ndarray]:
    out = []
    for runs in cells:
        v = [run_value(r, metric) for r in runs]
        v = [x for x in v if x is not None]
        if v:
            out.append(np.asarray(v, dtype=float))
    return out


def mean_of_means(cells: Sequence[Sequence[dict]], metric: str, seed: int, key: str, resamples: int = RESAMPLES) -> dict:
    """Equal-weight mean over cells of the seed means, with the stratified bootstrap interval."""
    arrays = _cell_arrays(cells, metric)
    if not arrays:
        return {"value": None, "ci95": [None, None], "n": 0}
    value = float(np.mean([a.mean() for a in arrays]))
    rng = rng_for(seed, key)
    boot = np.zeros(resamples)
    for a in arrays:
        idx = rng.integers(0, len(a), size=(resamples, len(a)))
        boot += a[idx].mean(axis=1)
    boot /= len(arrays)
    return {"value": _r(value), "ci95": _interval(boot), "n": int(min(len(a) for a in arrays))}


def pooled(cells: Sequence[Sequence[dict]], seed: int, key: str, resamples: int = RESAMPLES) -> Dict[str, dict]:
    """Pooled error percentiles (p50, p75, p90, p95) over all runs of all cells, interval by whole-run resampling
    within cells (stratified)."""
    cell_errors = [[np.asarray(r["errors"], dtype=float) for r in runs if len(r["errors"])] for runs in cells]
    cell_errors = [c for c in cell_errors if c]
    qs = list(POOLED.values())
    out: Dict[str, dict] = {}
    if not cell_errors:
        return {m: {"value": None, "ci95": [None, None], "n": 0} for m in POOLED}
    full = np.concatenate([e for c in cell_errors for e in c])
    values = np.percentile(full, qs)
    rng = rng_for(seed, key)
    boot = np.empty((resamples, len(qs)))
    for b in range(resamples):
        parts = []
        for c in cell_errors:
            for i in rng.integers(0, len(c), size=len(c)):
                parts.append(c[i])
        boot[b] = np.percentile(np.concatenate(parts), qs)
    for j, name in enumerate(POOLED):
        out[name] = {"value": _r(values[j]), "ci95": _interval(boot[:, j]), "n": int(min(len(c) for c in cell_errors))}
    return out


def cell_summary(runs: Sequence[dict], seed: int, key: str, resamples: int = RESAMPLES) -> dict:
    """Summary of one cell over its seeds: per metric value, ci95, n, sd, min, max; `exploratory` when n < 10."""
    summary: Dict[str, dict] = {}
    pool = pooled([runs], seed, key + "|pooled", resamples)
    for metric in SCALARS:
        vals = [run_value(r, metric) for r in runs]
        vals = [v for v in vals if v is not None]
        if metric in POOLED:
            entry = dict(pool[metric])
        else:
            entry = mean_of_means([runs], metric, seed, f"{key}|{metric}", resamples)
        if vals:
            entry.update({"sd": _r(np.std(vals, ddof=1)) if len(vals) > 1 else 0.0, "min": _r(min(vals)),
                          "max": _r(max(vals))})
            entry["n"] = len(vals)
        else:
            entry.update({"sd": None, "min": None, "max": None, "n": 0})
        summary[metric] = entry
    return summary


def aggregate(cells: Sequence[Sequence[dict]], seed: int, key: str, resamples: int = RESAMPLES) -> dict:
    """Aggregate of a group of cells: pooled percentiles and equal-weight means, all with intervals."""
    metrics: Dict[str, dict] = {}
    pool = pooled(cells, seed, key + "|pooled", resamples)
    for metric in SCALARS:
        metrics[metric] = dict(pool[metric]) if metric in POOLED else mean_of_means(cells, metric, seed, f"{key}|{metric}", resamples)
    seeds_per_cell = [len(runs) for runs in cells if runs]
    return {"metrics": metrics, "cells": len(seeds_per_cell), "runs": int(sum(seeds_per_cell)),
            "exploratory": bool(seeds_per_cell) and min(seeds_per_cell) < EXPLORATORY_BELOW}


def paired_difference(cells_a: Dict[str, Sequence[dict]], cells_b: Dict[str, Sequence[dict]], metric: str, seed: int,
                      key: str, resamples: int = RESAMPLES) -> dict:
    """B minus A over the cells both strategies ran, matching runs by seed (all strategies see identical
    recordings). Non-percentile metrics: mean of per-run differences (cells equal weight). Pooled percentiles: the
    matching runs are resampled together, each strategy's pooled percentile is recomputed and subtracted."""
    ids = sorted(set(cells_a) & set(cells_b))
    matched = []
    for cid in ids:
        by_a = {r["seed"]: r for r in cells_a[cid]}
        pairs = [(by_a[r["seed"]], r) for r in cells_b[cid] if r["seed"] in by_a]
        if pairs:
            matched.append(pairs)
    if not matched:
        return {"value": None, "ci95": [None, None], "n": 0}
    rng = rng_for(seed, key)
    if metric in POOLED:
        q = POOLED[metric]
        def pct(runs: List[dict]) -> Optional[float]:
            arrs = [np.asarray(r["errors"], dtype=float) for r in runs if len(r["errors"])]
            return float(np.percentile(np.concatenate(arrs), q)) if arrs else None
        a_all = [a for c in matched for a, _ in c]
        b_all = [b for c in matched for _, b in c]
        pa, pb = pct(a_all), pct(b_all)
        if pa is None or pb is None:
            return {"value": None, "ci95": [None, None], "n": 0}
        diffs = []
        for _ in range(resamples):
            sa, sb = [], []
            for c in matched:
                for i in rng.integers(0, len(c), size=len(c)):
                    sa.append(c[i][0])
                    sb.append(c[i][1])
            xa, xb = pct(sa), pct(sb)
            if xa is not None and xb is not None:
                diffs.append(xb - xa)
        return {"value": _r(pb - pa), "ci95": _interval(np.asarray(diffs)) if diffs else [None, None],
                "n": int(min(len(c) for c in matched))}
    arrays = []
    for c in matched:
        d = [run_value(b, metric) - run_value(a, metric) for a, b in c
             if run_value(a, metric) is not None and run_value(b, metric) is not None]
        if d:
            arrays.append(np.asarray(d, dtype=float))
    if not arrays:
        return {"value": None, "ci95": [None, None], "n": 0}
    boot = np.zeros(resamples)
    for a in arrays:
        boot += a[rng.integers(0, len(a), size=(resamples, len(a)))].mean(axis=1)
    boot /= len(arrays)
    return {"value": _r(np.mean([a.mean() for a in arrays])), "ci95": _interval(boot),
            "n": int(min(len(a) for a in arrays))}
