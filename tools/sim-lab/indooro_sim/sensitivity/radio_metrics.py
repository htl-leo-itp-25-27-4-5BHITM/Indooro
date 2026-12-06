"""Radio-only metrics from a recording, no estimator involved (design D5).

Per epoch of the benchmark's epoch grid (1 Hz after the warm-up, `t_k = t_start + k * period`, up to the last truth time;
`t_start` is the first measurement time as in `bench.runner`) the number of distinct beacons with a measurement in the
freshness window `[t - freshness, t]` is counted. Per run: `heardMedian`, `heard3Share`, `heardZeroShare`.
They depend on neither the declared measured power nor the strategy. `bench.metrics` keeps its epoch grid inline in
`compute_run_metrics` (no exported function), so the same loop is repeated here and a test pins the epoch count to it.
"""
from __future__ import annotations

import bisect
import json
import math
from typing import Dict, List, Optional

import numpy as np

from .. import spatial


def default_config() -> dict:
    """Warm-up, freshness window and epoch period of the benchmark corpus manifest."""
    from ..bench import corpus as C
    from ..bench.runner import metric_config
    m = metric_config(C.load_manifest())
    return {"warmupS": m["warmupS"], "freshnessSeconds": m["freshnessSeconds"], "epochPeriodS": m["epochPeriodS"]}


def parse(recording: str):
    """(truth times, measurement times per beacon, first measurement time or None)."""
    truth: List[float] = []
    per_beacon: Dict[str, List[float]] = {}
    first: Optional[float] = None
    for line in recording.splitlines():
        if not line.strip():
            continue
        d = json.loads(line)
        if d.get("type") == "truth" and d.get("kind", "continuous") == "continuous":
            truth.append(float(d["t"]))
        elif d.get("type") == "measurement":
            t = float(d["t"])
            per_beacon.setdefault(d["beacon"], []).append(t)
            first = t if first is None else min(first, t)
    for v in per_beacon.values():
        v.sort()
    return truth, per_beacon, first


def radio_metrics(recording: str, cfg: Optional[dict] = None) -> dict:
    """`{epochs, heardMedian, heard3Share, heardZeroShare}`; shares are None when the recording has no epoch."""
    c = {**default_config(), **(cfg or {})}
    truth, per_beacon, first = parse(recording)
    out = {"epochs": 0, "heardMedian": None, "heard3Share": None, "heardZeroShare": None}
    if not truth:
        return out
    t0 = first if first is not None else min(truth)
    period, warm, fresh = float(c["epochPeriodS"]), float(c["warmupS"]), float(c["freshnessSeconds"])
    last = max(truth)
    first_truth = min(truth)
    counts: List[int] = []
    k = int(math.ceil(warm / period - 1e-9))
    while True:
        t = t0 + k * period
        if t > last + 1e-9:
            break
        k += 1
        if t < first_truth - 1e-9:
            continue
        n = 0
        for times in per_beacon.values():
            i = bisect.bisect_right(times, t + 1e-9) - 1
            if i >= 0 and t - times[i] <= fresh + 1e-9:
                n += 1
        counts.append(n)
    if not counts:
        return out
    arr = np.asarray(counts)
    return {"epochs": len(counts), "heardMedian": float(np.median(arr)), "heard3Share": float(np.mean(arr >= 3)),
            "heardZeroShare": float(np.mean(arr == 0))}


def layout_info(layout_text: str) -> dict:
    """Beacon count of the plan actually produced and walkable area (1 cell = 1 m2) of a replay layout."""
    doc = json.loads(layout_text)
    doc = doc.get("layout", doc)
    beacons = sum(1 for e in doc.get("elements", []) if e.get("type") == "beacon")
    cells = int(spatial.build(doc).walkable.sum())
    return {"beaconCount": beacons, "walkableCells": cells,
            "beaconsPer100m2": (100.0 * beacons / cells) if cells else None}
