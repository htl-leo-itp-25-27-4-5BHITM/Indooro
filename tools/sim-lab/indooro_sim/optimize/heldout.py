"""Held-out comparison (design D6): proposal, baseline and uniform grid on the plan-evaluation suite.

The EP-17 sweep builds and runs the recordings (`plan_eval.sweep`), its bootstrap helpers give the intervals; nothing of
their logic is copied. The headline of a plan is the worst world's mean aisle-correct as in EP-17. Over several strategies the
mean of the per-run values is used, and every strategy is also listed alone.
"""
from __future__ import annotations

from pathlib import Path
from typing import Dict, List, Optional, Sequence, Tuple

import numpy as np

from .. import spatial
from ..plan_eval import inputs as PI, suite as PS, sweep as W
from ..plan_eval.compare import NOT_DISTINGUISHABLE

MEAN = "mean-over-strategies"
Positions = Sequence[Tuple[float, float, str]]


def overfit_suspected(design_gain: Optional[float], held_out_gain: Optional[float], fraction: float) -> bool:
    """True when the design gain is positive and the held-out gain is below `fraction` times it (gains as fractions or points)."""
    if design_gain is None or held_out_gain is None or not design_gain > 0:
        return False
    return held_out_gain < fraction * design_gain - 1e-12


def difference_note(ci: Sequence[Optional[float]]) -> str:
    lo, hi = ci
    if lo is None or hi is None:
        return "no comparison possible"
    if lo <= 0.0 <= hi:
        return NOT_DISTINGUISHABLE
    return "above reference" if lo > 0 else "below reference"


def strategy_conflict(proposal: Dict[str, float], reference: Dict[str, float], tol_pp: float) -> bool:
    """One strategy improves while another worsens by more than `tol_pp` percentage points (design scores, fractions)."""
    deltas = [(proposal[s] - reference[s]) * 100.0 for s in proposal if s in reference
              and proposal[s] == proposal[s] and reference[s] == reference[s]]
    return any(d > 0 for d in deltas) and any(d < -tol_pp for d in deltas)


def _worst(mat: np.ndarray, worlds: Sequence[str]) -> Tuple[Optional[str], Optional[float]]:
    means = [None if np.all(np.isnan(row)) else float(np.nanmean(row)) for row in mat]
    i = W.worst_world(means)
    return (None, None) if i is None else (worlds[i], means[i])


def headline_table(mats: Dict[str, np.ndarray], worlds: Sequence[str], seed: int, key: str, resamples: int,
                   pairs: Sequence[Tuple[str, str]]) -> dict:
    """Per plan the worst-world mean with a bootstrap interval, and per (plan, reference) the paired difference."""
    ids = list(mats)
    same = len({m.shape for m in mats.values()}) == 1
    boots = dict(zip(ids, W.bootstrap_headline([mats[i] for i in ids], seed, key, resamples))) if same else {}
    plans: Dict[str, dict] = {}
    for i in ids:
        w, v = _worst(mats[i], worlds)
        plans[i] = {"worstWorld": w, "aisleCorrect": None if v is None else round(v, 6) + 0.0,
                    "ci95": W.interval(boots[i]) if i in boots else [None, None]}
    diffs: List[dict] = []
    for plan, ref in pairs:
        if plan not in mats or ref not in mats:
            continue
        a, b = plans[plan]["aisleCorrect"], plans[ref]["aisleCorrect"]
        ci = W.interval(boots[plan] - boots[ref]) if plan in boots and ref in boots else [None, None]
        gain = None if a is None or b is None else round(a - b, 6) + 0.0
        diffs.append({"plan": plan, "reference": ref, "gain": gain, "ci95": ci, "note": difference_note(ci)})
    return {"plans": plans, "differences": diffs}


def averaged(mats_by_strategy: Dict[str, np.ndarray]) -> np.ndarray:
    import warnings
    stack = np.stack(list(mats_by_strategy.values()))
    with warnings.catch_warnings():
        warnings.simplefilter("ignore", category=RuntimeWarning)
        return np.nanmean(stack, axis=0)


def evaluate(plans: Dict[str, Positions], layout: PI.Layout, model: spatial.SpatialModel, suite: PS.Suite, strategies: Sequence[str],
             binary: str, work: Path, jobs: int, pairs: Sequence[Tuple[str, str]], seed: int, key: str,
             runner=None, cfg: Optional[dict] = None) -> dict:
    """Runs every plan on the suite and returns tables (`MEAN` and per strategy) plus raw counters for the audit."""
    work = Path(work)
    (work / "plans").mkdir(parents=True, exist_ok=True)
    csvs: Dict[str, str] = {}
    for pid, pos in plans.items():
        p = PI.Plan(pid, pid, "optimizer", tuple(PI.PlanBeacon(i + 1, x, y, m, "") for i, (x, y, m) in enumerate(pos)), "")
        path = work / "plans" / f"{pid}.csv"
        PI.write_normalised_csv(p, path)
        csvs[pid] = str(path)
    cfg = cfg or W.metric_cfg()
    tasks = W.build_tasks(layout.path, csvs, {}, model, suite, strategies, binary, str(work), cfg)
    results = (runner or W.run_tasks)(tasks, min(jobs, len(tasks)))
    by_plan: Dict[str, List[dict]] = {pid: [] for pid in plans}
    for r in results:
        by_plan[r["key"].plan].append(r)
    worlds = [w.id for w in suite.worlds]
    resamples = int(suite.bootstrap["resamples"])
    per_strategy_mats: Dict[str, Dict[str, np.ndarray]] = {}
    for sid in strategies:
        per_strategy_mats[sid] = {pid: W.run_matrix(by_plan[pid], suite, sid)[0] for pid in plans}
    tables = {}
    mean_mats = {pid: averaged({sid: per_strategy_mats[sid][pid] for sid in strategies}) for pid in plans}
    tables[MEAN] = headline_table(mean_mats, worlds, seed, f"{key}|{MEAN}", resamples, pairs)
    for sid in strategies:
        tables[sid] = headline_table(per_strategy_mats[sid], worlds, seed, f"{key}|{sid}", resamples, pairs)
    blind = {"runs": len(results), "truthLinesPassed": sum(r["truthLinesPassed"] for r in results),
             "truthLinesRemoved": sum(r["truthLinesRemoved"] for r in results)}
    return {"tables": tables, "blind": blind, "runs": len(results), "results": results}
