"""Markdown, map SVG, search trace and budget table (design D7, D8). Every file carries the label; none ranks, recommends or prices."""
from __future__ import annotations

import csv
import io
from typing import Dict, List, Optional, Sequence, Tuple

from ..layout import StoreGrid
from ..plan_eval import svg as SV
from . import LABEL, LABEL_EN, NO_ESTIMATOR_NOTE, NO_PURCHASE_DECISION
from .heldout import MEAN, overfit_suspected

SORT_KEY = "beacons, ascending"
BUDGET_NOTE = "No budget is singled out; the number of beacons to buy is a decision of the team."
TRACE_COLUMNS = ("budget", "eval", "pass", "slot", "fromCandidate", "toCandidate", "value", "gainPp", "ciLowPp", "accepted", "reason")
CURVE_COLUMNS = ("budget", "plan", "beacons", "beaconsPer100m2", "surrogateScore", "designScore", "heldOutAisleCorrect", "heldOutCiLow",
                 "heldOutCiHigh", "heldOutWorstWorld")


def _pct(v) -> str:
    return "n/a" if v is None else f"{v * 100:.1f} %"


def _pp(v) -> str:
    return "n/a" if v is None else f"{v * 100:+.1f} pp"


def _f(v, digits=4) -> str:
    return "" if v is None else (str(v) if isinstance(v, (str, bool, int)) else f"{v:.{digits}f}")


def trace_csv(budgets: Sequence[dict]) -> str:
    out = io.StringIO()
    out.write(f"# {LABEL}\n# origin=simulated; advisory=true; proposal=true\n")
    w = csv.writer(out, lineterminator="\n")
    w.writerow(TRACE_COLUMNS)
    for b in budgets:
        for t in b["search"]["trace"]:
            w.writerow([b["n"], t["eval"], t["pass"], t["slot"], t["from"], t["to"], _f(t["value"], 6), _f(t["gainPp"], 4),
                        _f(t["ciLowPp"], 4), "true" if t["accepted"] else "false", t["reason"]])
    return out.getvalue()


def curve_rows(budgets: Sequence[dict], walkable: int) -> List[dict]:
    rows: List[dict] = []
    per100 = lambda n: (n / (walkable / 100.0)) if walkable else 0.0
    for b in sorted(budgets, key=lambda x: x["n"]):
        d, h = b["design"], b["heldOut"]
        plans = [("proposal", len(b["plan"]["positions"]), d.get("scoreProposal")),
                 ("baseline", b["baselineBeaconCount"], d.get("scoreBaseline")),
                 ("uniform-grid", b["n"], d.get("scoreUniformGrid"))]
        for name, count, design_score in plans:
            ho = h["plans"][name]["meanOverStrategies"] if h else None
            rows.append({"budget": b["n"], "plan": name, "beacons": count, "beaconsPer100m2": per100(count),
                         "surrogateScore": b["surrogate"]["after"] if name == "proposal" else None, "designScore": design_score,
                         "heldOutAisleCorrect": ho and ho["aisleCorrect"], "heldOutCiLow": ho and ho["ci95"][0],
                         "heldOutCiHigh": ho and ho["ci95"][1], "heldOutWorstWorld": ho and ho["worstWorld"]})
    return rows


def curve_csv(budgets: Sequence[dict], walkable: int) -> str:
    out = io.StringIO()
    out.write(f"# {LABEL}\n# origin=simulated; advisory=true; sorted by {SORT_KEY}; {BUDGET_NOTE}\n")
    w = csv.writer(out, lineterminator="\n")
    w.writerow(CURVE_COLUMNS)
    for r in curve_rows(budgets, walkable):
        w.writerow([r["budget"], r["plan"], r["beacons"], _f(r["beaconsPer100m2"], 3), _f(r["surrogateScore"], 4), _f(r["designScore"], 4),
                    _f(r["heldOutAisleCorrect"], 4), _f(r["heldOutCiLow"], 4), _f(r["heldOutCiHigh"], 4), r["heldOutWorstWorld"] or ""])
    return out.getvalue()


def map_svg(grid: StoreGrid, n: int, positions: Sequence[dict], baseline: Sequence[Tuple[float, float, str]],
            moved: Sequence[Tuple[Tuple[float, float], Tuple[float, float]]]) -> str:
    """Before and after in one picture: baseline beacons hollow, proposal beacons filled, a connector from a baseline beacon to the
    proposal beacon that replaces it. The German label is the footer text."""
    cols, rows = grid.width, grid.height
    scale = SV.SCALE
    top = SV.HEADER
    w, h = cols * scale, rows * scale + top + SV.FOOTER
    out = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}" font-family="sans-serif">',
           f'<rect x="0" y="0" width="{w}" height="{h}" fill="#ffffff"/>',
           f'<text x="4" y="16" font-size="12" font-weight="bold">{SV.escape(f"Vorschlag fuer {n} Beacons (vorher/nachher)")}</text>',
           f'<text x="4" y="32" font-size="10">{SV.escape("hohl = Vergleichsplan, gefuellt = Vorschlag, Linie = verschoben")}</text>',
           f'<rect x="0" y="{top}" width="{cols * scale}" height="{rows * scale}" fill="{SV.FREE}"/>']
    for y in range(rows):
        x = 0
        while x < cols:
            if grid.blocked[y][x]:
                x0 = x
                while x < cols and grid.blocked[y][x]:
                    x += 1
                out.append(f'<rect x="{x0 * scale}" y="{top + y * scale}" width="{(x - x0) * scale}" height="{scale}" fill="{SV.SHELF}"/>')
            else:
                x += 1
    for (bx, by), (px, py) in moved:
        out.append(f'<line x1="{bx * scale:.1f}" y1="{top + by * scale:.1f}" x2="{px * scale:.1f}" y2="{top + py * scale:.1f}" stroke="#c0392b" stroke-width="0.8"/>')
    for x, y, _m in baseline:
        out.append(f'<circle cx="{x * scale:.1f}" cy="{top + y * scale:.1f}" r="3.5" fill="none" stroke="#7f8c8d" stroke-width="1"/>')
    for p in positions:
        cx, cy = p["x_m"] * scale, top + p["y_m"] * scale
        fill = "#555555" if p["fixed"] else "#1f4e9c"
        out.append(f'<circle cx="{cx:.1f}" cy="{cy:.1f}" r="3.5" fill="{fill}" stroke="#ffffff" stroke-width="0.8"/>')
        out.append(f'<text x="{cx + 4:.1f}" y="{cy - 4:.1f}" font-size="7" fill="#102a54">{p["minor"]}</text>')
    out.append(f'<text x="4" y="{top + rows * scale + 14}" font-size="10">{SV.escape(LABEL)}</text>')
    out.append(f'<text x="4" y="{top + rows * scale + 27}" font-size="8">{SV.escape(LABEL_EN)}</text>')
    out.append("</svg>")
    return "\n".join(out) + "\n"


def _diff_line(name: str, d: dict, design_gain, flagged: bool, fraction) -> str:
    ci = d["ci95"]
    if d["gain"] is None:
        return f"- {name}: n/a"
    line = f"- {name}: design gain {_pp(design_gain)}, held-out gain {_pp(d['gain'])} [{_pp(ci[0])}, {_pp(ci[1])}] ({d['note']})"
    if flagged:
        line += f"; overfitSuspected: the held-out gain is below {fraction} times the positive design gain"
    return line


def markdown(doc: dict, walkable: int) -> str:
    L: List[str] = [LABEL, "", f"_{LABEL_EN}_", ""]
    L += ["# Beacon placement proposal", "",
          "This is a model-based proposal on simulated walks. It is not a measurement, not a purchase decision and not evidence for any readiness stage. "
          "Every position is an admissible mounting position of the planner; whether it can be mounted is a field check.", ""]
    if doc["mode"] == "model-only":
        L += [f"**{NO_ESTIMATOR_NOTE}**", ""]
    lay = doc["layout"]
    L += ["## Inputs", "",
          f"- layout `{lay['file']}` ({lay['gridSize']['width']} x {lay['gridSize']['height']} m, {lay['walkableCells']} walkable cells), sha256 `{lay['sha256']}`",
          f"- candidates: {doc['candidates']['count']} from {doc['candidates']['source']} (sha256 `{doc['candidates']['sha256']}`, thinned: {str(doc['candidates']['thinned']).lower()})",
          f"- baseline plan: {doc['baseline']['beaconCount']} beacons ({doc['baseline']['source']}); the planner's count is a result, the budget is an input",
          f"- fixed beacons: {len(doc['fixed'])}",
          f"- design suite `{doc['suite']['id']}` (sha256 `{doc['suite']['sha256']}`), seeds {doc['suite']['seeds']}, minimum gain {doc['suite']['minGainPp']} points",
          ""]
    if len(doc["budgets"]) > 1:
        L += ["## Budget table", "", f"Sorted by {SORT_KEY}. {BUDGET_NOTE}", "",
              "| budget | plan | beacons | per 100 m2 | design score | held-out aisle-correct (95 % interval) |", "|---|---|---|---|---|---|"]
        for r in curve_rows(doc["budgets"], lay["walkableCells"]):
            ho = "n/a" if r["heldOutAisleCorrect"] is None else f"{_pct(r['heldOutAisleCorrect'])} [{_pct(r['heldOutCiLow'])}, {_pct(r['heldOutCiHigh'])}]"
            L.append(f"| {r['budget']} | {r['plan']} | {r['beacons']} | {r['beaconsPer100m2']:.2f} | {_pct(r['designScore'])} | {ho} |")
        L.append("")
    for b in sorted(doc["budgets"], key=lambda x: x["n"]):
        L += [f"## Budget {b['n']}", "", f"- start plan: {b['startPlan']}; beacons per 100 m2 of walkable area: {b['beaconsPer100m2']:.2f}",
              f"- surrogate score (model only): {b['surrogate']['before']:.3f} before (baseline fitted), {b['surrogate']['after']:.3f} after"]
        for w in b["warnings"]:
            L.append(f"- warning: {w}")
        d, h, s = b["design"], b["heldOut"], b["search"]
        if d:
            L += [f"- design runs ({len(doc['suite']['seeds'])} seeds): aisle-correct proposal {_pct(d['scoreProposal'])}, baseline {_pct(d['scoreBaseline'])}, "
                  f"uniform grid {_pct(d['scoreUniformGrid'])}; design gain to baseline {_pp(d['gainToBaseline'])}, to uniform grid {_pp(d['gainToUniformGrid'])}",
                  f"- search: {s['evals']} evaluations, {s['accepted']} accepted moves, converged: {str(s['converged']).lower()}, complete: {str(s['complete']).lower()} (stop: {s['stop']})"]
        if h:
            hs = h["suite"]
            L += ["", f"Held-out runs (suite `{hs['id']}`, worlds {', '.join(hs['worlds'])}, seeds {hs['seeds']}); headline: {h['headline']}.", "",
                  "| plan | beacons | aisle-correct, worst world (95 % interval) | worst world |", "|---|---|---|---|"]
            for name, p in h["plans"].items():
                m = p["meanOverStrategies"]
                L.append(f"| {name} | {p['beaconCount']} | {_pct(m['aisleCorrect'])} [{_pct(m['ci95'][0])}, {_pct(m['ci95'][1])}] | {m['worstWorld'] or 'n/a'} |")
            L += ["", "Paired difference of the proposal to each reference, design gain and held-out gain side by side:", ""]
            for ref, d2 in h["differences"].items():
                dg = {"baseline": h["designGainToBaseline"], "uniform-grid": h["designGainToUniformGrid"]}.get(ref)
                flagged = overfit_suspected(dg, d2["meanOverStrategies"]["gain"], h["overfitFraction"])
                L.append(_diff_line(ref, d2["meanOverStrategies"], dg, flagged, h["overfitFraction"]))
            f = b["flags"]
            L.append("")
            if f["overfitSuspected"]:
                L.append("- overfitSuspected: the gain on the design runs does not carry over to the held-out runs (see both figures above).")
            if f["notDistinguishableFromUniformGrid"]:
                L.append("- The proposal is not distinguishable from a uniform grid with the same number of beacons on the held-out runs.")
            if f["strategyConflict"]:
                L.append("- strategyConflict: one strategy improves while another worsens by more than the allowed tolerance.")
            if not any(f.values()):
                L.append("- No flag set. This does not mean the positions are good in the store.")
        L += ["", "| minor | x (m) | y (m) | mount | candidate |", "|---|---|---|---|---|"]
        L += [f"| {p['minor']} | {p['x_m']:.2f} | {p['y_m']:.2f} | {p['mount']} | {p['candidateId'] if p['candidateId'] is not None else 'fixed'} |"
              for p in b["plan"]["positions"]]
        L.append("")
    L += ["## Remaining field checks", ""] + [f"{i}. {t}" for i, t in enumerate(doc["remainingFieldChecks"], 1)]
    L += ["", "## Limits", ""] + [f"- {t}" for t in doc["limits"]]
    L += ["", "## Decision", "", NO_PURCHASE_DECISION, BUDGET_NOTE]
    if doc["warnings"]:
        L += ["", "## Warnings", ""] + [f"- {w}" for w in doc["warnings"]]
    return "\n".join(L) + "\n"
