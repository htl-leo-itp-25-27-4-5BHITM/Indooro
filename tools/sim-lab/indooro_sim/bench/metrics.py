"""Run metrics (design D4, authoritative definition; spec requirement "Metrics follow one authoritative definition").

One run = one recording and one strategy. Inputs are the truth track of the ORIGINAL recording, the per-tick
estimates parsed from `indooro-position-comparison/2`, the times at which a known beacon was heard, and the derived
spatial model of the replay layout. No estimator is implemented here.
"""
from __future__ import annotations

import math
from dataclasses import dataclass, field
from typing import Dict, List, Optional, Sequence, Tuple

import numpy as np


@dataclass(frozen=True)
class Tick:
    """One strategy tick (`indooro-position-comparison/2`). `valid` is False for `position: null`."""
    t: float
    x: Optional[float]
    y: Optional[float]
    spread_m: Optional[float] = None
    confidence: Optional[float] = None
    aisle_id: Optional[str] = None
    aisle_prob: Optional[float] = None
    valid: bool = True

    @property
    def has_position(self) -> bool:
        return self.valid and self.x is not None and self.y is not None


@dataclass(frozen=True)
class MetricConfig:
    warmup_s: float = 5.0
    epoch_period_s: float = 1.0
    freshness_s: float = 2.0
    jump_speed_mps: float = 2.0
    stand_min_s: float = 8.0
    stand_drop_s: float = 3.0
    stand_min_epochs: int = 5
    recovery_run: int = 5
    recovery_radius_m: float = 3.0


@dataclass
class Aisles:
    """Aisle labelling of 1 m cells from the derived spatial model (`indooro_sim.spatial.SpatialModel`)."""
    index: np.ndarray                 # [row, col] int, 0 = no aisle, k = k-th aisle
    ids: Tuple[str, ...]
    orientation: Tuple[str, ...]      # "vertical" | "horizontal" per aisle

    @classmethod
    def from_model(cls, model) -> "Aisles":
        orient = tuple(a["orientation"] for a in model.model["aisles"])
        return cls(model.aisle_index, model.aisle_ids, orient)

    def label(self, x: float, y: float) -> int:
        cx, cy = int(math.floor(x)), int(math.floor(y))
        h, w = self.index.shape
        if 0 <= cx < w and 0 <= cy < h:
            return int(self.index[cy, cx])
        return 0


@dataclass
class Epoch:
    t: float
    truth_x: float
    truth_y: float
    truth_label: int
    est_label: Optional[int]          # None when failed
    outcome: str                      # correct | wrong | undecided | failed (truth in aisle), "outside" otherwise
    error: Optional[float]            # None when failed
    failed: bool


@dataclass
class RunMetrics:
    metrics: Dict[str, object]
    epochs: List[Epoch] = field(default_factory=list)
    errors: List[float] = field(default_factory=list)


def _pct(values: Sequence[float], q: float) -> Optional[float]:
    return float(np.percentile(np.asarray(values, dtype=float), q)) if len(values) else None


def _mean(values: Sequence[float]) -> Optional[float]:
    return float(np.mean(values)) if len(values) else None


def interpolate_truth(truth: Sequence[Tuple[float, float, float]], t: float) -> Optional[Tuple[float, float]]:
    """Linear interpolation of the truth track; None outside its time range."""
    if not truth or t < truth[0][0] - 1e-9 or t > truth[-1][0] + 1e-9:
        return None
    ts = [p[0] for p in truth]
    i = int(np.searchsorted(ts, t, side="right")) - 1
    i = max(0, min(i, len(truth) - 1))
    if i == len(truth) - 1:
        return truth[-1][1], truth[-1][2]
    t0, x0, y0 = truth[i]
    t1, x1, y1 = truth[i + 1]
    f = 0.0 if t1 == t0 else (t - t0) / (t1 - t0)
    return x0 + f * (x1 - x0), y0 + f * (y1 - y0)


def _fresh(heard: Sequence[float], t: float, freshness_s: float) -> bool:
    """A known beacon was heard in (t - freshness, t]."""
    i = int(np.searchsorted(heard, t + 1e-9, side="right")) - 1
    return i >= 0 and heard[i] > t - freshness_s - 1e-9


def _failed_tick(tick: Tick, heard: Sequence[float], cfg: MetricConfig) -> bool:
    return (not tick.has_position) or not _fresh(heard, tick.t, cfg.freshness_s)


def standing_windows(truth: Sequence[Tuple[float, float, float]], min_s: float) -> List[Tuple[float, float]]:
    """Maximal runs of identical truth points lasting at least `min_s`."""
    out: List[Tuple[float, float]] = []
    i = 0
    while i < len(truth):
        j = i
        while j + 1 < len(truth) and math.hypot(truth[j + 1][1] - truth[i][1], truth[j + 1][2] - truth[i][2]) < 1e-6:
            j += 1
        if j > i and truth[j][0] - truth[i][0] >= min_s - 1e-9:
            out.append((truth[i][0], truth[j][0]))
        i = j + 1
    return out


def compute_run_metrics(truth: Sequence[Tuple[float, float, float]], ticks: Sequence[Tick], heard: Sequence[float],
                        aisles: Aisles, cfg: MetricConfig = MetricConfig(), t_start: Optional[float] = None,
                        event_window: Optional[Tuple[float, float]] = None,
                        nominal_coverage: Optional[float] = None) -> RunMetrics:
    truth = sorted(truth)
    ticks = sorted(ticks, key=lambda k: k.t)
    heard = sorted(heard)
    if t_start is None:
        t_start = heard[0] if heard else (truth[0][0] if truth else 0.0)
    tick_times = [k.t for k in ticks]

    # time to first fix on the raw tick stream (including warm-up)
    first_fix = next((k.t for k in ticks if not _failed_tick(k, heard, cfg)), None)
    no_fix = first_fix is None

    epochs: List[Epoch] = []
    est_pos: List[Optional[Tuple[float, float]]] = []
    est_tick: List[Optional[Tick]] = []
    if truth:
        t_end = truth[-1][0]
        k = int(math.ceil((cfg.warmup_s - 1e-9) / cfg.epoch_period_s))
        while t_start + k * cfg.epoch_period_s <= t_end + 1e-9:
            t = t_start + k * cfg.epoch_period_s
            k += 1
            tp = interpolate_truth(truth, t)
            if tp is None:
                continue
            i = int(np.searchsorted(tick_times, t + 1e-9, side="right")) - 1
            tick = ticks[i] if i >= 0 else None
            failed = tick is None or _failed_tick(tick, heard, cfg)
            tl = aisles.label(*tp)
            if failed:
                err, el = None, None
            else:
                err = math.hypot(tick.x - tp[0], tick.y - tp[1])
                el = aisles.label(tick.x, tick.y)
            if tl == 0:
                outcome = "outside"
            elif failed:
                outcome = "failed"
            elif el == tl:
                outcome = "correct"
            elif el and el != tl:
                outcome = "wrong"
            else:
                outcome = "undecided"
            epochs.append(Epoch(t, tp[0], tp[1], tl, el, outcome, err, failed))
            est_pos.append(None if failed else (tick.x, tick.y))
            est_tick.append(None if failed else tick)

    n = len(epochs)
    errors = [e.error for e in epochs if e.error is not None]
    m: Dict[str, object] = {"epochs": n}
    m["failureRate"] = (sum(e.failed for e in epochs) / n) if n else None
    m["mean"] = _mean(errors)
    for name, q in (("p50", 50), ("p75", 75), ("p90", 90), ("p95", 95)):
        m[name] = _pct(errors, q)

    # aisle partition over epochs whose truth cell is in an aisle
    ae = [e for e in epochs if e.truth_label > 0]
    m["aisleEpochs"] = len(ae)
    for key, outcome in (("aisleCorrect", "correct"), ("wrongAisle", "wrong"), ("aisleUndecided", "undecided"),
                         ("aisleFailed", "failed")):
        m[key] = (sum(e.outcome == outcome for e in ae) / len(ae)) if ae else None

    # secondary: aisle id reported by the strategy itself
    reported = [(e, tk) for e, tk in zip(epochs, est_tick) if e.truth_label > 0 and tk is not None and tk.aisle_id]
    m["aisleByStrategyCorrect"] = (sum(tk.aisle_id == aisles.ids[e.truth_label - 1] for e, tk in reported)
                                   / len(reported)) if reported else None

    # along / cross aisle error
    along: List[float] = []
    cross: List[float] = []
    for e, p in zip(epochs, est_pos):
        if e.truth_label > 0 and p is not None:
            dx, dy = abs(p[0] - e.truth_x), abs(p[1] - e.truth_y)
            if aisles.orientation[e.truth_label - 1] == "vertical":
                along.append(dy)
                cross.append(dx)
            else:
                along.append(dx)
                cross.append(dy)
    m["alongErrorMean"], m["alongErrorP90"] = _mean(along), _pct(along, 90)
    m["crossErrorMean"], m["crossErrorP90"] = _mean(cross), _pct(cross, 90)

    # jump rate: successive non-failed epochs, bridging failed ones
    pairs = jumps = 0
    prev = None
    for e, p in zip(epochs, est_pos):
        if p is None:
            continue
        if prev is not None:
            dt = e.t - prev[0]
            pairs += 1
            jumps += int(math.hypot(p[0] - prev[1][0], p[1] - prev[1][1]) > cfg.jump_speed_mps * dt + 1e-9)
        prev = (e.t, p)
    m["jumpPairs"] = pairs
    m["jumpRate"] = (jumps / pairs) if pairs else None

    # calibration: aisle probability bins and spread coverage
    bins = [[0, 0, 0.0] for _ in range(10)]   # n, correct, sum p
    probs = 0
    missing = 0
    for e, tk in zip(epochs, est_tick):
        if tk is None or e.truth_label == 0:
            continue
        if tk.aisle_id and tk.aisle_prob is not None:
            b = min(int(tk.aisle_prob * 10), 9)
            bins[b][0] += 1
            bins[b][1] += int(tk.aisle_id == aisles.ids[e.truth_label - 1])
            bins[b][2] += tk.aisle_prob
            probs += 1
        else:
            missing += 1
    ece = (sum(abs(c / nb - sp / nb) * nb for nb, c, sp in bins if nb) / probs) if probs else None
    cal_bins = [{"lo": round(i / 10, 1), "hi": round((i + 1) / 10, 1), "n": nb,
                 "observed": (c / nb) if nb else None, "meanProb": (sp / nb) if nb else None}
                for i, (nb, c, sp) in enumerate(bins) if nb]
    m["ece"] = ece
    m["calibration"] = {"aisleBins": cal_bins, "n": probs, "missing": missing}
    cov = [(tk.spread_m, e.error) for e, tk in zip(epochs, est_tick) if tk is not None and tk.spread_m is not None]
    by_r: Dict[int, List[int]] = {}
    for r, err in cov:
        c = by_r.setdefault(int(math.floor(r)), [0, 0])
        c[0] += 1
        c[1] += int(err <= r)
    m["spreadCoverage"] = {
        "n": len(cov), "missing": sum(1 for tk in est_tick if tk is not None and tk.spread_m is None),
        "coverage": (sum(int(err <= r) for r, err in cov) / len(cov)) if cov else None,
        "nominal": nominal_coverage,
        "byRadius": [{"lo": float(k), "hi": float(k + 1), "n": c[0], "coverage": c[1] / c[0]}
                     for k, c in sorted(by_r.items())],
    }

    # standing jitter
    jit: List[float] = []
    for (w0, w1) in standing_windows(truth, cfg.stand_min_s):
        pts = [p for e, p in zip(epochs, est_pos) if p is not None and w0 + cfg.stand_drop_s - 1e-9 <= e.t <= w1 + 1e-9]
        if len(pts) >= cfg.stand_min_epochs:
            a = np.asarray(pts, dtype=float)
            jit.append(float(np.sqrt(((a - a.mean(axis=0)) ** 2).sum(axis=1).mean())))
    m["standingJitter"] = _mean(jit)

    m["timeToFirstFix"] = None if no_fix else float(first_fix - t_start)
    m["noFix"] = bool(no_fix)

    # recovery after the scenario's outage window
    m["recoveryTime"], m["recovered"] = None, None
    if event_window is not None:
        end = event_window[1]
        flags = []
        for e, p in zip(epochs, est_pos):
            if e.t < end - 1e-9:
                continue
            ok = e.outcome == "correct" if e.truth_label > 0 else (
                p is not None and math.hypot(p[0] - e.truth_x, p[1] - e.truth_y) <= cfg.recovery_radius_m)
            flags.append((e.t, ok))
        found = None
        for i in range(len(flags) - cfg.recovery_run + 1):
            if all(f for _, f in flags[i:i + cfg.recovery_run]):
                found = flags[i][0] - end
                break
        m["recovered"] = found is not None
        m["recoveryTime"] = found
    return RunMetrics(m, epochs, errors)
