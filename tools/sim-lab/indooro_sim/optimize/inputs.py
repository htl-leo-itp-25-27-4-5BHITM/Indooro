"""Inputs and validation (design D2): budgets, fixed beacons, baseline plan, hashes. Files are read, never written.

The plan parser is the EP-17 one (`plan_eval.inputs`), so there is exactly one parser for planner and Lab CSV files.
"""
from __future__ import annotations

from dataclasses import dataclass, field
from typing import List, Optional, Sequence

from ..plan_eval import inputs as PI
from ..plan_eval.inputs import Layout, Plan, PlanBeacon, PlanEvalError
from . import E_BUDGET_BELOW_FIXED, E_BUDGET_INVALID, MAX_BUDGET, MIN_BUDGET_WALKING

__all__ = ["Layout", "Plan", "PlanBeacon", "PlanEvalError", "Inputs", "parse_budgets", "load_inputs", "check_plan_in_layout"]


@dataclass
class Inputs:
    layout: Layout
    budgets: List[int]
    fixed: Optional[Plan]
    baseline: Optional[Plan]               # None until the planner baseline is attached (default baseline)
    baseline_source: str                   # "file" | "planner"
    warnings: List[str] = field(default_factory=list)

    @property
    def fixed_beacons(self) -> Sequence[PlanBeacon]:
        return self.fixed.beacons if self.fixed else ()


def parse_budgets(values: Sequence) -> List[int]:
    """Positive integers, at most MAX_BUDGET, sorted ascending without duplicates."""
    if not values:
        raise PlanEvalError(E_BUDGET_INVALID, "give at least one --budget")
    out = set()
    for v in values:
        try:
            n = int(str(v).strip())
        except ValueError as e:
            raise PlanEvalError(E_BUDGET_INVALID, f"budget {v!r} is not an integer") from e
        if str(n) != str(v).strip().lstrip("+") or n < 1 or n > MAX_BUDGET:
            raise PlanEvalError(E_BUDGET_INVALID, f"budget {v!r} must be an integer from 1 to {MAX_BUDGET}")
        out.add(n)
    return sorted(out)


def check_plan_in_layout(plan: Plan, layout: Layout) -> None:
    """Position outside `gridSize` is `E_PLAN_OUTSIDE_LAYOUT` (exit 2); duplicate minors are rejected as in EP-17."""
    PI.validate_plan(plan, layout)


def load_inputs(layout_path, budgets: Sequence, fixed_path=None, baseline_path=None) -> Inputs:
    layout = PI.load_layout(layout_path)
    sizes = parse_budgets(budgets)
    fixed = PI.load_plan(fixed_path, "fixed") if fixed_path else None
    if fixed is not None:
        check_plan_in_layout(fixed, layout)
        low = [n for n in sizes if n < len(fixed.beacons)]
        if low:
            raise PlanEvalError(E_BUDGET_BELOW_FIXED,
                                f"budget {low[0]} is below the {len(fixed.beacons)} fixed beacons (the budget counts fixed beacons)")
    baseline = None
    if baseline_path:
        baseline = PI.load_plan(baseline_path, "baseline")
        check_plan_in_layout(baseline, layout)
    warnings = [f"W_TOO_FEW_BEACONS: budget {n} is below {MIN_BUDGET_WALKING}; model coverage only for this budget"
                for n in sizes if n < MIN_BUDGET_WALKING]
    return Inputs(layout, sizes, fixed, baseline, "file" if baseline else "planner", warnings)
