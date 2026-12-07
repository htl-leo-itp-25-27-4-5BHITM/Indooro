"""`simlab plan-optimize`: propose beacon positions under a beacon budget by simulation (advisory, simulated).

Exit codes: 0 done (also when nothing improved), 2 invalid input, 3 generation or replay failure. No pass/fail exit code.
"""
from __future__ import annotations

import json
import shutil
import sys
import tempfile
from pathlib import Path
from typing import Dict, List, Optional

from ..bench import audit as BA, replay_adapter as R
from ..layout import grid_from_layout
from ..plan_eval import coverage as PCV, inputs as PI, suite as PS, sweep as W
from . import ADVISORY, LABEL, ORIGIN, E_BUDGET_EXCEEDS_CANDIDATES, MIN_BUDGET_WALKING
from . import candidates as CA, inputs as I, pipeline as PL, proposal as PR, report as RP, suite as SU

EXIT_OK, EXIT_INVALID, EXIT_FAILURE = 0, 2, 3


def _err(msg: str) -> None:
    print(msg, file=sys.stderr)


def audit_checks(ctx: PL.Context, suite: SU.DesignSuite, held: Optional[PS.Suite], full: bool) -> List[dict]:
    def check(cid, holds, details):
        return {"id": cid, "holds": bool(holds), "details": details}
    reserved = SU.other_suites_seeds()
    held_seeds = list(held.seeds) if held else []
    disjoint = not (set(suite.seeds) & (reserved | set(held_seeds))) and all(SU.DESIGN_SEED_MIN <= s <= SU.DESIGN_SEED_MAX for s in suite.seeds)
    out = [check("design-held-out", disjoint, {"designSeeds": list(suite.seeds), "heldOutSeeds": held_seeds,
                                               "reservedRange": [SU.DESIGN_SEED_MIN, SU.DESIGN_SEED_MAX]}),
           check("labels", ORIGIN == "simulated" and ADVISORY and bool(LABEL), {"origin": ORIGIN, "label": LABEL})]
    if full and ctx.blind["runs"] > 0:
        blind = BA.blind_input(dict(ctx.blind))
        out.append(check("blind-input", blind["passed"], blind["details"]))
    if full:
        bad = sorted(f"{'/'.join(map(str, k))}" for k, v in ctx.walks.items() if len(v) != 1)
        out.append(check("identical-walks", not bad, {"groups": len(ctx.walks), "mismatching": bad}))
    return sorted(out, key=lambda c: c["id"])


def schema_path() -> Path:
    from . import OPTIMIZE_ROOT
    return OPTIMIZE_ROOT / "schema" / "indooro-plan-proposal-1.schema.json"


def validate_proposal(doc: dict):
    from .. import scenario as sc
    return sc.validate_schema(doc, json.loads(schema_path().read_text(encoding="utf-8")))


def _write(path: Path, text: str) -> None:
    path.write_text(text, encoding="utf-8", newline="\n")


def optimize(a, progress=None, runner=None) -> List[str]:
    """Runs the optimisation and writes every output file. Returns the written file names (sorted)."""
    out = Path(a.out)
    inp = I.load_inputs(a.layout, a.budget, a.fixed_plan, a.baseline_plan)
    suite = SU.load_suite(a.suite, None)
    cands = CA.load_candidates(a.layout, a.planner_dir, a.candidates_csv)
    nfixed = len(inp.fixed_beacons)
    for n in inp.budgets:
        if n - nfixed > len(cands):
            raise PI.PlanEvalError(E_BUDGET_EXCEEDS_CANDIDATES, f"budget {n} needs {n - nfixed} free positions, the layout has {len(cands)} candidates")
    if inp.baseline is not None:
        baseline = inp.baseline
    else:
        baseline, _info = CA.planner_baseline(a.layout, a.planner_dir)
    try:
        rule = PCV.load_rule()
    except ValueError as e:
        raise PI.PlanEvalError("E_RULE_UNREADABLE", str(e).split(": ", 1)[-1]) from e
    layout = inp.layout
    grid = grid_from_layout(layout.doc, layout.file)
    full = not a.no_replay
    binary: Optional[Path] = None
    strategies: List[str] = []
    held_suite = None
    identity = None
    if full:
        binary = R.discover(a.replay_bin)
        provenance = R.verify(binary, a.replay_provenance)
        known = R.known_strategies(binary)
        strategies = list(a.strategy) if a.strategy else list(suite.strategies) + [s for s in suite.optional_strategies if s in known]
        unknown = [s for s in strategies if s not in known]
        if unknown:
            raise PI.PlanEvalError("E_STRATEGY_UNKNOWN", f"unknown strategy {', '.join(unknown)}; the replay binary knows: {', '.join(known)}")
        identity = R.attach_provenance(R.identity(binary), provenance)
        held_suite = PS.load_suite(suite.held_out_suite)
        clash = sorted(set(suite.seeds) & set(held_suite.seeds))
        if clash:
            raise PI.PlanEvalError(SU.E_SEED_OVERLAP, f"design seed {clash[0]} is also a seed of the held-out suite {held_suite.id}")
    if a.work:
        work = Path(a.work)
        work.mkdir(parents=True, exist_ok=True)
        cleanup = None
    else:
        work = Path(tempfile.mkdtemp(prefix="plan-optimize-"))
        cleanup = work
    try:
        ctx = PL.Context(inp, grid, grid.model, cands, suite, baseline, rule.min_beacons_per_cell, strategies, str(binary) if binary else None,
                         held_suite, work, a.jobs, a.seed, a.max_evals, a.time_limit_min, runner)
        results = []
        for n in inp.budgets:
            if a.verbose:
                _err(f"plan-optimize: budget {n}")
            results.append(PL.run_budget(ctx, n))
    finally:
        if cleanup:
            shutil.rmtree(cleanup, ignore_errors=True)
    checks = audit_checks(ctx, suite, held_suite, full)
    if any(c["id"] == "blind-input" and not c["holds"] for c in checks):
        raise PI.PlanEvalError("E_BLIND_INPUT", "blind-input audit failed: a truth line reached the estimator adapter")
    walkable = int(grid.model.walkable.sum())
    multi = len(results) > 1
    files: Dict[str, str] = {}
    for r in results:
        sfx = f"-{r.n}" if multi else ""
        files[f"beacons-proposal{sfx}.csv"] = PR.proposal_csv(r.positions)
        files[f"proposal-map{sfx}.svg"] = RP.map_svg(grid, r.n, r.positions, r.baseline_xy, r.moved)
    docs = [r.doc for r in results]
    files["search-trace.csv"] = RP.trace_csv(docs)
    if multi:
        files["budget-curve.csv"] = RP.curve_csv(docs, walkable)
    names = sorted(list(files) + ["plan-proposal.json", "plan-proposal.md"])
    doc = PR.assemble(ctx, results, checks, names, full, strategies)
    if identity:
        doc["replayBinaryIdentity"] = identity
    errs = validate_proposal(doc)
    if errs:
        raise PI.PlanEvalError("E_REPORT_SCHEMA", "the generated proposal violates its schema: " + "; ".join(f"{p} {m}" for p, m in errs[:5]))
    out.mkdir(parents=True, exist_ok=True)
    for name, text in files.items():
        _write(out / name, text)
    _write(out / "plan-proposal.json", PR.dumps(doc))
    _write(out / "plan-proposal.md", RP.markdown(doc, walkable))
    return names


def _cmd(a) -> int:
    try:
        names = optimize(a)
    except (PI.PlanEvalError, R.ReplayUsageError) as e:
        _err(f"error: {e}")
        return EXIT_INVALID
    except W.SweepFailure as e:
        _err(f"error: E_SWEEP_FAILED: {e}")
        return EXIT_FAILURE
    for n in names:
        print(n)
    return EXIT_OK


def register(sub) -> None:
    p = sub.add_parser("plan-optimize", help="propose beacon positions under a beacon budget by simulation (advisory, simulated)")
    p.add_argument("--layout", required=True, help="layout JSON (1 unit = 1 m)")
    p.add_argument("--budget", nargs="+", required=True, help="total number of beacons including fixed ones; several values give a table")
    p.add_argument("--baseline-plan", help="plan to compare with (planner or Lab CSV); default: the planner run with the rule defaults")
    p.add_argument("--fixed-plan", help="CSV of beacons that are already mounted: they stay where they are and count against the budget")
    p.add_argument("--candidates-csv", help="candidate positions (header id,x_m,y_m,mount,notes) instead of the planner's")
    p.add_argument("--planner-dir", help="directory of the planner modules (default scripts/beacon-planner)")
    p.add_argument("--suite", default="default", help="default, quick or a design suite JSON file")
    p.add_argument("--strategy", action="append", help="strategy id of the replay binary (repeatable; default: the suite's)")
    p.add_argument("--max-evals", type=int, help="limit of search evaluations per budget (default: the suite's)")
    p.add_argument("--time-limit-min", type=float, help="time limit of the search per budget in minutes (default: the suite's)")
    p.add_argument("--no-replay", action="store_true", help="stage 1 only: model coverage, no estimator run")
    p.add_argument("--seed", type=int, default=1, help="seeds the bootstrap and tie-breaks only")
    p.add_argument("--jobs", type=int, default=1)
    p.add_argument("--replay-bin", help="path to indooro-replay (default: $INDOORO_REPLAY_BIN)")
    R.add_option(p)
    p.add_argument("--work", help="work directory (default: a temporary directory)")
    p.add_argument("--verbose", action="store_true")
    p.add_argument("--out", required=True)
    p.set_defaults(fn=_cmd)
