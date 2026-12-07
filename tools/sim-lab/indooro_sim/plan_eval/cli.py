"""`simlab plan-eval`: evaluate beacon plans by simulation. Exit codes: 0 done, 2 invalid input, 3 generation or replay failure.

There is no pass/fail exit code: the evaluation is advisory (design D9).
"""
from __future__ import annotations

import json
import re
import shutil
import sys
import tempfile
from pathlib import Path
from typing import Dict, List, Optional, Sequence

from .. import __version__
from ..bench import replay_adapter as R
from ..layout import grid_from_layout
from . import ADVISORY, LABEL, LABEL_EN, ORIGIN
from . import audit as AU, compare as K, coverage as C, evidence as EV, hotspots as H, inputs as I, loo as L, report as RP
from . import suite as S, sweep as W

EXIT_OK, EXIT_INVALID, EXIT_FAILURE = 0, 2, 3


def _err(msg: str) -> None:
    print(msg, file=sys.stderr)


def _safe(name: str) -> str:
    return re.sub(r"[^A-Za-z0-9_.-]", "-", name)


def _write(path: Path, text: str) -> None:
    path.write_text(text, encoding="utf-8", newline="\n")


def evaluate(a, progress=None) -> List[str]:
    """Runs the evaluation and writes every output file. Returns the written file names (sorted)."""
    out = Path(a.out)
    layout = I.load_layout(a.layout)
    plans = I.load_plans(a.plan or [], a.plan_layout or [], a.plan_id or [])
    warnings: List[str] = []
    plan_warn: Dict[str, List[str]] = {}
    for p in plans:
        plan_warn[p.id] = I.validate_plan(p, layout)
        warnings += [f"{p.id}: {w} (fewer than {I.MIN_BEACONS_WALKING} beacons: coverage only, no walking evaluation)" for w in plan_warn[p.id]]
    try:
        rule = C.load_rule(a.rule, a.rule_profile)
    except ValueError as e:
        raise I.PlanEvalError("E_RULE_UNREADABLE", str(e).split(": ", 1)[-1]) from e
    suite = S.load_suite(a.suite, a.seeds)
    full = not a.no_replay
    grid = grid_from_layout(layout.doc, layout.file)
    model = grid.model
    walkable_cells = int(model.walkable.sum())
    ctx_layout = {"file": layout.file, "sha256": layout.sha256, "gridSize": {"width": layout.width, "height": layout.height},
                  "walkableCells": walkable_cells, "aisleCount": len(model.model["aisles"])}

    binary: Optional[Path] = None
    strategies: List[str] = []
    identity = None
    if full:
        binary = R.discover(a.replay_bin)
        provenance = R.verify(binary, a.replay_provenance)
        known = R.known_strategies(binary)
        strategies = list(a.strategy) if a.strategy else list(suite.strategies) + [s for s in suite.optional_strategies if s in known]
        unknown = [s for s in strategies if s not in known]
        if unknown:
            raise I.PlanEvalError("E_STRATEGY_UNKNOWN", f"unknown strategy {', '.join(unknown)}; the replay binary knows: {', '.join(known)}")
        identity = R.attach_provenance(R.identity(binary), provenance)

    # ---- geometry and coverage (no radio simulation)
    out.mkdir(parents=True, exist_ok=True)
    files: List[str] = []
    cov_plans = []
    model_cov: Dict[str, Dict[str, float]] = {}
    for p in plans:
        beacons_xy = [(b.x, b.y) for b in p.beacons]
        rc = C.rule_coverage(layout.doc, beacons_xy, rule.radius_m, rule.min_beacons_per_cell)
        obstacles = C.Obstacles(grid, beacons_xy)
        mcs = []
        model_cov[p.id] = {}
        for w in suite.worlds:
            res = C.model_coverage(obstacles, C.signal_params(w.params, w.device_offset_db), rule.min_beacons_per_cell)
            model_cov[p.id][w.id] = round(res["share"], 6)
            mcs.append({"world": w.id, "share": round(res["share"], 6)})
            labelled = [(b.minor, b.x, b.y) for b in p.beacons]
            jn, sn = f"model-coverage.{_safe(p.id)}.{w.id}.json", f"model-coverage.{_safe(p.id)}.{w.id}.svg"
            _write(out / jn, json.dumps(C.model_map_doc(p.id, w.id, res, layout.width, layout.height, rule.min_beacons_per_cell, LABEL, LABEL_EN),
                                        sort_keys=True, indent=1) + "\n")
            _write(out / sn, C.model_map_svg(grid, p.id, w.id, res, labelled, rule.min_beacons_per_cell, LABEL))
            files += [jn, sn]
        cov_plans.append({"plan": p.id, "beaconCount": len(p.beacons), "beaconsPer100m2": round(C.beacons_per_100m2(len(p.beacons), walkable_cells), 6),
                          "ruleCoverage": round(rc["ruleCoverage"], 6), "lowCoverageShare": round(rc["lowCoverageShare"], 6),
                          "ruleWalkableCells": rc["walkableCells"], "modelCoverage": mcs,
                          "modelCoverageWorst": min(m["share"] for m in mcs) if mcs else None})

    # ---- walking evaluation, hot spots, robustness
    runs_by_plan: Dict[str, List[dict]] = {p.id: [] for p in plans}
    loo_by_plan: Dict[str, List[dict]] = {p.id: [] for p in plans}
    loo_info: Dict[str, tuple] = {}
    all_main: List[dict] = []
    all_loo: List[dict] = []
    walking = [p for p in plans if len(p.beacons) >= I.MIN_BEACONS_WALKING] if full else []
    sim_ids = {(p.id, b.minor): W.beacon_sim_id(i) for p in plans for i, b in enumerate(p.beacons)}
    work_cleanup = None
    if walking:
        if a.work:
            work = Path(a.work)
            work.mkdir(parents=True, exist_ok=True)
        else:
            work = Path(tempfile.mkdtemp(prefix="plan-eval-"))
            work_cleanup = work
        try:
            (work / "plans").mkdir(exist_ok=True)
            csvs: Dict[str, str] = {}
            for p in walking:
                path = work / "plans" / f"{_safe(p.id)}.csv"
                I.write_normalised_csv(p, path)
                csvs[p.id] = str(path)
            cfg = W.metric_cfg()
            tasks = W.build_tasks(layout.path, csvs, {}, model, suite, strategies, str(binary), str(work), cfg)
            loo_tasks: List[W.RunTask] = []
            if suite.loo.get("enabled", True):
                for p in walking:
                    t, selected, sampled = L.build_tasks(p, csvs[p.id], layout.path, model, suite, strategies, str(binary), str(work), cfg)
                    loo_tasks += t
                    loo_info[p.id] = (selected, len(p.beacons), sampled)
            results = W.run_tasks(tasks + loo_tasks, a.jobs, progress)
            for r in results:
                k = r["key"]
                (loo_by_plan if k.dead is not None else runs_by_plan)[k.plan].append(r)
                (all_loo if k.dead is not None else all_main).append(r)
        finally:
            if work_cleanup:
                shutil.rmtree(work_cleanup, ignore_errors=True)

    hot_docs, results_doc, robust_docs = [], [], []
    hotspot_counts: Dict[str, Dict[str, int]] = {p.id: {} for p in plans}
    loo_sum: Dict[str, Dict[str, dict]] = {p.id: {} for p in plans}
    for p in walking:
        for sid in strategies:
            acc = H.accumulate(runs_by_plan[p.id], sid)
            cells = H.build_grid(acc, model, int(suite.hotspot["minSamples"]))
            doc = H.hotspot_doc(p.id, sid, cells, acc, suite.hotspot)
            jn, sn = f"hotspots.{_safe(p.id)}.{_safe(sid)}.json", f"hotspots.{_safe(p.id)}.{_safe(sid)}.svg"
            _write(out / jn, json.dumps(doc, sort_keys=True, indent=1) + "\n")
            _write(out / sn, H.hotspot_svg(p.id, sid, cells, model, [(b.minor, b.x, b.y) for b in p.beacons], suite.hotspot))
            files += [jn, sn]
            hotspot_counts[p.id][sid] = doc["hotspotCells"]
            hot_docs.append({"plan": p.id, "strategy": sid, "hotspotCells": doc["hotspotCells"], "insufficientCells": doc["insufficientCells"],
                             "minSamples": doc["minSamples"], "hotspotShare": doc["hotspotShare"], "topCells": doc["topCells"],
                             "topAisles": doc["topAisles"], "files": {"json": jn, "svg": sn}})
            if p.id in loo_info:
                selected, total, sampled = loo_info[p.id]
                s = L.summarise(loo_by_plan[p.id], runs_by_plan[p.id], suite, sid, selected, total, sampled)
                loo_sum[p.id][sid] = s
                robust_docs.append({"plan": p.id, **s})

    comp_in = [{"id": p.id, "beaconCount": len(p.beacons), "beaconsPer100m2": next(c["beaconsPer100m2"] for c in cov_plans if c["plan"] == p.id),
                "ruleCoverage": next(c["ruleCoverage"] for c in cov_plans if c["plan"] == p.id), "modelCoverage": model_cov[p.id],
                "walking": p in walking, "runs": runs_by_plan[p.id], "hotspotCells": hotspot_counts[p.id], "loo": loo_sum[p.id]} for p in plans]
    comparison = K.build(comp_in, suite, strategies) if full else {"referencePlan": plans[0].id, "sortKey": K.SORT_KEY, "sortOrder": "not applicable",
                                                                      "rows": [], "note": RP.COVERAGE_ONLY_NOTE}
    for p in walking:
        for sid in strategies:
            summ = W.summarise(runs_by_plan[p.id], suite, sid)
            row = next(r for r in comparison["rows"] if r["plan"] == p.id and r["strategy"] == sid)
            h = summ["headline"]
            results_doc.append({"plan": p.id, "strategy": sid, "perWorld": [{k: (W_r(v) if isinstance(v, float) else v) for k, v in w.items()} for w in summ["perWorld"]],
                                "headline": None if not h else {"world": h["world"], "label": f"worst world: {h['world']}", "aisleCorrect": W_r(h["aisleCorrect"]),
                                                                "ci95": row["aisleCorrectCi95"], "wrongAisle": W_r(h["wrongAisle"]), "failureRate": W_r(h["failureRate"])},
                                "nominal": summ["nominal"]})
    for p in plans:
        if p not in walking and full:
            results_doc.append({"plan": p.id, "strategy": None, "perWorld": [], "headline": None, "nominal": None})

    checks = AU.checks(all_main, all_loo, suite, strategies, sim_ids) if full else [AU.check("labels", True, {"origin": ORIGIN, "label": LABEL})]
    for c in checks:
        if not c["passed"]:
            warnings.append(f"audit check {c['id']} did not pass")
    if any(c["id"] == "blind-input" and not c["passed"] for c in checks):
        raise I.PlanEvalError("E_BLIND_INPUT", "blind-input audit failed: a truth line reached the estimator adapter")

    primary = strategies[0] if strategies else None
    per_plan_ev = {}
    for p in plans:
        cp = next(c for c in cov_plans if c["plan"] == p.id)
        row = next((r for r in comparison["rows"] if r["plan"] == p.id and r["strategy"] == primary), None) if primary else None
        per_plan_ev[p.id] = {"beaconsPer100m2": cp["beaconsPer100m2"], "ruleCoverage": cp["ruleCoverage"], "modelCoverageWorst": cp["modelCoverageWorst"],
                             "aisleCorrectWorstWorld": row["aisleCorrectWorstWorld"] if row else None,
                             "minAisleCorrectLoo": row["minAisleCorrectLoo"] if row else None}
    plans_doc = [{"id": p.id, "file": p.file, "kind": p.kind, "sha256": p.sha256, "beaconCount": len(p.beacons), "warnings": plan_warn[p.id],
                  "positions": [{"minor": b.minor, "x": b.x, "y": b.y, "mount": b.mount} for b in p.beacons],
                  "mountSummary": RP.mount_summary(p.beacons)} for p in plans]
    ctx = {"mode": "full" if full else "coverage-only", "layout": ctx_layout, "plans": plans_doc,
           "coverage": {"rule": {"file": Path(a.rule).name if a.rule else "coverage-rule.json", "profile": rule.profile, "radiusMeters": rule.radius_m,
                                 "minBeaconsPerCell": rule.min_beacons_per_cell, "maxLowCoverageShare": rule.max_low_coverage_share},
                        "perPlan": cov_plans},
           "suite": {"id": suite.id, "sha256": suite.sha256, "scenarios": list(suite.scenarios), "seeds": list(suite.seeds),
                     "worlds": [{"id": w.id, "file": w.file, "sha256": w.sha256, "deviceOffsetDb": w.device_offset_db} for w in suite.worlds]},
           "strategies": [{"id": s, "replayBinaryIdentity": identity} for s in strategies], "results": results_doc, "hotspots": hot_docs,
           "robustness": robust_docs, "comparison": comparison, "audit": checks, "warnings": warnings, "files": [],
           "evidence": EV.build(layout.sha256, plans_doc, suite.sha256, primary, per_plan_ev)}
    csv_text = K.csv_text(comparison) if full else f"# {LABEL}\n# {RP.COVERAGE_ONLY_NOTE}\n"
    _write(out / "plan-comparison.csv", csv_text)
    files += ["plan-comparison.csv", "plan-report.md"]
    ctx["files"] = sorted(files)
    doc = RP.assemble(ctx)
    errs = validate_report(doc)
    if errs:
        raise I.PlanEvalError("E_REPORT_SCHEMA", "the generated report violates its schema: " + "; ".join(f"{p} {m}" for p, m in errs[:5]))
    _write(out / "plan-report.json", RP.dumps(doc))
    _write(out / "plan-report.md", RP.markdown(doc, K.markdown_table(comparison) if full and comparison["rows"] else None))
    return sorted(files + ["plan-report.json"])


def W_r(v):
    return None if v is None else round(float(v), 6) + 0.0


def schema_path() -> Path:
    from . import PLAN_EVAL_ROOT
    return PLAN_EVAL_ROOT / "schema" / "indooro-plan-evaluation-1.schema.json"


def validate_report(doc: dict):
    from .. import scenario as sc
    return sc.validate_schema(doc, json.loads(schema_path().read_text(encoding="utf-8")))


def _cmd(a) -> int:
    done = [0]

    def progress(n, total):
        if a.verbose and (n == total or n % 10 == 0):
            _err(f"plan-eval: {n}/{total} recordings")
    try:
        names = evaluate(a, progress)
    except (I.PlanEvalError, R.ReplayUsageError) as e:
        _err(f"error: {e}")
        return EXIT_INVALID
    except W.SweepFailure as e:
        _err(f"error: E_SWEEP_FAILED: {e}")
        return EXIT_FAILURE
    for n in names:
        print(n)
    return EXIT_OK


def register(sub) -> None:
    p = sub.add_parser("plan-eval", help="evaluate beacon plans by simulation (advisory, simulated)")
    p.add_argument("--layout", required=True, help="layout JSON (1 unit = 1 m)")
    p.add_argument("--plan", action="append", help="beacon plan CSV (planner or Lab export); repeatable, the first plan is the reference")
    p.add_argument("--plan-layout", action="append", help="layout JSON whose beacon elements are the plan; repeatable")
    p.add_argument("--plan-id", action="append", help="plan ids in the order of --plan then --plan-layout (default: file stem)")
    p.add_argument("--suite", default="default", help="default, quick or a suite JSON file")
    p.add_argument("--strategy", action="append", help="strategy id of the replay binary (repeatable; default: the suite's)")
    p.add_argument("--seeds", type=int, help="use only the first N seeds of the suite")
    p.add_argument("--jobs", type=int, default=1)
    p.add_argument("--no-replay", action="store_true", help="geometry, rule coverage and model coverage only; no estimator run")
    p.add_argument("--out", required=True)
    p.add_argument("--rule", help="coverage rule JSON (default: the shared readiness rule)")
    p.add_argument("--rule-profile", default="market")
    p.add_argument("--replay-bin", help="path to indooro-replay (default: $INDOORO_REPLAY_BIN)")
    R.add_option(p)
    p.add_argument("--work", help="work directory (default: a temporary directory)")
    p.add_argument("--verbose", action="store_true")
    p.set_defaults(fn=_cmd)
