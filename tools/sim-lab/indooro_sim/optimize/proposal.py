"""`plan-proposal.json` (`indooro-plan-proposal/1`) and `beacons-proposal.csv` (design D8). Deterministic: sorted keys, fixed number
formats, no wall-clock time, no absolute paths. There is no pass/fail, no recommendation and no evidence envelope."""
from __future__ import annotations

import csv
import io
import json
from typing import Dict, List, Optional, Sequence

from .. import __version__
from ..plan_eval import report as PR
from . import ADVISORY, LABEL, LABEL_EN, NO_ESTIMATOR_NOTE, NO_PURCHASE_DECISION, NOTE_PREFIX, ORIGIN, PROPOSAL, SCHEMA

PLANNER_HEADER = ("minor", "x_m", "y_m", "mount", "notes")

# EP-17 fixed list and limits are imported, not copied
REMAINING_FIELD_CHECKS = list(PR.REMAINING_FIELD_CHECKS)
LIMITS = list(PR.LIMITS) + [
    "The search finds a local optimum from two start plans; a different start or a global method can give other positions.",
    "The surrogate used for the start plans is a model heuristic; it does not predict aisle correctness.",
    "The simulator and the estimators share assumptions (path-loss model family): a gain found on simulated runs may not exist in the store.",
    "Only candidate positions admitted by the planner's rules are used; mounting height, power and shelf material are not modelled.",
]


def dumps(doc: dict) -> str:
    return json.dumps(doc, sort_keys=True, indent=1, ensure_ascii=False) + "\n"


def assemble(ctx, results: Sequence, audit_checks: List[dict], files: Sequence[str], mode_full: bool, strategies: Sequence[str]) -> dict:
    inp = ctx.inputs
    layout = inp.layout
    walkable = int(ctx.model.walkable.sum())
    held = None
    if mode_full and ctx.held_out_suite is not None:
        hs = ctx.held_out_suite
        held = {"id": hs.id, "sha256": hs.sha256, "scenarios": list(hs.scenarios), "seeds": list(hs.seeds),
                "worlds": [{"id": w.id, "file": w.file, "sha256": w.sha256, "deviceOffsetDb": w.device_offset_db} for w in hs.worlds]}
    suite = ctx.suite
    doc = {
        "schema": SCHEMA, "origin": ORIGIN, "label": LABEL, "labelEn": LABEL_EN, "advisory": ADVISORY, "proposal": PROPOSAL,
        "mode": "full" if mode_full else "model-only",
        "layout": {"file": layout.file, "sha256": layout.sha256, "gridSize": {"width": layout.width, "height": layout.height},
                   "walkableCells": walkable},
        "candidates": {"source": ctx.cands.source, "count": len(ctx.cands), "sha256": ctx.cands.sha256,
                       "thinned": any(r.doc["surrogate"]["thinned"] for r in results)},
        "baseline": {"source": inp.baseline_source, "file": ctx.baseline.file, "sha256": ctx.baseline.sha256,
                     "beaconCount": len(ctx.baseline.beacons)},
        "fixed": [{"minor": b.minor, "x_m": b.x, "y_m": b.y, "mount": b.mount} for b in inp.fixed_beacons],
        "suite": {"id": suite.id, "sha256": suite.sha256, "scenarios": list(suite.scenarios), "seeds": list(suite.seeds),
                  "worlds": [{"id": w.id, "file": w.file, "sha256": w.sha256, "deviceOffsetDb": w.device_offset_db} for w in suite.worlds],
                  "minGainPp": suite.min_gain_pp, "neighbours": suite.neighbours, "overfitFraction": suite.overfit_fraction,
                  "strategyRegressionPp": suite.strategy_regression_pp, "heldOut": held},
        "simlab": __version__,
        "strategies": list(strategies),
        "budgets": [r.doc for r in results],
        "audit": {"checks": audit_checks},
        "remainingFieldChecks": list(REMAINING_FIELD_CHECKS), "limits": list(LIMITS),
        "noPurchaseDecision": NO_PURCHASE_DECISION,
        "warnings": sorted({w for r in results for w in r.doc["warnings"]}),
        "files": sorted(files),
    }
    if not mode_full:
        doc["modeNote"] = NO_ESTIMATOR_NOTE
    return doc


def proposal_csv(positions: Sequence[dict]) -> str:
    """Planner header; fixed beacons first with their minors, then the proposal; every row's notes start with the label prefix."""
    out = io.StringIO()
    w = csv.writer(out, lineterminator="\n")
    w.writerow(PLANNER_HEADER)
    for p in positions:
        extra = "bestehend (fest)" if p["fixed"] else f"Kandidat {p['candidateId']}"
        w.writerow([p["minor"], f"{p['x_m']:.2f}", f"{p['y_m']:.2f}", p["mount"], f"{NOTE_PREFIX}; {extra}"])
    return out.getvalue()
