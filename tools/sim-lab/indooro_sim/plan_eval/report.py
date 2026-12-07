"""Report assembly: `plan-report.json` (`indooro-plan-evaluation/1`) and `plan-report.md` (design D8, D9).

Deterministic: sorted keys, fixed number formats, no wall-clock time and no absolute paths. The text never ranks plans as
recommended or best and never claims a field verification.
"""
from __future__ import annotations

import json
from typing import Dict, List, Optional, Sequence

from ..bench import replay_adapter as R
from . import ADVISORY, LABEL, LABEL_EN, ORIGIN, SCHEMA
from . import compare as K

COVERAGE_ONLY_NOTE = "coverage only; no estimator run"

REMAINING_FIELD_CHECKS = [
    "Beacons heard at their planned places and their identities verified by a commissioning walk (add-store-commissioning-walk).",
    "Reference RSSI at 1 m and path-loss exponent measured on site per docs/pilot-readiness/hardware/MEASUREMENT_PROTOCOL.md.",
    "TX power and advertising interval set per docs/pilot-readiness/hardware/BEACON_STANDARD.md and read back from the beacons.",
    "Mounting height and shelf material checked at the listed hot spots.",
    "A marker walk through every hot-spot aisle.",
    "Power supply and mounting practicalities (cables, batteries, ceiling or shelf fixing) checked.",
]

LIMITS = [
    "Two-dimensional model: mount height and ceiling versus shelf mounting are not modelled; the mount column is carried into the report only.",
    "Shelf loss is an assumption (the UJI fit of about 1 dB per crossed shelf is for library stacks, not for supermarket shelving).",
    "The radio parameters are literature, external or assumption values (see docs/MODEL.md), swept over ranges but not measured in this store.",
    "The walkers are scripted, not shoppers; no moving carts, no interference and no crowd beyond the world files.",
    "CoreLocation `accuracy` and the 1 s aggregation are emulated; Android versus iOS is not distinguished.",
    "Plans that share beacon ids share random noise streams at different positions; paired intervals account for this only partly.",
    "The result can reveal weak plans and compare plans under the same assumptions. It cannot promise accuracy.",
]


def _r(v, n: int = 6):
    return None if v is None else round(float(v), n) + 0.0


def mount_summary(beacons) -> Dict[str, int]:
    out: Dict[str, int] = {}
    for b in beacons:
        out[b.mount or "unspecified"] = out.get(b.mount or "unspecified", 0) + 1
    return dict(sorted(out.items()))


def assemble(ctx: dict) -> dict:
    """`ctx` holds everything the orchestrator computed; see `cli.evaluate`."""
    full = ctx["mode"] == "full"
    doc = {"schema": SCHEMA, "origin": ORIGIN, "label": LABEL, "labelEn": LABEL_EN, "advisory": ADVISORY, "mode": ctx["mode"],
           "layout": ctx["layout"], "plans": ctx["plans"], "coverage": ctx["coverage"], "suite": ctx["suite"],
           "strategies": ctx["strategies"], "results": ctx["results"], "hotspots": ctx["hotspots"], "robustness": ctx["robustness"],
           "comparison": ctx["comparison"], "audit": {"checks": ctx["audit"]}, "remainingFieldChecks": list(REMAINING_FIELD_CHECKS),
           "limits": list(LIMITS), "warnings": sorted(ctx["warnings"]), "files": sorted(ctx["files"]), "evidence": ctx["evidence"]}
    if not full:
        doc["coverageOnlyNote"] = COVERAGE_ONLY_NOTE
    return doc


def dumps(doc: dict) -> str:
    return json.dumps(doc, sort_keys=True, indent=1, ensure_ascii=False) + "\n"


def _pct(v) -> str:
    return "n/a" if v is None else f"{v * 100:.1f} %"


def markdown(doc: dict, comparison_table: Optional[str]) -> str:
    L: List[str] = []
    L += [f"# {LABEL}", "", f"**{LABEL_EN}**", "",
          "Beacon plan evaluation (`indooro-plan-evaluation/1`). Advisory: a model prediction on simulated radio worlds and "
          "scripted walkers. It is not a measurement and not a field verification.", ""]
    if doc["mode"] != "full":
        L += [f"**{COVERAGE_ONLY_NOTE}.** Only geometry, rule coverage and model coverage are reported.", ""]
    lay = doc["layout"]
    L += ["## Inputs", "", f"- Layout `{lay['file']}` (SHA-256 `{lay['sha256']}`), grid {lay['gridSize']['width']} x {lay['gridSize']['height']} m, "
          f"{lay['walkableCells']} walkable cells, {lay['aisleCount']} aisle segments",
          f"- Suite `{doc['suite']['id']}` (SHA-256 `{doc['suite']['sha256']}`): scenarios {', '.join(doc['suite']['scenarios'])}; "
          f"worlds {', '.join(w['id'] for w in doc['suite']['worlds'])}; seeds {', '.join(str(s) for s in doc['suite']['seeds'])}"]
    for p in doc["plans"]:
        warn = f" (warning {', '.join(p['warnings'])})" if p["warnings"] else ""
        L.append(f"- Plan `{p['id']}` from `{p['file']}` (SHA-256 `{p['sha256']}`): {p['beaconCount']} beacons{warn}")
    for s in doc["strategies"]:
        L.append(f"- Strategy `{s['id']}` via `{s['replayBinaryIdentity']['binary']}` (SHA-256 `{s['replayBinaryIdentity']['sha256']}`)")
        if "provenance" in s["replayBinaryIdentity"]:
            L.append("  - " + R.provenance_line(s["replayBinaryIdentity"]["provenance"]))
    rule = doc["coverage"]["rule"]
    L += ["", "## Coverage", "",
          f"Rule coverage: share of readiness-walkable cells with at least {rule['minBeaconsPerCell']} beacons within {rule['radiusMeters']:g} m "
          f"(`{rule['file']}`, profile {rule['profile']}). Model coverage: share of walkable cells whose summed audible probability "
          f"is at least {rule['minBeaconsPerCell']}, per radio world. The two shares differ because the physics differ; both are shown.", "",
          "| plan | beacons | per 100 m2 | rule coverage | " + " | ".join(f"model: {w['id']}" for w in doc["suite"]["worlds"]) + " |",
          "|---|---|---|---|" + "---|" * len(doc["suite"]["worlds"])]
    for c in doc["coverage"]["perPlan"]:
        by = {m["world"]: m["share"] for m in c["modelCoverage"]}
        L.append(f"| {c['plan']} | {c['beaconCount']} | {c['beaconsPer100m2']:.2f} | {_pct(c['ruleCoverage'])} | "
                 + " | ".join(_pct(by.get(w["id"])) for w in doc["suite"]["worlds"]) + " |")
    if doc["mode"] == "full":
        L += ["", "## Walking evaluation", "",
              "Headline: the mean aisle-correct share of the **worst world**, never the nominal one (nominal is one column). "
              "Walks and seeds are identical for every plan.", ""]
        for r in doc["results"]:
            if not r["perWorld"]:
                continue
            L += [f"### Plan `{r['plan']}`, strategy `{r['strategy']}`", ""]
            h = r["headline"]
            if h:
                L.append(f"Headline aisle-correct: **{_pct(h['aisleCorrect'])}** ({h['label']}; 95 % interval "
                         f"[{_pct(h['ci95'][0])}, {_pct(h['ci95'][1])}]), wrong-aisle in that world {_pct(h['wrongAisle'])}.")
                L.append("")
            L += ["| world | runs | aisle-correct | wrong-aisle | undecided | failed (aisle) | failure rate |", "|---|---|---|---|---|---|---|"]
            for w in r["perWorld"]:
                L.append(f"| {w['world']} | {w['runs']} | {_pct(w['aisleCorrect'])} | {_pct(w['wrongAisle'])} | {_pct(w['aisleUndecided'])} | "
                         f"{_pct(w['aisleFailed'])} | {_pct(w['failureRate'])} |")
            L.append("")
        if comparison_table:
            c = doc["comparison"]
            L += ["## Comparison", "", f"Reference plan: `{c['referencePlan']}` (the first plan given). Sort key: `{c['sortKey']}`, {c['sortOrder']}. "
                  f"{c['note']}", "", comparison_table]
        L += ["## Wrong-aisle hot spots", "",
              "Cells with fewer evaluated epochs than the minimum are grey on the map and carry no share; they are never read as zero.", ""]
        for h in doc["hotspots"]:
            L += [f"### Plan `{h['plan']}`, strategy `{h['strategy']}`", "",
                  f"{h['hotspotCells']} cells above the hot-spot share {h['hotspotShare']:g} (with at least {h['minSamples']} epochs); "
                  f"{h['insufficientCells']} aisle cells have too few epochs. Map: `{h['files']['svg']}`, grid: `{h['files']['json']}`.", ""]
            if h["topCells"]:
                L += ["| cell (x, y) | aisle | epochs | wrong-aisle share |", "|---|---|---|---|"]
                L += [f"| ({c['x']}, {c['y']}) | {c['aisle']} | {c['n']} | {_pct(c['wrongAisleShare'])} |" for c in h["topCells"]]
                L.append("")
            if h["topAisles"]:
                L += ["| aisle segment | epochs | wrong-aisle share |", "|---|---|---|"]
                L += [f"| {a['aisle']} | {a['n']} | {_pct(a['wrongAisleShare'])} |" for a in h["topAisles"]]
                L.append("")
        L += ["## Robustness: leave-one-beacon-out", "",
              "One beacon at a time is dead from the start while the app still expects it (declared configuration unchanged). "
              "Delta = mean aisle-correct of the run set with the dead beacon minus the intact plan on the same walks.", ""]
        if not doc["robustness"]:
            L += ["Not run in this suite.", ""]
        for rb in doc["robustness"]:
            sampled = f" (sampled: {rb['evaluated']} of {rb['total']} beacons)" if rb["sampled"] else ""
            L += [f"### Plan `{rb['plan']}`, strategy `{rb['strategy']}`{sampled}", "",
                  f"Worst beacon: {rb['worstBeacon']}; critical beacons (drop of at least {rb['criticalDropPp']:g} percentage points, provisional): "
                  f"{', '.join(str(m) for m in rb['criticalBeacons']) or 'none'}; minimum aisle-correct over removed beacons: {_pct(rb['minAisleCorrect'])}.", ""]
            worst = sorted(rb["beacons"], key=lambda b: (b["deltaAisleCorrect"], b["minor"]))[:10]
            L += ["| beacon (minor) | aisle-correct | delta |", "|---|---|---|"]
            L += [f"| {b['minor']} | {_pct(b['aisleCorrect'])} | {b['deltaAisleCorrect'] * 100:+.1f} pp |" for b in worst]
            L.append("")
        L += ["## Audit", ""]
        for ch in doc["audit"]["checks"]:
            L.append(f"- `{ch['id']}`: {'passed' if ch['passed'] else 'NOT passed'}")
    L += ["", "## Remaining field checks", "", "This report does not replace any of the following:", ""]
    L += [f"{i}. {t}" for i, t in enumerate(doc["remainingFieldChecks"], 1)]
    L += ["", "## Limits", ""]
    L += [f"- {t}" for t in doc["limits"]]
    if doc["warnings"]:
        L += ["", "## Warnings", ""] + [f"- {w}" for w in doc["warnings"]]
    L += ["", f"_{LABEL}. {LABEL_EN}._", ""]
    return "\n".join(L)
