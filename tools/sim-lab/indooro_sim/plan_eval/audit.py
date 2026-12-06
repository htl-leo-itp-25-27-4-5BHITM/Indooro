"""Anti-circularity and honesty checks stored in the report (design D4; the benchmark's `blind-input` and `labels` are reused)."""
from __future__ import annotations

from typing import Dict, List, Sequence

from ..bench import audit as A
from . import ADVISORY, LABEL, LABEL_EN, ORIGIN
from . import sweep as W
from .suite import Suite

CHECKED_WORLDS = ("pessimistic", "device-low")


def check(cid: str, passed: bool, details) -> dict:
    return {"id": cid, "passed": bool(passed), "details": details}


def world_mismatch(suite: Suite, strategies: Sequence[str]) -> dict:
    """The swept worlds `pessimistic` and `device-low` must differ from every strategy's declared model defaults by the
    benchmark's mismatch margins (exponent 0.3, reference RSSI 4 dB, device offset 3 dB), as for the mismatched scoring cells.
    A world that coincides with a default is reported, not hidden: in it the estimator is matched on that parameter."""
    defaults = A.load_defaults()["strategies"]
    problems: List[str] = []
    checked = 0
    for w in suite.worlds:
        if w.id not in CHECKED_WORLDS:
            continue
        for sid in strategies:
            d = defaults.get(sid, {}).get("defaults", {})
            if not d:
                continue
            checked += 1
            reasons = [k for k in ("path_loss_n", "p1m_dbm") if k in d and k in w.params
                       and abs(float(w.params[k]) - float(d[k])) >= A.MARGINS[k] - 1e-9]
            if abs(w.device_offset_db) >= A.MARGINS["device.offsetDb"] - 1e-9:
                reasons.append("device.offsetDb")
            if not reasons:
                problems.append(f"world {w.id} is within the margins of the defaults of {sid}")
    return check("world-mismatch", not problems, {"margins": {k: A.MARGINS[k] for k in ("path_loss_n", "p1m_dbm", "device.offsetDb")},
                                                      "checkedPairs": checked, "problems": problems})


def identical_walks(runs: Sequence[dict]) -> dict:
    """Every plan walked the same truth track for the same (scenario, world, seed)."""
    groups: Dict[tuple, set] = {}
    for r in runs:
        k = r["key"]
        if k.dead is None:
            groups.setdefault((k.scenario, k.world, k.seed), set()).add(r["truthSha256"])
    bad = sorted(f"{s}/{w}/{seed}" for (s, w, seed), v in groups.items() if len(v) != 1)
    return check("identical-walks", not bad, {"groups": len(groups), "mismatching": bad})


def dead_declared(loo_runs: Sequence[dict], sim_ids: Dict[tuple, str]) -> dict:
    """A dead beacon never appears in a measurement line (its declared configuration is the unchanged plan)."""
    bad = []
    for r in loo_runs:
        k = r["key"]
        sim = sim_ids.get((k.plan, k.dead))
        if sim in r["heardBeacons"]:
            bad.append(k.label())
    return check("dead-but-declared", not bad, {"runs": len(loo_runs), "violations": bad})


def checks(runs: Sequence[dict], loo_runs: Sequence[dict], suite: Suite, strategies: Sequence[str], sim_ids: Dict[tuple, str]) -> List[dict]:
    blind = {"runs": len(runs) + len(loo_runs), "truthLinesPassed": sum(r["truthLinesPassed"] for r in list(runs) + list(loo_runs)),
             "truthLinesRemoved": sum(r["truthLinesRemoved"] for r in list(runs) + list(loo_runs))}
    out = [A.blind_input(blind), world_mismatch(suite, strategies), identical_walks(runs)]
    if loo_runs:
        out.append(dead_declared(loo_runs, sim_ids))
    out.append(check("labels", ORIGIN == "simulated" and ADVISORY and bool(LABEL) and bool(LABEL_EN), {"origin": ORIGIN, "label": LABEL}))
    return sorted(out, key=lambda c: c["id"])
