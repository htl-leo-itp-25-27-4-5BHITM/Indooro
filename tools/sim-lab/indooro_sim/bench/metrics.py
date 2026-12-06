"""Authoritative metric definitions of the positioning benchmark (design D4, AD-1).

`compute_run_metrics` scores ONE run (one recording, one strategy): estimator ticks against the truth track of the
original recording. Everything is simulated data when the recording is; the origin is carried by the caller.

Epoch grid: `t_k = t_start + k * period` for every integer k with `k * period >= warmupS`, up to the last truth time.
The estimate of an epoch is the latest tick at or before it (zero-order hold, causal). Truth is interpolated linearly.
"""
from __future__ import annotations

import bisect
import math
from dataclasses import dataclass
from typing import Dict, List, Optional, Sequence, Tuple

import numpy as np

from .. import spatial

# Provisional values of the manifest (corpus.json carries the effective ones).
DEFAULTS = {"warmupS": 5.0, "epochPeriodS": 1.0, "freshnessSeconds": 2.0, "jumpSpeedMps": 2.0,
            "recoveryEpochs": 5, "recoveryRadiusM": 3.0, "jitterMinWindowS": 8.0, "jitterDropS": 3.0,
            "jitterMinEstimates": 5, "standingMoveM": 0.01}
PERCENTILES = (("p50", 50.0), ("p75", 75.0), ("p90", 90.0), ("p95", 95.0))
OUTCOMES = ("correct", "wrong", "undecided", "failed")


@dataclass(frozen=True)
class Tick:
    """One estimator output tick (the adapter parses `indooro-position-comparison/2` into this)."""
    t: float
    x: Optional[float] = None
    y: Optional[float] = None
    valid: bool = True
    spread_m: Optional[float] = None
    confidence: Optional[float] = None
    aisle_id: Optional[str] = None
    aisle_prob: Optional[float] = None

    @property
    def has_position(self) -> bool:
        return self.valid and self.x is not None and self.y is not None


@dataclass
class RunMetrics:
    metrics: dict
    epochs: List[dict]          # per-epoch records, in memory only (public API for hot-spot maps, never written)
    errors: List[float]         # errors of non-failed epochs (metres), used for pooled percentiles


def percentile7(values: Sequence[float], q: float) -> Optional[float]:
    """Type 7 percentile (linear interpolation, numpy default), None for an empty input."""
    if len(values) == 0:
        return None
    return float(np.percentile(np.asarray(values, dtype=float), q))


def _config(cfg: Optional[dict]) -> dict:
    out = dict(DEFAULTS)
    out.update(cfg or {})
    return out


class AisleLabels:
    """Aisle label lookup over a `spatial.SpatialModel`: 0 = no aisle (open area, cross aisle, outside)."""

    def __init__(self, model: spatial.SpatialModel):
        self.model = model

    def label(self, x: float, y: float) -> int:
        cx, cy = int(math.floor(x)), int(math.floor(y))
        if not (0 <= cx < self.model.cols and 0 <= cy < self.model.rows):
            return 0
        return int(self.model.aisle_index[cy, cx])

    def aisle_id(self, label: int) -> Optional[str]:
        return self.model.aisle_ids[label - 1] if label else None

    def orientation(self, label: int) -> str:
        return self.model.model["aisles"][label - 1]["orientation"]


def _heard_fresh(heard: Optional[Sequence[float]], t: float, freshness: float) -> bool:
    if heard is None:
        return True
    i = bisect.bisect_right(heard, t + 1e-9) - 1
    return i >= 0 and t - heard[i] <= freshness + 1e-9


def _calibration(rows: List[Tuple[float, bool]], coverage: List[Tuple[float, bool]], missing_aisle: int,
                 missing_spread: int, nominal: Optional[float]) -> dict:
    bins = []
    n_total = len(rows)
    ece = None
    if n_total:
        ece = 0.0
        for b in range(10):
            sel = [(p, ok) for p, ok in rows if min(int(math.floor(p * 10 + 1e-9)), 9) == b]
            if not sel:
                continue
            observed = sum(1 for _, ok in sel if ok) / len(sel)
            mean_p = sum(p for p, _ in sel) / len(sel)
            ece += len(sel) / n_total * abs(observed - mean_p)
            bins.append({"bin": b, "low": b / 10, "n": len(sel), "observed": observed, "meanProbability": mean_p})
    by_radius: Dict[int, List[bool]] = {}
    for radius, ok in coverage:
        by_radius.setdefault(int(math.floor(radius)), []).append(ok)
    covered = sum(1 for _, ok in coverage if ok)
    cov = {"n": len(coverage), "covered": covered, "observed": (covered / len(coverage)) if coverage else None,
           "nominal": nominal, "missing": missing_spread,
           "byRadiusBin": [{"radiusLowM": r, "n": len(v), "covered": sum(v)} for r, v in sorted(by_radius.items())]}
    return {"aisleBins": bins, "aisleN": n_total, "aisleMissing": missing_aisle, "ece": ece, "coverage": cov}


def compute_run_metrics(model: spatial.SpatialModel, truth: Sequence[Tuple[float, float, float]],
                        ticks: Sequence[Tick], heard: Optional[Sequence[float]] = None,
                        cfg: Optional[dict] = None, t_start: Optional[float] = None,
                        event_end: Optional[float] = None, nominal_coverage: Optional[float] = None) -> RunMetrics:
    """Score one run. `truth` is [(t, x, y)] sorted by t; `ticks` sorted by t; `heard` sorted times of measurement
    lines (None: a beacon is always considered heard); `event_end` absolute end of the scenario's outage window."""
    c = _config(cfg)
    labels = AisleLabels(model)
    ticks = sorted(ticks, key=lambda k: k.t)
    heard = sorted(heard) if heard is not None else None
    tt = np.array([p[0] for p in truth], dtype=float)
    tx = np.array([p[1] for p in truth], dtype=float)
    ty = np.array([p[2] for p in truth], dtype=float)
    if t_start is None:
        t_start = heard[0] if heard else (float(tt[0]) if len(tt) else 0.0)
    tick_times = [k.t for k in ticks]
    period = float(c["epochPeriodS"])

    # time to first fix on the raw tick stream (includes the warm-up period)
    ttff = None
    for k in ticks:
        if k.has_position and _heard_fresh(heard, k.t, c["freshnessSeconds"]):
            ttff = max(0.0, k.t - t_start)
            break

    epochs: List[dict] = []
    errors: List[float] = []
    ests: List[Optional[Tuple[float, float]]] = []
    cal_rows: List[Tuple[float, bool]] = []
    cov_rows: List[Tuple[float, bool]] = []
    missing_aisle = missing_spread = 0
    along: List[float] = []
    cross: List[float] = []
    if len(tt):
        k = int(math.ceil(c["warmupS"] / period - 1e-9))
        while True:
            t = t_start + k * period
            if t > tt[-1] + 1e-9:
                break
            k += 1
            if t < tt[0] - 1e-9:
                continue
            gx, gy = float(np.interp(t, tt, tx)), float(np.interp(t, tt, ty))
            idx = bisect.bisect_right(tick_times, t + 1e-9) - 1
            tick = ticks[idx] if idx >= 0 else None
            failed = tick is None or not tick.has_position or not _heard_fresh(heard, t, c["freshnessSeconds"])
            t_label = labels.label(gx, gy)
            rec = {"t": t, "truthCell": [int(math.floor(gx)), int(math.floor(gy))], "truthAisle": labels.aisle_id(t_label),
                   "estAisle": None, "outcome": None, "error": None}
            if failed:
                ests.append(None)
                if t_label:
                    rec["outcome"] = "failed"
            else:
                ex, ey = float(tick.x), float(tick.y)
                ests.append((ex, ey))
                err = math.hypot(ex - gx, ey - gy)
                errors.append(err)
                rec["error"] = err
                e_label = labels.label(ex, ey)
                rec["estAisle"] = labels.aisle_id(e_label)
                if t_label:
                    rec["outcome"] = "correct" if e_label == t_label else ("wrong" if e_label else "undecided")
                    axis_y = labels.orientation(t_label) == "vertical"   # vertical aisle: along = y
                    dx, dy = abs(ex - gx), abs(ey - gy)
                    along.append(dy if axis_y else dx)
                    cross.append(dx if axis_y else dy)
                    if tick.aisle_id is not None and tick.aisle_prob is not None:
                        cal_rows.append((float(tick.aisle_prob), tick.aisle_id == labels.aisle_id(t_label)))
                    else:
                        missing_aisle += 1
                if tick.spread_m is not None:
                    cov_rows.append((float(tick.spread_m), err <= float(tick.spread_m) + 1e-12))
                else:
                    missing_spread += 1
            epochs.append(rec)

    n = len(epochs)
    failed_n = sum(1 for e in epochs if e["error"] is None)
    m: dict = {"epochs": n, "failedEpochs": failed_n, "failureRate": (failed_n / n) if n else None,
               "errorMean": float(np.mean(errors)) if errors else None}
    for name, q in PERCENTILES:
        m[name] = percentile7(errors, q)
    m["alongMean"] = float(np.mean(along)) if along else None
    m["alongP90"] = percentile7(along, 90.0)
    m["crossMean"] = float(np.mean(cross)) if cross else None
    m["crossP90"] = percentile7(cross, 90.0)

    aisle_eps = [e for e in epochs if e["outcome"] is not None]
    m["aisleEpochs"] = len(aisle_eps)
    for key, cls in (("aisleCorrect", "correct"), ("wrongAisle", "wrong"), ("aisleUndecided", "undecided"),
                     ("aisleFailed", "failed")):
        m[key] = (sum(1 for e in aisle_eps if e["outcome"] == cls) / len(aisle_eps)) if aisle_eps else None

    # jump rate over successive valid epoch pairs (bridges outages)
    valid = [(e["t"], ests[i]) for i, e in enumerate(epochs) if ests[i] is not None]
    pairs = max(0, len(valid) - 1)
    jumps = 0
    for (ta, a), (tb, b) in zip(valid, valid[1:]):
        if math.hypot(b[0] - a[0], b[1] - a[1]) > c["jumpSpeedMps"] * (tb - ta) + 1e-9:
            jumps += 1
    m["jumpPairs"] = pairs
    m["jumpRate"] = (jumps / pairs) if pairs else None

    # standing jitter: truth windows with speed 0 for >= jitterMinWindowS
    windows = []
    start = 0
    for i in range(1, len(tt) + 1):
        if i == len(tt) or math.hypot(tx[i] - tx[i - 1], ty[i] - ty[i - 1]) > c["standingMoveM"]:
            if i - 1 > start and tt[i - 1] - tt[start] >= c["jitterMinWindowS"] - 1e-9:
                windows.append((float(tt[start]), float(tt[i - 1])))
            start = i
    jitters = []
    for w0, w1 in windows:
        pts = [ests[i] for i, e in enumerate(epochs)
               if w0 + c["jitterDropS"] - 1e-9 <= e["t"] <= w1 + 1e-9 and ests[i] is not None]
        if len(pts) >= c["jitterMinEstimates"]:
            arr = np.array(pts)
            jitters.append(float(np.sqrt(np.mean(np.sum((arr - arr.mean(axis=0)) ** 2, axis=1)))))
    m["jitterWindows"] = len(jitters)
    m["standingJitter"] = float(np.mean(jitters)) if jitters else None

    m["timeToFirstFix"] = ttff
    m["noFix"] = ttff is None

    # recovery after the scenario's outage window
    m["recoveryTime"] = None
    m["recovered"] = None
    if event_end is not None:
        ok = []
        for e in epochs:
            if e["t"] < event_end - 1e-9:
                continue
            if e["error"] is None:
                good = False
            elif e["truthAisle"] is not None:
                good = e["outcome"] == "correct"
            else:
                good = e["error"] <= c["recoveryRadiusM"]
            ok.append((e["t"], good))
        need = int(c["recoveryEpochs"])
        m["recovered"] = False
        for i in range(0, len(ok) - need + 1):
            if all(g for _, g in ok[i:i + need]):
                m["recoveryTime"] = ok[i][0] - event_end
                m["recovered"] = True
                break

    m["calibration"] = _calibration(cal_rows, cov_rows, missing_aisle, missing_spread, nominal_coverage)
    return RunMetrics(m, epochs, errors)
