"""One budget end to end (design D4 to D7): surrogate start plans, local search on the real strategies, held-out comparison."""
from __future__ import annotations

import math
from dataclasses import dataclass, field
from pathlib import Path
from typing import Callable, Dict, List, Optional, Sequence, Tuple

import numpy as np

from .. import spatial
from ..layout import StoreGrid
from ..plan_eval import inputs as PI, suite as PS
from . import heldout as H, search as SE, surrogate as SU
from .candidates import CandidateSet, snap_to_candidate
from .inputs import Inputs
from .objective import Objective, better
from .suite import DesignSuite

START_ORDER = ("surrogate-greedy", "baseline-fitted")


@dataclass
class Context:
    inputs: Inputs
    grid: StoreGrid
    model: spatial.SpatialModel
    cands: CandidateSet
    suite: DesignSuite
    baseline: PI.Plan
    k: int                                   # minBeaconsPerCell of the coverage rule
    strategies: List[str]
    binary: Optional[str]                    # None with --no-replay
    held_out_suite: Optional[PS.Suite]
    work: Path
    jobs: int = 1
    seed: int = 1
    max_evals: Optional[int] = None
    time_limit_min: Optional[float] = None
    runner: Optional[Callable] = None
    clock: Optional[Callable[[], float]] = None
    walks: Dict[tuple, set] = field(default_factory=dict)
    blind: Dict[str, int] = field(default_factory=lambda: {"runs": 0, "truthLinesPassed": 0, "truthLinesRemoved": 0})


@dataclass
class BudgetResult:
    n: int
    doc: dict
    trace: List[SE.TraceEntry]
    positions: List[dict]                    # fixed first, then the proposal in (y, x) order, minors assigned
    baseline_xy: List[Tuple[float, float, str]]
    moved: List[Tuple[Tuple[float, float], Tuple[float, float]]]     # (baseline position, proposal position) of snapped beacons
    walkable_per_100m2: float


def _r(v, n=6):
    return None if v is None or (isinstance(v, float) and math.isnan(v)) else round(float(v), n) + 0.0


def final_positions(fixed: Sequence[PI.PlanBeacon], cands: CandidateSet, slots: Sequence[int]) -> List[dict]:
    """Fixed beacons keep their minors; proposed ones are numbered from max(fixed minor) + 1 in (y, x) order."""
    out = [{"minor": b.minor, "x_m": float(b.x), "y_m": float(b.y), "mount": b.mount, "candidateId": None, "fixed": True} for b in fixed]
    offset = max([b.minor for b in fixed], default=0)
    chosen = sorted((cands.items[i] for i in slots), key=lambda c: (c.y, c.x, c.id))
    for j, c in enumerate(chosen):
        out.append({"minor": offset + j + 1, "x_m": c.x, "y_m": c.y, "mount": c.mount, "candidateId": c.id, "fixed": False})
    return out


def _cols(sur: SU.Surrogate, fixed_cols: Sequence[int], ids: Sequence[int]) -> Optional[List[int]]:
    cols = [sur.col_of_candidate(i) for i in ids]
    return None if any(c is None for c in cols) else list(fixed_cols) + cols


def _surrogate_scores(ctx: Context, sur: SU.Surrogate, fixed_xy, groups: Dict[str, Sequence[int]]) -> Dict[str, float]:
    missing = [i for ids in groups.values() for i in ids if sur.col_of_candidate(i) is None]
    if missing:
        sur = SU.Surrogate.build(ctx.grid, ctx.cands, ctx.suite.worlds, ctx.k, fixed_xy, include=sorted(set(i for ids in groups.values() for i in ids)),
                                 max_matrix_cells=ctx.suite.max_matrix_cells)
    fixed = sur.fixed_cols()
    return {name: round(sur.score(fixed + [sur.col_of_candidate(i) for i in ids]), 6) for name, ids in groups.items()}


def run_budget(ctx: Context, n: int) -> BudgetResult:
    inp = ctx.inputs
    fixed = list(inp.fixed_beacons)
    free = n - len(fixed)
    suite = ctx.suite
    base_xy = [(b.x, b.y) for b in ctx.baseline.beacons]
    base_pos = [(b.x, b.y, b.mount) for b in ctx.baseline.beacons]
    fixed_xy = [(b.x, b.y) for b in fixed]
    walkable = int(ctx.model.walkable.sum())
    snapped = SU.baseline_snapped(ctx.cands, base_xy)
    sur = SU.Surrogate.build(ctx.grid, ctx.cands, suite.worlds, ctx.k, fixed_xy, include=snapped, max_matrix_cells=suite.max_matrix_cells)
    thinned = sur.thinned
    starts = SU.start_plans(sur, ctx.cands, len(fixed), base_xy, n)
    fixed_cols = sur.fixed_cols()
    warnings = [w for w in inp.warnings if w.startswith("W_TOO_FEW_BEACONS") and f"budget {n} " in w]
    full = ctx.binary is not None and n >= 3 and free >= 1

    uniform_ids = SU.uniform_grid(ctx.grid, ctx.cands, n, fixed_xy)
    sur_start = {name: sur.score(fixed_cols + [sur.col_of_candidate(i) for i in ids]) for name, ids in starts.items()}
    search_doc: dict = {"evals": 0, "accepted": 0, "converged": False, "complete": True, "trace": [], "passes": 0, "stop": "no estimator run"}
    trace: List[SE.TraceEntry] = []
    design: dict = {}
    held: Optional[dict] = None
    flags = {"overfitSuspected": False, "strategyConflict": False, "notDistinguishableFromUniformGrid": False}
    obj = None
    if free < 1:
        start_name, final_ids = "fixed-only", []
        warnings.append(f"W_NO_FREE_BEACONS: budget {n} equals the number of fixed beacons; nothing to place")
    elif not full:
        start_name = max(START_ORDER, key=lambda s: (sur_start[s], -START_ORDER.index(s)))
        final_ids = starts[start_name]
    else:
        obj = Objective(inp.layout, ctx.model, suite, ctx.strategies, ctx.binary, ctx.cands, fixed, ctx.jobs,
                        str(ctx.work / f"b{n}"), tag=f"b{n}", runner=ctx.runner)
        try:
            scored = {name: obj.score_slots(ids) for name, ids in starts.items()}
            start_name = START_ORDER[0]
            for name in START_ORDER[1:]:
                if better(scored[name], scored[start_name]):
                    start_name = name
            start_slots = list(starts[start_name])
            uniform = obj.score_slots(uniform_ids)
            baseline_score = obj.score_positions(f"b{n}-baseline", base_pos)

            def order_fn(slots: Sequence[int]) -> List[int]:
                cols = _cols(sur, fixed_cols, slots)
                losses = sur.marginal_loss(cols)[len(fixed_cols):] if cols else [0.0] * len(slots)
                return sorted(range(len(slots)), key=lambda p: (losses[p], p))

            cfg = SE.SearchConfig(suite.min_gain_pp, suite.neighbours, ctx.max_evals if ctx.max_evals is not None else suite.max_evals,
                                  ctx.time_limit_min if ctx.time_limit_min is not None else suite.time_limit_min, ctx.seed,
                                  int(suite.bootstrap["seed"]), min(int(suite.bootstrap["resamples"]), SE.RESAMPLES))
            res = SE.local_search(start_slots, scored[start_name], obj.score_slots, ctx.cands, order_fn, cfg,
                                  **({"clock": ctx.clock} if ctx.clock else {}))
            final_ids, trace = res.slots, res.trace
            search_doc = {"evals": res.evals, "accepted": res.accepted, "converged": res.converged, "complete": res.complete,
                          "passes": res.passes, "stop": res.stop,
                          "trace": [{"eval": t.eval, "pass": t.pass_no, "slot": t.slot, "from": t.from_id, "to": t.to_id, "value": _r(t.value),
                                     "gainPp": _r(t.gain_pp, 4), "ciLowPp": _r(t.ci_low_pp, 4), "accepted": t.accepted, "reason": t.reason}
                                    for t in res.trace]}
            fitted = scored["baseline-fitted"]
            design = {"suiteSha256": suite.sha256, "seeds": list(suite.seeds),
                      "scoreBaseline": _r(baseline_score.value), "scoreProposal": _r(res.score.value),
                      "scoreUniformGrid": _r(uniform.value), "scoreBaselineFitted": _r(fitted.value),
                      "scoreStartPlan": _r(scored[start_name].value),
                      "gainToBaseline": _r(res.score.value - baseline_score.value), "gainToUniformGrid": _r(res.score.value - uniform.value),
                      "perStrategy": {s: {"baseline": _r(baseline_score.per_strategy[s]), "proposal": _r(res.score.per_strategy[s]),
                                          "uniformGrid": _r(uniform.per_strategy[s])} for s in ctx.strategies},
                      "runs": int(len(res.score.runs))}
            if len(ctx.strategies) > 1:
                flags["strategyConflict"] = H.strategy_conflict(res.score.per_strategy, baseline_score.per_strategy, suite.strategy_regression_pp)
            for k_, v_ in obj.walks.items():
                ctx.walks.setdefault(k_, set()).update(v_)
            for k_ in ctx.blind:
                ctx.blind[k_] += obj.blind[k_]
        finally:
            obj.close()
    positions = final_positions(fixed, ctx.cands, final_ids)

    # ---- held-out comparison (needs the estimator runs)
    if full and ctx.held_out_suite is not None and final_ids:
        plans = {"proposal": [(p["x_m"], p["y_m"], p["mount"]) for p in positions], "baseline": base_pos,
                 "uniform-grid": [(b.x, b.y, b.mount) for b in fixed] + [(ctx.cands.items[i].x, ctx.cands.items[i].y, ctx.cands.items[i].mount) for i in uniform_ids]}
        pairs = [("proposal", "baseline"), ("proposal", "uniform-grid")]
        if len(base_pos) != n:
            fit_ids = starts["baseline-fitted"]
            plans["baseline-fitted"] = [(b.x, b.y, b.mount) for b in fixed] + [(ctx.cands.items[i].x, ctx.cands.items[i].y, ctx.cands.items[i].mount) for i in fit_ids]
            pairs.append(("proposal", "baseline-fitted"))
        out = H.evaluate(plans, inp.layout, ctx.model, ctx.held_out_suite, ctx.strategies, ctx.binary, ctx.work / f"b{n}-heldout", ctx.jobs, pairs,
                         int(ctx.held_out_suite.bootstrap["seed"]) + ctx.seed, f"optimize|b{n}", runner=ctx.runner)
        for k_ in ctx.blind:
            ctx.blind[k_] += out["blind"][k_]
        for r in out["results"]:
            kk = r["key"]
            ctx.walks.setdefault(("heldout", kk.scenario, kk.world, kk.seed), set()).add(r["truthSha256"])
        mean_t = out["tables"][H.MEAN]
        gains = {d["reference"]: d for d in mean_t["differences"]}
        design_gains = {"baseline": design.get("gainToBaseline"), "uniform-grid": design.get("gainToUniformGrid")}
        flags["overfitSuspected"] = any(H.overfit_suspected(design_gains.get(ref), gains[ref]["gain"], suite.overfit_fraction)
                                        for ref in ("baseline", "uniform-grid") if ref in gains)
        flags["notDistinguishableFromUniformGrid"] = gains["uniform-grid"]["note"] == "not distinguishable"
        held = {"suite": {"id": ctx.held_out_suite.id, "sha256": ctx.held_out_suite.sha256, "scenarios": list(ctx.held_out_suite.scenarios),
                          "seeds": list(ctx.held_out_suite.seeds), "worlds": [w.id for w in ctx.held_out_suite.worlds]},
                "headline": "worst world's mean aisle-correct, 95 percent bootstrap interval",
                "plans": {name: {"beaconCount": len(plans[name]), "meanOverStrategies": mean_t["plans"][name],
                                 "strategies": {s: out["tables"][s]["plans"][name] for s in ctx.strategies}} for name in plans},
                "differences": {ref: {"meanOverStrategies": d, "strategies": {s: next(x for x in out["tables"][s]["differences"] if x["reference"] == ref)
                                                                               for s in ctx.strategies}} for ref, d in gains.items()},
                "designGainToBaseline": design_gains["baseline"], "designGainToUniformGrid": design_gains["uniform-grid"],
                "overfitFraction": suite.overfit_fraction}

    # ---- surrogate scores
    groups = {"before": starts["baseline-fitted"], "after": final_ids}
    scores = _surrogate_scores(ctx, sur, fixed_xy, groups)
    doc = {"n": n, "fixedCount": len(fixed), "startPlan": start_name, "startPlans": {k_: sorted(v) for k_, v in starts.items()},
           "plan": {"positions": [{"minor": p["minor"], "x_m": p["x_m"], "y_m": p["y_m"], "mount": p["mount"], "candidateId": p["candidateId"]} for p in positions]},
           "baselineBeaconCount": len(base_pos), "beaconsPer100m2": _r(len(positions) / (walkable / 100.0) if walkable else 0.0),
           "surrogate": {"before": scores["before"], "after": scores["after"], "thinned": thinned, "worlds": [w.id for w in suite.worlds]},
           "design": design, "heldOut": held, "search": search_doc, "flags": flags, "warnings": sorted(warnings)}
    moved = _moved_pairs(base_xy, positions)
    return BudgetResult(n, doc, trace, positions, base_pos, moved, len(positions) / (walkable / 100.0) if walkable else 0.0)


def _moved_pairs(base_xy, positions) -> List[Tuple[Tuple[float, float], Tuple[float, float]]]:
    """Connector pairs for the map: every baseline beacon with its nearest proposed beacon when they are further apart than 0.25 m
    (one proposed beacon is used once; nearest first)."""
    prop = [(p["x_m"], p["y_m"]) for p in positions]
    free = list(range(len(prop)))
    pairs: List[Tuple[Tuple[float, float], Tuple[float, float]]] = []
    cand = sorted(((math.hypot(bx - px, by - py), bi, pi) for bi, (bx, by) in enumerate(base_xy) for pi, (px, py) in enumerate(prop)))
    used_b, used_p = set(), set()
    for d, bi, pi in cand:
        if bi in used_b or pi in used_p:
            continue
        used_b.add(bi)
        used_p.add(pi)
        if d > 0.25:
            pairs.append((tuple(base_xy[bi]), prop[pi]))
    return pairs
