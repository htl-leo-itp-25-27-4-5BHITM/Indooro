"""Plan comparison: table, paired differences to the reference plan, no verdict (design D7).

The first plan is the reference. Rows are sorted by the named key; the text never ranks plans as recommended or best.
"""
from __future__ import annotations

import csv
import io
from typing import Dict, List, Optional, Sequence

import numpy as np

from . import LABEL, ORIGIN
from . import sweep as W
from .suite import Suite

SORT_KEY = "aisleCorrectWorstWorld"
NOT_DISTINGUISHABLE = "not distinguishable"
COLUMNS = ("plan", "strategy", "reference", "beaconCount", "beaconsPer100m2", "ruleCoverage", "modelCoverageNominal",
           "modelCoveragePessimistic", "aisleCorrectWorstWorld", "aisleCorrectCiLow", "aisleCorrectCiHigh", "worstWorld",
           "aisleCorrectNominal", "wrongAisleWorstWorld", "hotspotCells", "minAisleCorrectLoo", "criticalBeacons",
           "differenceToReference", "differenceCiLow", "differenceCiHigh", "differenceNote")


def _model_cov(per_world: Dict[str, float], world: str) -> Optional[float]:
    return per_world.get(world)


def _paired_note(ci: Sequence[Optional[float]]) -> str:
    lo, hi = ci
    if lo is None or hi is None:
        return "no comparison possible"
    if lo <= 0.0 <= hi:
        return NOT_DISTINGUISHABLE
    return "above reference" if lo > 0 else "below reference"


def build(plans: Sequence[dict], suite: Suite, strategies: Sequence[str]) -> dict:
    """`plans`: [{id, beaconCount, beaconsPer100m2, ruleCoverage, modelCoverage {world: share}, walking (bool), runs [..],
    hotspotCells {strategy: int}, loo {strategy: summary}}] in the order given on the command line."""
    seed, resamples = int(suite.bootstrap["seed"]), int(suite.bootstrap["resamples"])
    rows: List[dict] = []
    ref = plans[0]
    for sid in strategies:
        mats = {}
        for p in plans:
            if p["walking"]:
                mats[p["id"]], _cols = W.run_matrix(p["runs"], suite, sid)
        ref_boot = None
        boots: Dict[str, np.ndarray] = {}
        if mats:
            ids = list(mats)
            same = len({m.shape for m in mats.values()}) == 1
            if same:
                samples = W.bootstrap_headline([mats[i] for i in ids], seed, f"plan-eval|{sid}", resamples)
                boots = dict(zip(ids, samples))
        for p in plans:
            row = {"plan": p["id"], "strategy": sid, "reference": p is ref, "beaconCount": p["beaconCount"],
                   "beaconsPer100m2": round(p["beaconsPer100m2"], 6), "ruleCoverage": round(p["ruleCoverage"], 6),
                   "modelCoverageNominal": _model_cov(p["modelCoverage"], "nominal"),
                   "modelCoveragePessimistic": _model_cov(p["modelCoverage"], "pessimistic"),
                   "aisleCorrectWorstWorld": None, "aisleCorrectCi95": [None, None], "worstWorld": None, "aisleCorrectNominal": None,
                   "wrongAisleWorstWorld": None, "hotspotCells": None, "minAisleCorrectLoo": None, "criticalBeacons": None,
                   "differenceToReference": None, "differenceCi95": [None, None], "differenceNote": ""}
            if p["walking"]:
                summ = W.summarise(p["runs"], suite, sid)
                h = summ["headline"]
                if h:
                    row.update({"aisleCorrectWorstWorld": round(h["aisleCorrect"], 6), "worstWorld": h["world"],
                                "wrongAisleWorstWorld": round(h["wrongAisle"], 6) if h["wrongAisle"] is not None else None})
                if summ["nominal"]:
                    row["aisleCorrectNominal"] = summ["nominal"]["aisleCorrect"]
                if p["id"] in boots:
                    row["aisleCorrectCi95"] = W.interval(boots[p["id"]])
                row["hotspotCells"] = p["hotspotCells"].get(sid)
                loo = p["loo"].get(sid)
                if loo:
                    row["minAisleCorrectLoo"] = loo["minAisleCorrect"]
                    row["criticalBeacons"] = len(loo["criticalBeacons"])
                if p is not ref and ref["walking"] and p["id"] in boots and ref["id"] in boots:
                    diff = boots[p["id"]] - boots[ref["id"]]
                    own = row["aisleCorrectWorstWorld"]
                    refrow_val = next((r["aisleCorrectWorstWorld"] for r in rows if r["plan"] == ref["id"] and r["strategy"] == sid), None)
                    row["differenceToReference"] = round(own - refrow_val, 6) if own is not None and refrow_val is not None else None
                    row["differenceCi95"] = W.interval(diff)
                    row["differenceNote"] = _paired_note(row["differenceCi95"])
            rows.append(row)
    ordered = sorted(rows, key=lambda r: (r["strategy"], -(r[SORT_KEY] if r[SORT_KEY] is not None else -1.0), [p["id"] for p in plans].index(r["plan"])))
    return {"referencePlan": ref["id"], "sortKey": SORT_KEY, "sortOrder": "descending, per strategy", "rows": ordered,
            "note": "The reference is the first plan given. The table is sorted by the named key; it is not a ranking verdict. "
                    f"A difference whose 95 percent interval contains 0 is marked '{NOT_DISTINGUISHABLE}'."}


def _f(v, digits: int = 4) -> str:
    return "" if v is None else (str(v) if isinstance(v, (bool, str)) else (str(v) if isinstance(v, int) else f"{v:.{digits}f}"))


def csv_text(comparison: dict) -> str:
    out = io.StringIO()
    out.write(f"# {LABEL}\n# origin={ORIGIN}; advisory=true; sort key {comparison['sortKey']}; reference plan {comparison['referencePlan']}\n")
    w = csv.writer(out, lineterminator="\n")
    w.writerow(COLUMNS)
    for r in comparison["rows"]:
        w.writerow([r["plan"], r["strategy"], "yes" if r["reference"] else "", r["beaconCount"], _f(r["beaconsPer100m2"], 3),
                    _f(r["ruleCoverage"]), _f(r["modelCoverageNominal"]), _f(r["modelCoveragePessimistic"]),
                    _f(r["aisleCorrectWorstWorld"]), _f(r["aisleCorrectCi95"][0]), _f(r["aisleCorrectCi95"][1]), r["worstWorld"] or "",
                    _f(r["aisleCorrectNominal"]), _f(r["wrongAisleWorstWorld"]), _f(r["hotspotCells"]), _f(r["minAisleCorrectLoo"]),
                    _f(r["criticalBeacons"]), _f(r["differenceToReference"]), _f(r["differenceCi95"][0]), _f(r["differenceCi95"][1]),
                    r["differenceNote"]])
    return out.getvalue()


def _pct(v) -> str:
    return "n/a" if v is None else f"{v * 100:.1f} %"


def markdown_table(comparison: dict) -> str:
    head = ("| plan | strategy | beacons | per 100 m2 | rule coverage | model cov. nominal | model cov. pessimistic | "
            "aisle-correct, worst world (95 % interval) | worst world | nominal | wrong-aisle, worst world | hot-spot cells | "
            "min aisle-correct (leave-one-out) | critical beacons | difference to reference (95 % interval) |\n"
            "|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|")
    lines = [head]
    for r in comparison["rows"]:
        ci = r["aisleCorrectCi95"]
        headline = "n/a" if r["aisleCorrectWorstWorld"] is None else f"{_pct(r['aisleCorrectWorstWorld'])} [{_pct(ci[0])}, {_pct(ci[1])}]"
        if r["reference"]:
            diff = "reference"
        elif r["differenceToReference"] is None:
            diff = "n/a"
        else:
            d = r["differenceCi95"]
            diff = f"{r['differenceToReference'] * 100:+.1f} pp [{d[0] * 100:+.1f}, {d[1] * 100:+.1f}] ({r['differenceNote']})"
        lines.append(f"| {r['plan']} | {r['strategy']} | {r['beaconCount']} | {r['beaconsPer100m2']:.2f} | {_pct(r['ruleCoverage'])} | "
                     f"{_pct(r['modelCoverageNominal'])} | {_pct(r['modelCoveragePessimistic'])} | {headline} | {r['worstWorld'] or 'n/a'} | "
                     f"{_pct(r['aisleCorrectNominal'])} | {_pct(r['wrongAisleWorstWorld'])} | "
                     f"{'n/a' if r['hotspotCells'] is None else r['hotspotCells']} | {_pct(r['minAisleCorrectLoo'])} | "
                     f"{'n/a' if r['criticalBeacons'] is None else r['criticalBeacons']} | {diff} |")
    return "\n".join(lines) + "\n"
