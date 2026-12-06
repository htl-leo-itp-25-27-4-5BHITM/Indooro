"""Evidence envelope for the readiness stage `COVERAGE_PLANNED` (design D10; interface only).

There is deliberately no pass/fail field: the stage rule belongs to `add-staged-store-readiness` (AD-11). A consumer detects
stale evidence by comparing `layoutSha256` and `planSha256` with the current layout and plan.
"""
from __future__ import annotations

from typing import Dict, Optional, Sequence

from .. import __version__
from . import ADVISORY, LABEL, ORIGIN

GENERATOR = "indooro-sim-lab"
FORBIDDEN_FIELDS = ("passed", "ok", "verdict")


def build(layout_sha256: str, plans: Sequence[dict], suite_sha256: str, primary_strategy: Optional[str],
          per_plan: Dict[str, dict]) -> dict:
    """`per_plan[id]` carries the five scalars (None when a value does not exist, e.g. in coverage-only mode)."""
    keys = ("beaconsPer100m2", "ruleCoverage", "modelCoverageWorst", "aisleCorrectWorstWorld", "minAisleCorrectLoo")
    return {"kind": "coverage-planned", "origin": ORIGIN, "label": LABEL, "advisory": ADVISORY,
            "layoutSha256": layout_sha256,
            "planSha256": {p["id"]: p["sha256"] for p in sorted(plans, key=lambda p: p["id"])},
            "generator": {"name": GENERATOR, "version": __version__}, "suiteSha256": suite_sha256,
            "summary": {"strategy": primary_strategy,
                        "perPlan": {pid: {k: per_plan[pid].get(k) for k in keys} for pid in sorted(per_plan)}}}


def is_stale(envelope: dict, layout_sha256: str, plan_id: str, plan_sha256: str) -> bool:
    """True when the current layout or plan differs from what the evidence was written for."""
    return envelope.get("layoutSha256") != layout_sha256 or envelope.get("planSha256", {}).get(plan_id) != plan_sha256
