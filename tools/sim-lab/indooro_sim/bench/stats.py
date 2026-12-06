"""Aggregation and uncertainty (design D6): per-cell summaries, percentile bootstrap over seeds, stratified aggregate
bootstrap, pooled error percentiles with whole-run resampling, paired differences. Deterministic: every generator is
derived from `bootstrapSeed` and a key, never from call order."""
from __future__ import annotations

import hashlib
from typing import Dict, List, Optional, Sequence

import numpy as np

B = 2000
EXPLORATORY_BELOW = 10
PERCENTILES = {"p50": 50, "p75": 75, "p90": 90, "p95": 95}


def rng_for(bootstrap_seed: int, key: str) -> np.random.Generator:
    h = hashlib.sha256(f"{bootstrap_seed}|{key}".encode()).digest()
    return np.random.default_rng(int.from_bytes(h[:8], "big"))


def r6(v):
    return None if v is None or (isinstance(v, float) and np.isnan(v)) else round(float(v), 6)


def _nanmean(a: np.ndarray, axis) -> np.ndarray:
    with np.errstate(all="ignore"):
        cnt = (~np.isnan(a)).sum(axis=axis)
        s = np.nansum(a, axis=axis)
        return np.where(cnt > 0, s / np.maximum(cnt, 1), np.nan)


def _ci(samples: np.ndarray) -> Optional[List[float]]:
    s = samples[~np.isnan(samples)]
    if len(s) == 0:
        return None
    return [r6(np.percentile(s, 2.5)), r6(np.percentile(s, 97.5))]


def summarize_cell(values: Sequence[Optional[float]], rng: np.random.Generator) -> dict:
    """Mean, sd, min, max, n over seeds and the 95 percent bootstrap interval of the mean (None values skipped)."""
    a = np.array([np.nan if v is None else float(v) for v in values], dtype=float)
    ok = a[~np.isnan(a)]
    out = {"n": int(len(ok)), "nTotal": int(len(a))}
    if len(ok) == 0:
        return {**out, "value": None, "ci95": None, "mean": None, "sd": None, "min": None, "max": None}
    idx = rng.integers(0, len(ok), (B, len(ok)))
    boot = ok[idx].mean(axis=1)
    return {**out, "value": r6(ok.mean()), "ci95": _ci(boot), "mean": r6(ok.mean()),
            "sd": r6(ok.std(ddof=1)) if len(ok) > 1 else 0.0, "min": r6(ok.min()), "max": r6(ok.max())}


def exploratory(n: int) -> bool:
    return n < EXPLORATORY_BELOW


def aggregate_equal_weight(cells: Sequence[Sequence[Optional[float]]], rng: np.random.Generator) -> dict:
    """Equal weight per cell: mean of cell means; interval by stratified bootstrap (seeds resampled within cells)."""
    arrs = [np.array([np.nan if v is None else float(v) for v in c], dtype=float) for c in cells]
    arrs = [a for a in arrs if (~np.isnan(a)).any()]
    if not arrs:
        return {"value": None, "ci95": None, "nCells": 0, "n": 0}
    means = np.stack([np.full(B, np.nan) for _ in arrs])
    for i, a in enumerate(arrs):
        ok = a[~np.isnan(a)]
        means[i] = ok[rng.integers(0, len(ok), (B, len(ok)))].mean(axis=1)
    point = float(np.mean([a[~np.isnan(a)].mean() for a in arrs]))
    return {"value": r6(point), "ci95": _ci(means.mean(axis=0)), "nCells": len(arrs),
            "n": int(sum((~np.isnan(a)).sum() for a in arrs))}


def pooled_percentile(cells: Sequence[Sequence[np.ndarray]], q: float, rng: np.random.Generator) -> dict:
    """Percentile of the valid-epoch errors pooled over all runs of the group; the interval resamples whole runs
    within each cell (strata) and recomputes the pooled percentile."""
    cells = [[np.asarray(r, dtype=float) for r in c] for c in cells if len(c)]
    allv = [r for c in cells for r in c if len(r)]
    if not allv:
        return {"value": None, "ci95": None, "nRuns": 0, "nEpochs": 0}
    point = float(np.percentile(np.concatenate(allv), q))
    boot = np.empty(B)
    for b in range(B):
        parts = []
        for c in cells:
            for j in rng.integers(0, len(c), len(c)):
                if len(c[j]):
                    parts.append(c[j])
        boot[b] = np.percentile(np.concatenate(parts), q) if parts else np.nan
    return {"value": r6(point), "ci95": _ci(boot), "nRuns": int(sum(len(c) for c in cells)),
            "nEpochs": int(sum(len(r) for r in allv))}


def paired_difference(a_cells: Sequence[Sequence[Optional[float]]], b_cells: Sequence[Sequence[Optional[float]]],
                      rng: np.random.Generator) -> dict:
    """Mean of per-recording differences (A - B), equal weight per cell, bootstrap over matching recordings.
    Cells and seeds must match one to one (all strategies see identical recordings)."""
    diffs = []
    for ca, cb in zip(a_cells, b_cells):
        d = [None if (x is None or y is None) else float(x) - float(y) for x, y in zip(ca, cb)]
        diffs.append(d)
    return aggregate_equal_weight(diffs, rng)


def paired_percentile_difference(a_cells, b_cells, q: float, rng: np.random.Generator) -> dict:
    """Matching runs are resampled together; each strategy's pooled percentile is recomputed, then subtracted."""
    a_cells = [[np.asarray(r, float) for r in c] for c in a_cells]
    b_cells = [[np.asarray(r, float) for r in c] for c in b_cells]
    pa = [r for c in a_cells for r in c if len(r)]
    pb = [r for c in b_cells for r in c if len(r)]
    if not pa or not pb:
        return {"value": None, "ci95": None}
    point = float(np.percentile(np.concatenate(pa), q) - np.percentile(np.concatenate(pb), q))
    boot = np.empty(B)
    for b in range(B):
        xa, xb = [], []
        for ca, cb in zip(a_cells, b_cells):
            for j in rng.integers(0, len(ca), len(ca)):
                if len(ca[j]):
                    xa.append(ca[j])
                if len(cb[j]):
                    xb.append(cb[j])
        boot[b] = (np.percentile(np.concatenate(xa), q) - np.percentile(np.concatenate(xb), q)) if xa and xb else np.nan
    return {"value": r6(point), "ci95": _ci(boot)}
