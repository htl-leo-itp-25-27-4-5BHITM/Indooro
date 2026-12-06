"""Design suites `optimize/suites/*.json` (design D5, D6): scenarios, worlds, reserved seeds, search parameters.

Design seeds are reserved: 3001 to 3999 and disjoint from the benchmark (EP-09: 1 to 10, 1001 to 1010), the sensitivity
studies (EP-26: 2001 to 2999) and the plan evaluation (EP-17: every seed of its suite files). Every value is provisional.
"""
from __future__ import annotations

import hashlib
import json
from dataclasses import dataclass
from pathlib import Path
from typing import List, Optional, Sequence, Set, Tuple

from .. import scenario as sc
from ..plan_eval import PLAN_EVAL_ROOT
from ..plan_eval.inputs import PlanEvalError
from ..plan_eval.suite import TOUR, World, canonical
from . import E_SEED_OVERLAP, E_SUITE_INVALID, OPTIMIZE_ROOT

SUITE_SCHEMA = "indooro-optimize-suite/1"
DESIGN_SEED_MIN, DESIGN_SEED_MAX = 3001, 3999
SENSITIVITY_RANGE = (2001, 2999)
BENCHMARK_CORPUS = Path(__file__).resolve().parents[2] / "benchmark" / "corpus.json"


@dataclass(frozen=True)
class DesignSuite:
    id: str
    doc: dict
    worlds: Tuple[World, ...]
    scenarios: Tuple[str, ...]
    seeds: Tuple[int, ...]
    strategies: Tuple[str, ...]
    optional_strategies: Tuple[str, ...]
    min_gain_pp: float
    neighbours: int
    strategy_regression_pp: float
    overfit_fraction: float
    max_matrix_cells: int
    max_evals: int
    time_limit_min: float
    held_out_suite: str
    bootstrap: dict
    speed_mps: float
    sha256: str


def other_suites_seeds() -> Set[int]:
    """Seeds of EP-09 (corpus manifest), EP-17 (every suite file) and the EP-26 range."""
    seeds: Set[int] = set(range(SENSITIVITY_RANGE[0], SENSITIVITY_RANGE[1] + 1))

    def collect(obj) -> None:
        if isinstance(obj, dict):
            for k, v in obj.items():
                if k == "seeds" and isinstance(v, list):
                    seeds.update(int(s) for s in v if isinstance(s, int))
                else:
                    collect(v)
        elif isinstance(obj, list):
            for v in obj:
                collect(v)
    files = [BENCHMARK_CORPUS] + sorted((PLAN_EVAL_ROOT / "suites").glob("*.json"))
    for f in files:
        try:
            collect(json.loads(f.read_text(encoding="utf-8")))
        except (OSError, ValueError):
            continue
    return seeds


def check_seeds(seeds: Sequence[int], ref: str = "") -> None:
    bad_range = [s for s in seeds if not DESIGN_SEED_MIN <= s <= DESIGN_SEED_MAX]
    if bad_range:
        raise PlanEvalError(E_SEED_OVERLAP, f"suite {ref}: design seeds must lie in {DESIGN_SEED_MIN} to {DESIGN_SEED_MAX} (found {bad_range[0]}); "
                                           "other seed ranges are reserved for the benchmark, the sensitivity studies and the plan evaluation")
    clash = sorted(set(seeds) & other_suites_seeds())
    if clash:
        raise PlanEvalError(E_SEED_OVERLAP, f"suite {ref}: design seed {clash[0]} is also used by the benchmark, the sensitivity studies or the plan evaluation")


def load_suite(ref: str, seeds_limit: Optional[int] = None) -> DesignSuite:
    """`ref` is `default`, `quick` or a path to a suite JSON file."""
    named = OPTIMIZE_ROOT / "suites" / f"{ref}.json"
    path = named if named.is_file() else Path(ref)
    try:
        doc = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError) as e:
        raise PlanEvalError(E_SUITE_INVALID, f"cannot read suite {ref}: {e}") from e
    if doc.get("schema") != SUITE_SCHEMA:
        raise PlanEvalError(E_SUITE_INVALID, f"suite {ref}: schema must be {SUITE_SCHEMA}")
    for key in ("id", "scenarios", "worlds", "seeds", "strategies", "minGainPp", "neighbours", "strategyRegressionPp", "overfitFraction",
                "maxMatrixCells", "maxEvals", "timeLimitMin", "heldOutSuite", "bootstrap"):
        if key not in doc:
            raise PlanEvalError(E_SUITE_INVALID, f"suite {ref} lacks {key!r}")
    known = set(sc.catalogue_ids()) | {TOUR}
    for s in doc["scenarios"]:
        if s not in known:
            raise PlanEvalError(E_SUITE_INVALID, f"suite {ref}: unknown scenario {s!r}")
    seeds = [int(s) for s in doc["seeds"]]
    if not seeds:
        raise PlanEvalError(E_SUITE_INVALID, f"suite {ref} has no seeds")
    check_seeds(seeds, ref)
    if seeds_limit:
        seeds = seeds[:int(seeds_limit)]
    h = hashlib.sha256(canonical(doc).encode("utf-8"))
    worlds: List[World] = []
    for w in doc["worlds"]:
        wp = (path.resolve().parent / w["file"]).resolve()
        try:
            raw = wp.read_bytes()
            wdoc = json.loads(raw.decode("utf-8"))
        except (OSError, ValueError) as e:
            raise PlanEvalError(E_SUITE_INVALID, f"suite {ref}: cannot read world file {w['file']}: {e}") from e
        h.update(f"\nworld/{w['id']}\n".encode("utf-8"))
        h.update(raw)
        try:
            rel = wp.relative_to(sc.REPO_ROOT).as_posix()
        except ValueError:
            rel = wp.name
        worlds.append(World(w["id"], dict(wdoc["params"]), float(wdoc.get("deviceOffsetDb", 0.0)), rel, hashlib.sha256(raw).hexdigest()))
    return DesignSuite(doc["id"], doc, tuple(worlds), tuple(doc["scenarios"]), tuple(seeds), tuple(doc["strategies"]),
                       tuple(doc.get("optionalStrategies", [])), float(doc["minGainPp"]), int(doc["neighbours"]),
                       float(doc["strategyRegressionPp"]), float(doc["overfitFraction"]), int(doc["maxMatrixCells"]),
                       int(doc["maxEvals"]), float(doc["timeLimitMin"]), str(doc["heldOutSuite"]), dict(doc["bootstrap"]),
                       float(doc.get("speedMps", 1.0)), h.hexdigest())
