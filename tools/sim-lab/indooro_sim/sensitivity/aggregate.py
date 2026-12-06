"""Aggregation and uncertainty of a sensitivity study (design D6, D7).

Replication unit: the seed. For one metric and one condition, the value of a seed is the equal-weight mean over the
(layout, scenario) cells; the level statistic is the mean, standard deviation, minimum and maximum of these seed values
with a 95 percent percentile bootstrap interval over seeds (generator seeded by the study's `bootstrapSeed`, so equal
inputs give equal bytes). The paired difference of a level to the base level is taken per (layout, scenario, seed) and
averaged per seed; for `beaconSpacingM` (beacon ids shift with the plan, no common random numbers) both sides are
resampled independently. `result.json` carries no wall-clock data.
"""
from __future__ import annotations

import math
from typing import Dict, List, Optional, Sequence, Tuple

import numpy as np

from .. import __version__
from ..bench import audit as A, stats as S
from . import KIND, LABEL, ORIGIN, RESULT_SCHEMA, SINGLE_LAYOUT
from . import design as D, factors as F
from .study import Study

RESAMPLES = 2000
EXPLORATORY_BELOW = 10
AISLE = ("aisleCorrect", "wrongAisle", "aisleUndecided", "aisleFailed")
POSITIONING = AISLE + ("failureRate", "p90", "jumpRate", "timeToFirstFix", "noFix")
RADIO = ("heardMedian", "heard3Share", "heardZeroShare")
PRIMARY = ("aisleCorrect", "wrongAisle", "failureRate", "p90", "jumpRate")


def _r(x: Optional[float]) -> Optional[float]:
    return None if x is None else round(float(x), 6) + 0.0


def classify(level_means: Sequence[Optional[float]], base_interval: Sequence[Optional[float]]) -> str:
    """`flat` when every level mean lies inside the base interval, else `increasing`, `decreasing` or `non-monotone`
    (reported as measured, never smoothed). `level_means` are ordered by level."""
    vals = [m for m in level_means if m is not None]
    if len(vals) < 2:
        return "flat"
    lo, hi = base_interval
    if lo is not None and hi is not None and all(lo - 1e-12 <= v <= hi + 1e-12 for v in vals):
        return "flat"
    diffs = [b - a for a, b in zip(vals, vals[1:])]
    if all(d >= -1e-12 for d in diffs):
        return "increasing"
    if all(d <= 1e-12 for d in diffs):
        return "decreasing"
    return "non-monotone"


def _boot(values: np.ndarray, rng: np.random.Generator, B: int) -> np.ndarray:
    return values[rng.integers(0, len(values), size=(B, len(values)))].mean(axis=1)


def _stat(per_seed: Sequence[float], seed: int, key: str, B: int) -> Optional[dict]:
    v = np.asarray([x for x in per_seed if x is not None], dtype=float)
    if len(v) == 0:
        return None
    boot = _boot(v, S.rng_for(seed, key), B)
    return {"mean": _r(v.mean()), "sd": _r(np.std(v, ddof=1)) if len(v) > 1 else 0.0, "min": _r(v.min()), "max": _r(v.max()),
            "n": int(len(v)), "ci95": [_r(np.percentile(boot, 2.5)), _r(np.percentile(boot, 97.5))]}


class _Index:
    """Run values by condition key: {(source, metric): {(layout, scenario, seed): value}}."""

    def __init__(self, results: Sequence[dict]):
        self.cells: Dict[str, Dict[Tuple[str, str], Dict[Tuple[str, str, int], float]]] = {}
        self.layout_info: Dict[str, Dict[str, List[dict]]] = {}
        for r in results:
            p = r["point"]
            ck = p.condition.key
            run = (p.layout, p.scenario, p.seed)
            c = self.cells.setdefault(ck, {})
            for m in RADIO:
                if r["radio"].get(m) is not None:
                    c.setdefault(("radio", m), {})[run] = float(r["radio"][m])
            for sid, mets in r["strategies"].items():
                for m, v in mets.items():
                    if v is not None:
                        c.setdefault((sid, m), {})[run] = float(v)
            self.layout_info.setdefault(ck, {}).setdefault(p.layout, []).append(r["layoutInfo"])

    def per_seed(self, ck: str, source: str, metric: str) -> Dict[int, float]:
        """Seed -> mean over the (layout, scenario) cells that have a value (equal weight per cell)."""
        runs = self.cells.get(ck, {}).get((source, metric), {})
        by_seed: Dict[int, List[float]] = {}
        for (_l, _s, seed), v in runs.items():
            by_seed.setdefault(seed, []).append(v)
        return {s: float(np.mean(v)) for s, v in sorted(by_seed.items())}

    def paired_per_seed(self, ck: str, base: str, source: str, metric: str) -> Dict[int, float]:
        a = self.cells.get(ck, {}).get((source, metric), {})
        b = self.cells.get(base, {}).get((source, metric), {})
        by_seed: Dict[int, List[float]] = {}
        for run in sorted(set(a) & set(b)):
            by_seed.setdefault(run[2], []).append(a[run] - b[run])
        return {s: float(np.mean(v)) for s, v in sorted(by_seed.items())}

    def beacons(self, ck: str) -> Dict[str, dict]:
        out = {}
        for layout, infos in sorted(self.layout_info.get(ck, {}).items()):
            first = infos[0]
            out[layout] = {"count": first["beaconCount"], "per100m2": _r(first["beaconsPer100m2"])}
        return out


def _sources(strategies: Sequence[str]) -> List[Tuple[str, Tuple[str, ...]]]:
    return [("radio", RADIO)] + [(s, POSITIONING) for s in strategies]


def _point(study: Study, idx: _Index, cond: D.Condition, base: D.Condition, strategies: Sequence[str], independent: bool,
           B: int, tag: str) -> dict:
    ck, bk = cond.key, base.key
    is_base = ck == bk
    seed = study.bootstrap_seed
    metrics: Dict[str, dict] = {}
    radio: Dict[str, dict] = {}
    paired: Optional[Dict[str, dict]] = None if is_base else {}
    for source, names in _sources(strategies):
        target = radio if source == "radio" else metrics.setdefault(source, {})
        pt = None if is_base else paired.setdefault(source, {})
        for m in names:
            vals = idx.per_seed(ck, source, m)
            st = _stat(list(vals.values()), seed, f"{study.id}|{tag}|{ck}|{source}|{m}", B)
            if st is not None:
                target[m] = st
            if pt is not None:
                if independent:
                    bvals = idx.per_seed(bk, source, m)
                    if vals and bvals:
                        rng = S.rng_for(seed, f"{study.id}|{tag}|{ck}|vs|{bk}|{source}|{m}")
                        a, b = np.asarray(list(vals.values())), np.asarray(list(bvals.values()))
                        boot = _boot(a, rng, B) - _boot(b, rng, B)
                        pt[m] = {"mean": _r(a.mean() - b.mean()), "ci95": [_r(np.percentile(boot, 2.5)), _r(np.percentile(boot, 97.5))]}
                else:
                    d = idx.paired_per_seed(ck, bk, source, m)
                    if d:
                        v = np.asarray(list(d.values()))
                        boot = _boot(v, S.rng_for(seed, f"{study.id}|{tag}|{ck}|pair|{source}|{m}"), B)
                        pt[m] = {"mean": _r(v.mean()), "ci95": [_r(np.percentile(boot, 2.5)), _r(np.percentile(boot, 97.5))]}
        if pt is not None and not pt:
            paired.pop(source)
    beacons = idx.beacons(ck)
    per100 = [b["per100m2"] for b in beacons.values() if b["per100m2"] is not None]
    return {"isBase": is_base, "exploratory": len(study.seeds) < EXPLORATORY_BELOW,
            "beacons": beacons, "beaconsPer100m2": _r(float(np.mean(per100))) if per100 else None,
            "metrics": metrics, "radio": radio, "pairedToBase": paired,
            **({"pairedBootstrap": "independent"} if independent and not is_base else {})}


def _effects(points: List[dict], strategies: Sequence[str]) -> Dict[str, dict]:
    out: Dict[str, dict] = {}
    base = next(p for p in points if p["isBase"])
    for source, names in [("radio", RADIO)] + [(s, PRIMARY) for s in strategies]:
        eff: Dict[str, dict] = {}
        for m in names:
            def get(p):
                d = p["radio"] if source == "radio" else p["metrics"].get(source, {})
                return d.get(m)
            means = [(get(p) or {}).get("mean") for p in points]
            if any(x is None for x in means):
                continue
            b = get(base)
            eff[m] = {"levelMeans": means, "rangeEffect": _r(max(means) - min(means)),
                      "monotone": classify(means, b["ci95"] if b else [None, None])}
        out[source] = eff
    return out


def _holds(v: float, op: str, ref: float) -> bool:
    return {">=": v >= ref, "<=": v <= ref, ">": v > ref, "<": v < ref}[op]


def _thresholds(study: Study, f_id: str, levels: Sequence[float], points: List[dict], strategies: Sequence[str]) -> List[dict]:
    out = []
    for t in study.thresholds:
        for source in ["radio"] + list(strategies):
            means = []
            for p in points:
                d = p["radio"] if source == "radio" else p["metrics"].get(source, {})
                means.append((d.get(t["metric"]) or {}).get("mean"))
            if all(m is None for m in means):
                continue
            first = next((lv for lv, m in zip(levels, means) if m is not None and not _holds(m, t["op"], t["value"])), None)
            base = next(m for p, m in zip(points, means) if p["isBase"])
            out.append({"metric": t["metric"], "op": t["op"], "value": t["value"], "source": source,
                        "holdsAtBase": None if base is None else _holds(base, t["op"], t["value"]), "firstFailingLevel": first})
    return out


def _default_notes(study: Study, spec, strategies: Sequence[str], world: dict) -> List[dict]:
    defaults = A.load_defaults()["strategies"]
    notes = []
    for s in strategies:
        dflt = defaults.get(s, {}).get("defaults", {})
        for level in spec.levels:
            eff = spec.factor.effective_value(world, level)
            if eff and eff[0] in dflt and abs(float(dflt[eff[0]]) - eff[1]) < 1e-9:
                notes.append({"strategy": s, "level": level, "parameter": eff[0], "value": eff[1]})
    return notes


def assemble(study: Study, results: Sequence[dict], strategies: Sequence[str], binary_identity: Optional[dict],
             resamples: int = RESAMPLES, estimator_defaults: bool = True) -> dict:
    """Deterministic `indooro-sensitivity-result/1` document from the per-point results."""
    B = int(resamples)
    strategies = tuple(strategies)
    idx = _Index(results)
    world = study.world_params()
    conds = {c.key: c for c in D.conditions(study)}
    base = next(c for c in conds.values() if not c.varied)
    warnings: List[str] = []
    factors_doc = []
    for spec in study.factors:
        f = spec.factor
        independent = spec.id == "beaconSpacingM"
        points, levels = [], sorted(spec.levels)
        for level in levels:
            other = {g.id: g.base_level for g in study.factors if g.id != spec.id}
            cond = conds[D.make_condition(study, {**other, spec.id: level}).key]
            p = _point(study, idx, cond, base, strategies, independent, B, spec.id)
            points.append({"level": level, **p})
        doc = {"id": spec.id, "unit": f.unit, "kind": f.kind, "base": spec.base_level, "levels": levels, "variant": spec.variant,
               "evidenceClass": f.evidence_class(), "registryRef": f.registry_ref, "assumptionNote": f.assumption_note,
               "validRange": list(f.valid_range), "commonRandomNumbers": not independent, "points": points,
               "effects": _effects(points, strategies), "thresholdCrossings": _thresholds(study, spec.id, levels, points, strategies),
               "estimatorDefaultNotes": _default_notes(study, spec, strategies, world) if estimator_defaults else []}
        factors_doc.append(doc)
        if independent:
            warnings.append(f"{spec.id}: beacon ids shift with the plan, so levels are not common random numbers; "
                            "differences to the base level use independent bootstrap resampling")
    ranking = []
    for basis in ["radio"] + list(strategies):
        rows = []
        for fd in factors_doc:
            eff = fd["effects"].get(basis, {})
            rows.append({"factor": fd["id"], "unit": fd["unit"], "range": [fd["levels"][0], fd["levels"][-1]], "base": fd["base"],
                         "rangeEffect": {m: v["rangeEffect"] for m, v in eff.items()},
                         "monotone": {m: v["monotone"] for m, v in eff.items()}})
        if basis == "radio":
            key = lambda r: (-(r["rangeEffect"].get("heard3Share") or 0.0), r["factor"])
            metrics = ["heard3Share"]
        else:
            key = lambda r: (-(r["rangeEffect"].get("wrongAisle") or 0.0), -(r["rangeEffect"].get("aisleCorrect") or 0.0), r["factor"])
            metrics = ["wrongAisle", "aisleCorrect"]
        ranking.append({"basis": basis, "orderedBy": metrics, "rows": sorted(rows, key=key)})
    grid = []
    if study.design_kind == "grid":
        a, b = study.grid_factors
        for c in sorted((c for c in conds.values()), key=lambda c: (c.level(a), c.level(b))):
            p = _point(study, idx, c, base, strategies, a == "beaconSpacingM" or b == "beaconSpacingM", B, "grid")
            grid.append({"levels": {a: c.level(a), b: c.level(b)}, **p})
    if len(study.layouts) == 1:
        warnings.append("SENSITIVITY STUDY ONLY: " + SINGLE_LAYOUT)
    if len(study.seeds) < EXPLORATORY_BELOW:
        warnings.append(f"every level has {len(study.seeds)} seeds (fewer than {EXPLORATORY_BELOW}): all cells are exploratory")
    if "txPowerShiftDb" in {f.id for f in study.factors}:
        warnings.append("txPowerShiftDb assumes 1 dB of RSSI at 1 m per dB of transmit power; a real beacon can differ")
    if "advIntervalS" in {f.id for f in study.factors}:
        warnings.append("advIntervalS acts through averaging and freshness only; packet collisions are not modelled")
    return {"schema": RESULT_SCHEMA, "origin": ORIGIN, "label": LABEL, "kind": KIND,
            "study": {"id": study.id, "sha256": study.sha256, "description": study.description},
            "corpus": {"version": "indooro-sensitivity-study/1", "sha256": study.corpus_hash()},
            "simlab": {"version": __version__}, "replay": binary_identity,
            "layoutCount": len(study.layouts), "layouts": list(study.layouts), "scenarios": list(study.scenarios),
            "world": study.world, "seeds": list(study.seeds), "strategies": list(strategies),
            "design": {"kind": study.design_kind, "factors": list(study.grid_factors)},
            "bootstrap": {"seed": study.bootstrap_seed, "resamples": B},
            "recordings": len(results), "baseCondition": base.key,
            "blindInput": {"truthLinesPassed": sum(r["truthLinesPassed"] for r in results),
                           "truthLinesRemoved": sum(r["truthLinesRemoved"] for r in results)},
            "factors": factors_doc, "ranking": ranking, "grid": grid, "warnings": warnings}
