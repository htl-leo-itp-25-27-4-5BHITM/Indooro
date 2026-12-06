"""Leave-one-beacon-out robustness: dead beacons the app still expects (design D6)."""
from __future__ import annotations

import math
from typing import Dict, List, Sequence, Tuple

from . import sweep as W
from .inputs import Plan
from .suite import Suite


def select_beacons(minors: Sequence[int], max_beacons: int) -> Tuple[List[int], bool]:
    """Deterministic subset: every k-th minor (sorted) with the smallest k that gives at most `max_beacons`."""
    ordered = sorted(minors)
    if len(ordered) <= max_beacons:
        return ordered, False
    k = math.ceil(len(ordered) / max_beacons)
    return ordered[::k], True


def build_tasks(plan: Plan, plan_csv: str, layout_path: str, model, suite: Suite, strategies: Sequence[str], binary: str,
                work: str, cfg: dict) -> Tuple[List[W.RunTask], List[int], bool]:
    """One task per selected beacon x loo world x loo seed. The declared configuration (the plan CSV) is unchanged: the
    beacon is dead from 0 s but still listed in the replay layout."""
    loo = suite.loo
    selected, sampled = select_beacons([b.minor for b in plan.beacons], int(loo["looMaxBeacons"]))
    index = {b.minor: i for i, b in enumerate(plan.beacons)}
    tasks: List[W.RunTask] = []
    for minor in selected:
        sim_id = W.beacon_sim_id(index[minor])
        for wid in loo["worlds"]:
            doc = W.build_scenario(loo["scenario"], suite.world(wid), model, suite.speed_mps, dead_beacon_ids=[sim_id])
            for seed in loo["seeds"]:
                tasks.append(W.RunTask(W.RunKey(plan.id, loo["scenario"], wid, int(seed), minor), layout_path, plan_csv, doc,
                                       tuple(strategies), binary, work, cfg))
    return tasks, selected, sampled


def _mean(v: Sequence[float]) -> float:
    return sum(v) / len(v) if v else float("nan")


def summarise(loo_runs: Sequence[dict], intact_runs: Sequence[dict], suite: Suite, strategy: str, selected: Sequence[int],
              total: int, sampled: bool) -> dict:
    """Deltas of mean aisle-correct against the intact plan on the same (world, seed) walks."""
    loo = suite.loo
    base: Dict[Tuple[str, int], float] = {}
    for r in intact_runs:
        k = r["key"]
        v = r["strategies"][strategy]["metrics"].get("aisleCorrect")
        if k.scenario == loo["scenario"] and k.world in loo["worlds"] and k.seed in loo["seeds"] and v is not None:
            base[(k.world, k.seed)] = v
    by_beacon: Dict[int, List[Tuple[float, float]]] = {}
    for r in loo_runs:
        k = r["key"]
        v = r["strategies"][strategy]["metrics"].get("aisleCorrect")
        if k.dead is None or v is None or (k.world, k.seed) not in base:
            continue
        by_beacon.setdefault(k.dead, []).append((v, base[(k.world, k.seed)]))
    rows = []
    for minor in sorted(by_beacon):
        pairs = by_beacon[minor]
        dead = _mean([p[0] for p in pairs])
        intact = _mean([p[1] for p in pairs])
        rows.append({"minor": minor, "aisleCorrect": round(dead, 6), "deltaAisleCorrect": round(dead - intact, 6), "runs": len(pairs)})
    threshold = -float(loo["criticalDropPp"]) / 100.0
    critical = [r["minor"] for r in rows if r["deltaAisleCorrect"] <= threshold + 1e-12]
    worst = min(rows, key=lambda r: (r["deltaAisleCorrect"], r["minor"]))["minor"] if rows else None
    return {"strategy": strategy, "beacons": rows, "intactAisleCorrect": round(_mean(list(base.values())), 6) if base else None,
            "worstBeacon": worst, "criticalBeacons": critical, "criticalDropPp": float(loo["criticalDropPp"]),
            "minAisleCorrect": round(min(r["aisleCorrect"] for r in rows), 6) if rows else None,
            "evaluated": len(selected), "total": total, "sampled": sampled}
