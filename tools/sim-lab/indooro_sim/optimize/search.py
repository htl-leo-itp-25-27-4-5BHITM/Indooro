"""Stage 2 local search (design D5): first improvement, "move one beacon to a nearby unused candidate".

The objective is a callable `evaluate(slots) -> Score` (the real strategies through `objective.py`, or a stub in tests).
Walks and seeds are the same for every plan, so the per-run vectors of two scores are paired. A move is accepted only
when the gain of the mean score is at least `minGainPp` and the lower bound of the bootstrap interval of the paired
per-run differences is above 0. No random choice is made except the bootstrap, which uses a fixed seed.
"""
from __future__ import annotations

import time
from dataclasses import dataclass, field
from typing import Callable, Dict, List, Optional, Sequence

import numpy as np

from ..bench import stats as BS
from .candidates import Candidate, CandidateSet

NEARBY_MOUNT_M = 6.0
RESAMPLES = 500


@dataclass
class Score:
    value: float                                   # mean over strategies of the per-strategy mean aisle-correct, in [0, 1]
    runs: np.ndarray                               # per-run values (mean over strategies), identical order for every plan
    per_strategy: Dict[str, float] = field(default_factory=dict)
    wrong: float = 0.0                             # mean wrong-aisle share, first tie-breaker
    p90: float = 0.0                               # mean P90 error (m), second tie-breaker


@dataclass
class SearchConfig:
    min_gain_pp: float = 0.5
    neighbours: int = 6
    max_evals: int = 120
    time_limit_min: float = 45.0
    seed: int = 1
    bootstrap_seed: int = 20261207
    resamples: int = RESAMPLES


@dataclass
class TraceEntry:
    eval: int
    pass_no: int
    slot: int
    from_id: int
    to_id: int
    value: float
    gain_pp: float
    ci_low_pp: Optional[float]
    accepted: bool
    reason: str


@dataclass
class SearchResult:
    slots: List[int]
    score: Score
    evals: int
    accepted: int
    converged: bool
    complete: bool
    passes: int
    trace: List[TraceEntry]
    stop: str


def paired_lower_bound(trial: np.ndarray, current: np.ndarray, cfg: SearchConfig, key: str) -> Optional[float]:
    """Lower bound (2.5 percent) of the bootstrap distribution of the mean paired difference; None without paired runs."""
    d = np.asarray(trial, dtype=float) - np.asarray(current, dtype=float)
    d = d[~np.isnan(d)]
    if not len(d):
        return None
    rng = BS.rng_for(cfg.bootstrap_seed + cfg.seed, key)
    means = d[rng.integers(0, len(d), size=(cfg.resamples, len(d)))].mean(axis=1)
    return float(np.percentile(means, 2.5))


def neighbour_ids(cands: CandidateSet, from_id: int, used: Sequence[int], n: int) -> List[int]:
    """The `n` nearest unused candidates (ties: lower id), then the nearest unused one of every other mount within 6 m."""
    here = cands.items[from_id]
    taken = set(used)
    free = [c for c in cands.items if c.id not in taken]
    ranked = sorted(free, key=lambda c: ((c.x - here.x) ** 2 + (c.y - here.y) ** 2, c.id))
    out = [c.id for c in ranked[:n]]
    for mount in sorted({c.mount for c in cands.items} - {here.mount}):
        for c in ranked:
            if c.mount == mount and (c.x - here.x) ** 2 + (c.y - here.y) ** 2 <= NEARBY_MOUNT_M ** 2:
                if c.id not in out:
                    out.append(c.id)
                break
    return out


def local_search(start_slots: Sequence[int], start_score: Score, evaluate: Callable[[Sequence[int]], Score], cands: CandidateSet,
                 order_fn: Callable[[Sequence[int]], Sequence[int]], cfg: SearchConfig,
                 clock: Callable[[], float] = time.monotonic) -> SearchResult:
    """`order_fn(slots)` returns slot positions, least useful beacon first. The start plan is already scored."""
    slots = list(start_slots)
    cur = start_score
    t0 = clock()
    evals = accepted = passes = 0
    trace: List[TraceEntry] = []
    stop = ""
    converged = False
    while True:
        passes += 1
        improved = False
        for pos in order_fn(slots):
            for to in neighbour_ids(cands, slots[pos], slots, cfg.neighbours):
                if evals >= cfg.max_evals:
                    stop = "max-evals"
                    break
                if (clock() - t0) / 60.0 >= cfg.time_limit_min:
                    stop = "time-limit"
                    break
                trial_slots = list(slots)
                frm = trial_slots[pos]
                trial_slots[pos] = to
                trial = evaluate(trial_slots)
                evals += 1
                gain_pp = (trial.value - cur.value) * 100.0
                lo = None
                if gain_pp >= cfg.min_gain_pp - 1e-9:
                    lo = paired_lower_bound(trial.runs, cur.runs, cfg, f"search|{evals}")
                    ok = lo is not None and lo > 0.0
                    reason = "accepted" if ok else "interval-contains-0"
                else:
                    ok, reason = False, "below-min-gain"
                trace.append(TraceEntry(evals, passes, pos, frm, to, trial.value, gain_pp, None if lo is None else lo * 100.0, ok, reason))
                if ok:
                    slots, cur, improved = trial_slots, trial, True
                    accepted += 1
                    break
            if stop or improved:
                break
        if stop:
            break
        if not improved:
            converged = True
            break
    return SearchResult(slots, cur, evals, accepted, converged, converged, passes, trace, stop or "converged")
