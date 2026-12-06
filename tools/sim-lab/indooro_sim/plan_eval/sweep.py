"""Scenario construction and the walking sweep on top of the benchmark building blocks (design D4).

The generated scenario `coverage-tour` walks every aisle centre line of the derived spatial model. Recordings are generated
per plan x scenario x world x seed with identical walks for every plan, passed truth-stripped to the replay adapter and
scored with the benchmark metrics. Only public functions of `indooro_sim.bench` are used.
"""
from __future__ import annotations

import hashlib
import json
import math
import shutil
import tempfile
import time
from concurrent.futures import ProcessPoolExecutor
from dataclasses import dataclass
from pathlib import Path
from typing import Callable, Dict, List, Optional, Sequence, Tuple

from .. import generate as gen
from .. import scenario as sc
from .. import spatial
from ..bench import replay_adapter as R
from ..bench.metrics import compute_run_metrics
from ..layout import StoreGrid, grid_from_layout
from .suite import TOUR, Suite, World

OUTCOME_CODE = {"correct": "c", "wrong": "w", "undecided": "u", "failed": "f"}
KEEP_METRICS = ("epochs", "failedEpochs", "failureRate", "errorMean", "p90", "aisleEpochs", "aisleCorrect", "wrongAisle",
                "aisleUndecided", "aisleFailed", "jumpRate")


class SweepFailure(RuntimeError):
    """Generation or replay failure of one run (exit 3); the message names plan, scenario, world and seed."""


# ------------------------------------------------------------------ the generated scenario

def _aisle_line(model: dict, aisle: dict) -> List[Tuple[int, int]]:
    cells = [(x, y) for (y, x0, x1) in aisle["runs"] for x in range(x0, x1 + 1)]
    if aisle["orientation"] == "vertical":
        xs = sorted(c[0] for c in cells)
        cx = xs[len(xs) // 2]
        return sorted((c for c in cells if c[0] == cx), key=lambda c: c[1])
    ys = sorted(c[1] for c in cells)
    cy = ys[len(ys) // 2]
    return sorted((c for c in cells if c[1] == cy), key=lambda c: c[0])


def tour_waypoints(model: spatial.SpatialModel) -> Tuple[List[Tuple[int, int]], List[str], List[str]]:
    """(waypoints, visited aisle ids in order, aisle ids left out because they are not connected to the main component).

    Start at the first entrance cell of the main component (else the first aisle end), then the aisle centre lines in
    nearest-neighbour order (Manhattan distance, ties by model order); the shortest paths between the legs cover the cross
    connections."""
    m = model.model
    comps = m["components"]
    main = max(range(len(comps)), key=lambda i: (comps[i]["size"], -i)) if comps else 0
    main_id = f"k{main}"
    legs = []
    skipped: List[str] = []
    for a in m["aisles"]:
        line = _aisle_line(m, a)
        if a["componentId"] != main_id or len(line) < 2:
            skipped.append(a["id"])
            continue
        legs.append((a["id"], line[0], line[-1]))
    if not legs:
        raise ValueError("the layout has no aisle to walk")
    start = next((tuple(e["cell"]) for e in m["entrances"] if e["cell"] and e["componentId"] == main_id), legs[0][1])
    waypoints: List[Tuple[int, int]] = [start]
    order: List[str] = []
    cur = start
    todo = list(legs)
    while todo:
        def dist(c):
            return abs(c[0] - cur[0]) + abs(c[1] - cur[1])
        best = min(range(len(todo)), key=lambda i: (min(dist(todo[i][1]), dist(todo[i][2])), i))
        aid, s, e = todo.pop(best)
        entry, exit_ = (s, e) if dist(s) <= dist(e) else (e, s)
        waypoints += [entry, exit_]
        order.append(aid)
        cur = exit_
    return waypoints, order, skipped


def coverage_tour_scenario(model: spatial.SpatialModel, speed_mps: float = 1.0) -> dict:
    waypoints, _, _ = tour_waypoints(model)
    return {"schema": "indooro-sim-scenario/1", "id": TOUR,
            "description": "Generated: every aisle centre line in nearest-neighbour order with shortest paths between (plan evaluation).",
            "tags": ["plan-eval"], "layout": {"builtin": "demo-supermarket"}, "beacons": {"plan": "csv"},
            "walker": {"kind": "route", "waypoints": [list(c) for c in waypoints], "speedMps": speed_mps},
            "device": {"profile": "profile-ios-default", "offsetDb": 0, "rangingPeriodS": 1.0, "mode": "ranging"}}


def build_scenario(scenario_id: str, world: World, model: spatial.SpatialModel, speed_mps: float = 1.0,
                   dead_beacon_ids: Sequence[str] = ()) -> dict:
    """Scenario dict with the world applied as the benchmark does (`corpus.resolved_scenario`): the world's parameters sit
    under the scenario's own `world` block, its `deviceOffsetDb` is added to the device offset. Dead beacons: `beacon_dead`
    from 0 s with no end; the declared configuration still lists them."""
    doc = coverage_tour_scenario(model, speed_mps) if scenario_id == TOUR else json.loads(json.dumps(sc.load_scenario(scenario_id)))
    doc["beacons"] = {"plan": "csv"}
    doc["world"] = {**world.params, **doc.get("world", {})}
    device = doc.setdefault("device", {})
    device["offsetDb"] = float(device.get("offsetDb", 0.0)) + world.device_offset_db
    if dead_beacon_ids:
        doc["events"] = list(doc.get("events", [])) + [{"kind": "beacon_dead", "beacon": b, "fromS": 0} for b in dead_beacon_ids]
    errs = sc.validate_scenario(doc)
    if errs:
        raise ValueError("generated scenario is invalid: " + "; ".join(f"{p} {m}" for p, m in errs))
    return doc


def beacon_sim_id(index: int) -> str:
    """The simulator names plan beacons SIM01, SIM02, ... in plan order."""
    return f"SIM{index + 1:02d}"


# ------------------------------------------------------------------ one run

@dataclass(frozen=True)
class RunKey:
    plan: str
    scenario: str
    world: str
    seed: int
    dead: Optional[int] = None        # minor of the dead beacon (leave-one-out), None for the intact plan

    def label(self) -> str:
        extra = f", beacon {self.dead} dead" if self.dead is not None else ""
        return f"plan {self.plan}, scenario {self.scenario}, world {self.world}, seed {self.seed}{extra}"


@dataclass
class RunTask:
    key: RunKey
    layout_path: str
    plan_csv: str
    scenario: dict
    strategies: Tuple[str, ...]
    binary: str
    work: str
    cfg: dict


_MODELS: Dict[str, spatial.SpatialModel] = {}


def _layout_model(path: str) -> spatial.SpatialModel:
    if path not in _MODELS:
        doc = json.loads(Path(path).read_text(encoding="utf-8"))
        _MODELS[path] = spatial.build(doc.get("layout", doc))
    return _MODELS[path]


def execute(task: RunTask) -> dict:
    """One recording through every strategy (worker process). Returns per-strategy metrics and compact epoch records."""
    from ..bench.runner import event_end, parse_recording
    key = task.key
    try:
        g = gen.generate(task.scenario, key.seed, layout=task.layout_path, plan=task.plan_csv)
    except Exception as e:                                           # generation failure is exit 3, never skipped
        raise SweepFailure(f"{key.label()}: generation failed: {e}") from e
    neutral = Path(tempfile.mkdtemp(prefix="blind-", dir=task.work))
    try:
        stripped, removed = R.strip_for_estimator(g.recording)
        assert R.count_truth_lines(stripped) == 0, "blind-input violated: a truth line reached the adapter"
        (neutral / "input.jsonl").write_text(stripped, encoding="utf-8", newline="\n")
        (neutral / "layout.json").write_text(g.layout, encoding="utf-8", newline="\n")
        try:
            ticks, _doc = R.run(Path(task.binary), neutral / "input.jsonl", neutral / "layout.json", task.strategies,
                                neutral / "replay", "run", key.label())
        except R.ReplayError as e:
            raise SweepFailure(f"{key.label()}: {e}") from e
        truth, heard, start = parse_recording(g.recording)
        model = _layout_model(task.layout_path)
        end = event_end(task.scenario, start)
        out = {}
        for sid in task.strategies:
            rm = compute_run_metrics(model, truth, ticks[sid], heard=heard, cfg=task.cfg, t_start=(heard[0] if heard else None), event_end=end)
            cells = [[e["truthCell"][0], e["truthCell"][1], OUTCOME_CODE[e["outcome"]]] for e in rm.epochs if e["outcome"] is not None]
            out[sid] = {"metrics": {k: rm.metrics.get(k) for k in KEEP_METRICS}, "cells": cells}
        truth_sha = hashlib.sha256(json.dumps(truth).encode("utf-8")).hexdigest()
        return {"key": key, "strategies": out, "truthLinesPassed": R.count_truth_lines(stripped), "truthLinesRemoved": removed,
                "truthSha256": truth_sha, "heardBeacons": sorted(heard_ids(g.recording))}
    finally:
        shutil.rmtree(neutral, ignore_errors=True)


def heard_ids(recording: str) -> set:
    """Beacon ids that appear in `measurement` lines of a recording (leave-one-out check: the dead one never does)."""
    return {d["beacon"] for d in (json.loads(l) for l in recording.splitlines() if l.strip()) if d.get("type") == "measurement"}


def run_tasks(tasks: Sequence[RunTask], jobs: int = 1, progress: Optional[Callable[[int, int], None]] = None) -> List[dict]:
    """Runs all tasks; results sorted by key (output does not depend on scheduling). The first failure stops the run."""
    results: List[dict] = []
    if jobs > 1 and len(tasks) > 1:
        with ProcessPoolExecutor(max_workers=jobs) as pool:
            futures = [pool.submit(execute, t) for t in tasks]
            try:
                for f in futures:
                    results.append(f.result())
                    if progress:
                        progress(len(results), len(tasks))
            except BaseException:
                for f in futures:
                    f.cancel()
                raise
    else:
        for t in tasks:
            results.append(execute(t))
            if progress:
                progress(len(results), len(tasks))
    results.sort(key=lambda r: (r["key"].plan, r["key"].scenario, r["key"].world, r["key"].seed,
                                -1 if r["key"].dead is None else r["key"].dead))
    return results


# ------------------------------------------------------------------ task building and aggregation

def metric_cfg() -> dict:
    """Metric configuration of the benchmark corpus manifest (warm-up, freshness, jump speed, epoch period)."""
    from ..bench import corpus as C
    from ..bench.runner import metric_config
    return metric_config(C.load_manifest())


def build_tasks(layout_path: str, plan_csvs: Dict[str, str], plan_minors: Dict[str, Sequence[int]], model: spatial.SpatialModel,
                suite: Suite, strategies: Sequence[str], binary: str, work: str, cfg: dict) -> List[RunTask]:
    """One task per plan x scenario x world x seed (the intact plans). Walks and seeds are identical for every plan."""
    tasks: List[RunTask] = []
    for pid in plan_csvs:
        for scen in suite.scenarios:
            for w in suite.worlds:
                doc = build_scenario(scen, w, model, suite.speed_mps)
                for seed in suite.seeds:
                    tasks.append(RunTask(RunKey(pid, scen, w.id, seed), layout_path, plan_csvs[pid], doc, tuple(strategies),
                                         binary, work, cfg))
    return tasks


def _mean(values: Sequence[Optional[float]]) -> Optional[float]:
    v = [x for x in values if x is not None]
    return float(sum(v) / len(v)) if v else None


def run_matrix(runs: Sequence[dict], suite: Suite, strategy: str, metric: str = "aisleCorrect",
               scenarios: Optional[Sequence[str]] = None, worlds: Optional[Sequence[str]] = None,
               seeds: Optional[Sequence[int]] = None):
    """[worlds, runs] float matrix (NaN for a missing value); columns are the sorted (scenario, seed) pairs."""
    import numpy as np
    wl = list(worlds) if worlds else [w.id for w in suite.worlds]
    cols = sorted({(r["key"].scenario, r["key"].seed) for r in runs
                   if (scenarios is None or r["key"].scenario in scenarios) and (seeds is None or r["key"].seed in seeds)})
    index = {c: i for i, c in enumerate(cols)}
    mat = np.full((len(wl), len(cols)), np.nan)
    for r in runs:
        k = r["key"]
        c = (k.scenario, k.seed)
        if k.world in wl and c in index:
            v = r["strategies"][strategy]["metrics"].get(metric)
            if v is not None:
                mat[wl.index(k.world), index[c]] = v
    return mat, cols


def _nanmean(a, axis):
    import numpy as np
    import warnings
    with warnings.catch_warnings():
        warnings.simplefilter("ignore", category=RuntimeWarning)
        return np.nanmean(a, axis=axis)


def _nanmin(a, axis):
    import numpy as np
    import warnings
    with warnings.catch_warnings():
        warnings.simplefilter("ignore", category=RuntimeWarning)
        return np.nanmin(a, axis=axis)


def worst_world(means: Sequence[Optional[float]]) -> Optional[int]:
    """Index of the world with the lowest mean aisle-correct (first on ties); None when no world has a value."""
    valid = [(m, i) for i, m in enumerate(means) if m is not None]
    return min(valid)[1] if valid else None


def summarise(runs: Sequence[dict], suite: Suite, strategy: str) -> dict:
    """Per-world means and the headline (worst world's mean aisle-correct) of one plan and strategy."""
    per_world = []
    for w in suite.worlds:
        sel = [r for r in runs if r["key"].world == w.id]
        vals = {m: _mean([r["strategies"][strategy]["metrics"].get(m) for r in sel])
                for m in ("aisleCorrect", "wrongAisle", "aisleUndecided", "aisleFailed", "failureRate", "p90")}
        per_world.append({"world": w.id, "runs": len(sel), **vals})
    i = worst_world([p["aisleCorrect"] for p in per_world])
    headline = None
    if i is not None:
        headline = {"world": per_world[i]["world"], "aisleCorrect": per_world[i]["aisleCorrect"],
                    "wrongAisle": per_world[i]["wrongAisle"], "failureRate": per_world[i]["failureRate"]}
    nominal = next((p for p in per_world if p["world"] == "nominal"), None)
    return {"perWorld": per_world, "headline": headline, "nominal": nominal and {"aisleCorrect": nominal["aisleCorrect"], "wrongAisle": nominal["wrongAisle"]}}


def bootstrap_headline(matrices: Sequence, seed: int, key: str, resamples: int):
    """Resample the run columns jointly for every matrix; returns [matrix][resample] worst-world means."""
    import numpy as np
    from ..bench import stats as S
    n = matrices[0].shape[1]
    if n == 0:
        return [np.full(resamples, np.nan) for _ in matrices]
    rng = S.rng_for(seed, key)
    idx = rng.integers(0, n, size=(resamples, n))
    out = []
    for m in matrices:
        boot = _nanmean(m[:, idx], axis=2)          # [worlds, resamples]
        out.append(_nanmin(boot, axis=0))
    return out


def interval(samples) -> List[Optional[float]]:
    import numpy as np
    s = samples[~np.isnan(samples)]
    return [None, None] if len(s) == 0 else [round(float(np.percentile(s, 2.5)), 6) + 0.0, round(float(np.percentile(s, 97.5)), 6) + 0.0]
