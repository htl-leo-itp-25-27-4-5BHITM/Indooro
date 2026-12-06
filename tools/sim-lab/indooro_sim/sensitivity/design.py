"""Run expansion and budget (design D4).

A *condition* assigns a level to every factor of the study; a *point* is a condition on one (layout, scenario, seed).
One recording is generated per point and shared by every strategy. One-at-a-time: the base condition is generated once and
belongs to every factor; each factor then contributes its other levels. Grid: the full product of two factors.
"""
from __future__ import annotations

import itertools
from dataclasses import dataclass
from typing import List, Tuple

from .study import Study


class BudgetError(ValueError):
    """More recordings than `--max-runs` allows (exit 2)."""


@dataclass(frozen=True)
class Condition:
    values: Tuple[Tuple[str, float], ...]       # (factor id, level) for every factor of the study, in study order
    varied: Tuple[str, ...]                     # factors whose level differs from the base level; () is the base point

    @property
    def key(self) -> str:
        return "|".join(f"{fid}={_num(v)}" for fid, v in self.values)

    def label(self) -> str:
        if not self.varied:
            return "base point " + ", ".join(f"{fid}={_num(v)}" for fid, v in self.values)
        return ", ".join(f"{fid}={_num(v)}" for fid, v in self.values if fid in self.varied)

    def level(self, fid: str) -> float:
        return dict(self.values)[fid]


@dataclass(frozen=True)
class Point:
    condition: Condition
    layout: str
    scenario: str
    seed: int

    def label(self) -> str:
        return f"{self.condition.label()}, layout {self.layout}, scenario {self.scenario}, seed {self.seed}"


def _num(v: float) -> str:
    return f"{v:g}"


def make_condition(study: Study, levels: dict) -> Condition:
    values = tuple((f.id, levels.get(f.id, f.base_level)) for f in study.factors)
    varied = tuple(sorted(fid for fid, v in values if v != study.factor(fid).base_level))
    return Condition(values, varied)


def conditions(study: Study) -> List[Condition]:
    """Deterministic list, base point first, then by (varied factor ids, levels)."""
    out = {}
    base = make_condition(study, {})
    out[base.key] = base
    if study.design_kind == "oat":
        for f in study.factors:
            for level in f.levels:
                if level != f.base_level:
                    c = make_condition(study, {f.id: level})
                    out[c.key] = c
    else:
        a, b = (study.factor(g) for g in study.grid_factors)
        for la, lb in itertools.product(a.levels, b.levels):
            c = make_condition(study, {a.id: la, b.id: lb})
            out[c.key] = c
    return sorted(out.values(), key=lambda c: (bool(c.varied), c.varied, [v for _, v in c.values]))


def expand(study: Study) -> List[Point]:
    return [Point(c, l, s, seed) for c in conditions(study) for l in sorted(study.layouts) for s in sorted(study.scenarios)
            for seed in sorted(study.seeds)]


def count(study: Study) -> int:
    return len(conditions(study)) * len(study.layouts) * len(study.scenarios) * len(study.seeds)


def check_budget(n: int, max_runs: int) -> None:
    if n > max_runs:
        raise BudgetError(f"the study expands to {n} recordings, the limit is {max_runs} (--max-runs); "
                          "reduce levels, seeds, layouts or scenarios, or raise the limit on purpose")
