"""Anti-circularity rules of AD-6 as executable checks, stored in every result (design D9).

`run_checks` returns the entries of `audit.checks[]`: blind-input, no-shared-parameters, mismatch-margin, held-out,
families, external-cross-check, labels. `simlab benchmark audit` runs the four checks that need no replay.
The checks are necessary, not sufficient: a passing audit does not make a simulated number a measurement.
"""
from __future__ import annotations

import hashlib
import json
import re
from pathlib import Path
from typing import Dict, List, Optional, Sequence

from .. import spatial
from . import BENCH_ROOT, LABEL, ORIGIN, corpus as C

# provisional margins by which a `mismatched` scoring scenario must differ from the estimator defaults
MARGINS = {"path_loss_n": 0.3, "p1m_dbm": 4.0, "device.offsetDb": 3.0, "positionOffsetM": 2.0, "measuredPowerShiftDb": 4.0}
MIN_SEEDS_SCORING = 10
MIN_LAYOUTS_SCORING = 3
MIN_MATCHED, MIN_MISMATCHED = 1, 3
HARD = ("blind-input", "held-out", "store-family-held-out")        # failing one of these fails the scoring run (exit 2)
FORBIDDEN_IMPORTS = ("indooro_sim.estimators", "indooro_sim.metrics", "from .. import estimators", "from .. import metrics")


def load_defaults(path: Optional[Path] = None) -> dict:
    return json.loads((Path(path) if path else BENCH_ROOT / "estimator-defaults.json").read_text(encoding="utf-8"))


def config_hash(strategy: str, defaults: dict, config: dict) -> str:
    payload = {"strategy": strategy, "replayConfig": config, "declared": defaults["strategies"].get(strategy, {}).get("defaults")}
    return hashlib.sha256(C.canonical(payload).encode("utf-8")).hexdigest()


def _check(cid: str, passed: bool, details) -> dict:
    return {"id": cid, "passed": bool(passed), "details": details}


def blind_input(blind: Optional[dict]) -> dict:
    if blind is None:
        return _check("blind-input", False, {"message": "no replay ran: the check needs a run"})
    ok = blind["truthLinesPassed"] == 0 and blind["runs"] > 0
    return _check("blind-input", ok, {"runs": blind["runs"], "truthLinesPassed": blind["truthLinesPassed"],
                                      "truthLinesRemoved": blind["truthLinesRemoved"]})


def _package_imports_defaults() -> List[str]:
    bad = []
    for p in sorted(Path(__file__).parent.glob("*.py")):
        text = p.read_text(encoding="utf-8")
        for line in text.splitlines():
            s = line.strip()
            if s.startswith(("import ", "from ")) and any(f in s for f in FORBIDDEN_IMPORTS):
                bad.append(f"{p.name}: {s}")
    return bad


def no_shared_parameters(m: dict, suite: str, strategies: Sequence[str], defaults: dict) -> dict:
    problems: List[str] = []
    for sid in strategies:
        if sid not in defaults["strategies"]:
            problems.append(f"no declared defaults for {sid}")
    s = m["suites"][suite]
    for sid in strategies:
        declared = defaults["strategies"].get(sid, {}).get("defaults", {})
        for scenario in s["scenarios"]:
            for world in s["worlds"]:
                eff = C.effective_values(m, scenario, world)
                for key, value in declared.items():
                    if key in eff and abs(eff[key] - float(value)) < 1e-9:
                        problems.append(f"{sid}: world {world} scenario {scenario} has {key} = {value}, the estimator default")
    for line in _package_imports_defaults():
        problems.append(f"the benchmark package imports estimator code: {line}")
    return _check("no-shared-parameters", not problems, {"problems": sorted(set(problems))} if problems else {"strategies": list(strategies)})


def mismatch_margin(m: dict, suite: str, strategies: Sequence[str], defaults: dict) -> dict:
    s = m["suites"][suite]
    problems: List[str] = []
    for scenario in s["scenarios"]:
        if m["families"][scenario] != "mismatched":
            continue
        for world in s["worlds"]:
            eff = C.effective_values(m, scenario, world)
            met = []
            for sid in strategies:
                d = defaults["strategies"].get(sid, {}).get("defaults", {})
                if not d and sid in defaults["strategies"]:
                    continue          # a strategy with no signal model (declared empty) has no default to differ from
                reasons = [k for k in ("path_loss_n", "p1m_dbm") if k in d and abs(eff[k] - float(d[k])) >= MARGINS[k] - 1e-9]
                if abs(eff["device.offsetDb"]) >= MARGINS["device.offsetDb"] - 1e-9:
                    reasons.append("device.offsetDb")
                if eff["positionOffsetM"] >= MARGINS["positionOffsetM"] - 1e-9:
                    reasons.append("positionOffsetM")
                if eff["measuredPowerShiftDb"] >= MARGINS["measuredPowerShiftDb"] - 1e-9:
                    reasons.append("measuredPowerShiftDb")
                met.append(bool(reasons))
            if not met:           # only strategies without a signal model: the scenario itself must carry the mismatch
                met = [abs(eff["device.offsetDb"]) >= MARGINS["device.offsetDb"] - 1e-9 or eff["positionOffsetM"] >= MARGINS["positionOffsetM"] - 1e-9
                       or eff["measuredPowerShiftDb"] >= MARGINS["measuredPowerShiftDb"] - 1e-9]
            if not all(met):
                problems.append(f"scenario {scenario} in world {world} is within the margins of an estimator default")
    return _check("mismatch-margin", not problems, {"margins": MARGINS, "problems": problems} if problems else {"margins": MARGINS})


def layout_signature(m: dict, layout_id: str) -> tuple:
    doc = json.loads(C.layout_path(m, layout_id).read_text(encoding="utf-8"))
    model = spatial.build(doc.get("layout", doc))
    aisles = model.model["aisles"]
    shelves = sorted((e.get("x"), e.get("y"), e.get("width"), e.get("height")) for e in model.elements if e.get("type") == "shelf")
    return (len(aisles), sum(1 for a in aisles if a["orientation"] == "vertical"), len(shelves),
            hashlib.sha256(C.canonical(shelves).encode()).hexdigest()[:12], model.cols, model.rows)


def _signatures_distinct(sigs: Dict[str, tuple]) -> List[str]:
    """Pairs of layouts that are not structurally distinct: same aisle count and same shelf arrangement."""
    ids = sorted(sigs)
    return [f"{a} and {b}" for i, a in enumerate(ids) for b in ids[i + 1:]
            if sigs[a][0] == sigs[b][0] or sigs[a][3] == sigs[b][3]]


def held_out(m: dict) -> dict:
    problems: List[str] = []
    detail: dict = {}
    if "tuning" in m["suites"] and "scoring" in m["suites"]:
        t, s = m["suites"]["tuning"], m["suites"]["scoring"]
        layouts = sorted(set(t["layouts"]) & set(s["layouts"]))
        seeds = sorted(set(t["seeds"]) & set(s["seeds"]))
        tv, sv = {k: set() for k in C.SWEPT_PARAMS}, {k: set() for k in C.SWEPT_PARAMS}
        for suite, acc in ((t, tv), (s, sv)):
            for scenario in suite["scenarios"]:
                for world in suite["worlds"]:
                    eff = C.effective_values(m, scenario, world)
                    for k in C.SWEPT_PARAMS:
                        acc[k].add(round(eff[k], 9))
        values = {k: sorted(tv[k] & sv[k]) for k in C.SWEPT_PARAMS if tv[k] & sv[k]}
        detail.update({"sharedLayouts": layouts, "sharedSeeds": seeds, "sharedParameterValues": values})
        if layouts:
            problems.append(f"layouts shared by tuning and scoring: {layouts}")
        if seeds:
            problems.append(f"seeds shared by tuning and scoring: {seeds}")
        if values:
            problems.append(f"world parameter values shared by tuning and scoring: {values}")
        sigs = {l: layout_signature(m, l) for l in s["layouts"]}
        detail["scoringLayouts"] = len(s["layouts"])
        exclusive = [l for l in s["layouts"] if l not in t["layouts"] and m["layouts"][l].get("scoringOnly")]
        detail["scoringOnlyLayouts"] = exclusive
        if len(s["layouts"]) < MIN_LAYOUTS_SCORING:
            problems.append(f"scoring has {len(s['layouts'])} layouts, at least {MIN_LAYOUTS_SCORING} are required")
        if not exclusive:
            problems.append("no layout is reserved exclusively for scoring")
        same = _signatures_distinct(sigs)
        if same:
            problems.append(f"layouts not structurally distinct: {same}")
        if len(s["seeds"]) < MIN_SEEDS_SCORING:
            problems.append(f"scoring has {len(s['seeds'])} seeds per cell, at least {MIN_SEEDS_SCORING} are required")
    else:
        problems.append("the manifest lacks the tuning or the scoring suite")
    return _check("held-out", not problems, {**detail, "problems": problems} if problems else detail)


def families(m: dict, suite: str = "scoring") -> dict:
    s = m["suites"].get(suite, m["suites"]["scoring"])
    matched = [x for x in s["scenarios"] if m["families"][x] == "matched"]
    mismatched = [x for x in s["scenarios"] if m["families"][x] == "mismatched"]
    ok = len(matched) >= MIN_MATCHED and len(mismatched) >= MIN_MISMATCHED
    return _check("families", ok, {"matched": matched, "mismatched": mismatched, "headline": "worse of the two families, never matched alone"})


def external_cross_check(external_result: Optional[dict]) -> dict:
    if external_result and external_result.get("origin") == "external":
        return {"id": "external-cross-check", "status": "present", "details": {"suite": external_result.get("suite")}}
    return {"id": "external-cross-check", "status": "missing", "details": "No external real-data cross-check attached"}


def labels() -> dict:
    return _check("labels", ORIGIN == "simulated" and bool(LABEL), {"origin": ORIGIN, "label": LABEL})


def store_family_held_out(m: dict, suite: str, verify: bool = True) -> dict:
    from . import families as FM                     # lazy: the families module imports the storegen package
    return FM.store_family_held_out(m, suite, verify)


def static_checks(m: dict, suite: str, strategies: Sequence[str], defaults: Optional[dict] = None, verify_families: bool = True) -> List[dict]:
    defaults = defaults or load_defaults()
    checks = [no_shared_parameters(m, suite, strategies, defaults), mismatch_margin(m, suite, strategies, defaults),
              held_out(m), families(m, "scoring")]
    if suite == "store-families":
        checks.append(store_family_held_out(m, suite, verify_families))
    return checks


def run_checks(m: dict, suite: str, strategies: Sequence[str], blind: Optional[dict], external_result: Optional[dict] = None,
               defaults: Optional[dict] = None, verify_families: bool = True) -> List[dict]:
    defaults = defaults or load_defaults()
    by_id = {c["id"]: c for c in static_checks(m, suite, strategies, defaults, verify_families)}
    checks = [blind_input(blind), by_id["no-shared-parameters"], by_id["mismatch-margin"], by_id["held-out"], by_id["families"]]
    if "store-family-held-out" in by_id:
        checks.append(by_id["store-family-held-out"])
    return checks + [external_cross_check(external_result), labels()]


def failed_hard(checks: Sequence[dict]) -> List[str]:
    return [c["id"] for c in checks if c["id"] in HARD and not c.get("passed")]


def summary(checks: Sequence[dict]) -> str:
    ok = sum(1 for c in checks if c.get("passed") is True)
    scored = sum(1 for c in checks if "passed" in c)
    ext = next((c["status"] for c in checks if c["id"] == "external-cross-check"), "missing")
    return f"audit {ok}/{scored} checks passed; external cross-check {ext}"
