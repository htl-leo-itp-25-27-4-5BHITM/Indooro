"""Markdown report and CSV of a sensitivity result (design D7). Tables are the contract; no colour-only encoding.

The report states the label, that it shows a local response around the base point, the identity of study, corpus and replay
binary, the evidence class of every varied parameter and, for one layout, that it is a sensitivity study only. It contains
no accuracy target, no pass or fail statement and no beacon count advice (the fixed sentence `EXCLUSION` is the only place
that names those words).
"""
from __future__ import annotations

import csv
import io
from typing import Dict, List, Optional

from ..bench import replay_adapter as R
from . import LABEL, LOCAL_RESPONSE, SINGLE_LAYOUT

EXCLUSION = "This report contains no accuracy target, no pass or fail verdict and no recommended beacon count."
MODEL_NOTE = "The numbers say how the model reacts to the swept input, not how a building behaves."
AISLE = ("aisleCorrect", "wrongAisle", "aisleUndecided", "aisleFailed")
CSV_METRICS = AISLE + ("failureRate", "p90", "jumpRate", "timeToFirstFix", "noFix")
CSV_RADIO = ("heardMedian", "heard3Share", "heardZeroShare")


def g(v: Optional[float], digits: int = 3) -> str:
    return "n/a" if v is None else f"{v:.{digits}f}"


def lv(v: float) -> str:
    return f"{v:g}"


def st(s: Optional[dict], digits: int = 3) -> str:
    if not s:
        return "n/a"
    lo, hi = s["ci95"]
    return f"{g(s['mean'], digits)} [{g(lo, digits)}, {g(hi, digits)}]"


def _direction(fd: dict, source: str, metric: str) -> str:
    e = fd["effects"].get(source, {}).get(metric)
    if not e:
        return f"{metric}: not available"
    name = f"{metric} ({source})" if source != "radio" else metric
    span = f"{lv(fd['levels'][0])} to {lv(fd['levels'][-1])} {fd['unit']}"
    if e["monotone"] == "flat":
        return f"{name}: no effect was detected within the swept range ({span}); every level mean lies inside the base interval."
    if e["monotone"] == "non-monotone":
        vals = ", ".join(g(x) for x in e["levelMeans"])
        return f"{name}: non-monotone response over {span}, level means (unsmoothed, in level order): {vals}."
    word = "rises" if e["monotone"] == "increasing" else "falls"
    return f"{name}: {word} as {fd['id']} rises over {span}; range effect {g(e['rangeEffect'])}."


def _factor_tables(fd: dict, strategies: List[str]) -> List[str]:
    out: List[str] = []
    show_density = fd["id"] == "beaconSpacingM"
    head = ["level", "n seeds"] + (["beacons per 100 m2"] if show_density else [])
    if strategies:
        for s in strategies:
            cols = head + ["aisle correct", "wrong aisle", "undecided", "failed", "failure rate", "P90 (m)", "jump rate", "heard3Share", "vs base (aisle correct)"]
            out += [f"Strategy `{s}` (the four aisle shares always sum to 1):", "", "| " + " | ".join(cols) + " |",
                    "|" + "---|" * len(cols)]
            for p in fd["points"]:
                m = p["metrics"].get(s, {})
                pair = (p["pairedToBase"] or {}).get(s, {}).get("aisleCorrect")
                row = [lv(p["level"]) + (" (base)" if p["isBase"] else "") + (" exploratory" if p["exploratory"] else ""),
                       str(next(iter(m.values()))["n"]) if m else "0"]
                if show_density:
                    row.append(g(p["beaconsPer100m2"], 2))
                row += [st(m.get(k)) for k in AISLE] + [st(m.get("failureRate")), st(m.get("p90"), 2), st(m.get("jumpRate")),
                                                         st(p["radio"].get("heard3Share")), "base" if p["isBase"] else (st(pair) if pair else "n/a")]
                out.append("| " + " | ".join(row) + " |")
            out.append("")
    else:
        cols = head + ["heardMedian", "heard3Share", "heardZeroShare"]
        out += ["Radio-only metrics (no estimator was run):", "", "| " + " | ".join(cols) + " |", "|" + "---|" * len(cols)]
        for p in fd["points"]:
            row = [lv(p["level"]) + (" (base)" if p["isBase"] else "") + (" exploratory" if p["exploratory"] else ""),
                   str(p["radio"]["heard3Share"]["n"]) if p["radio"].get("heard3Share") else "0"]
            if show_density:
                row.append(g(p["beaconsPer100m2"], 2))
            row += [st(p["radio"].get(k)) for k in ("heardMedian", "heard3Share", "heardZeroShare")]
            out.append("| " + " | ".join(row) + " |")
        out.append("")
    return out


def render(result: dict, run_info: Optional[dict] = None) -> str:
    strategies = list(result["strategies"])
    L: List[str] = [f"# Sensitivity study: {result['study']['id']}", "", f"**{result['label']}**", "", LOCAL_RESPONSE, ""]
    if result["layoutCount"] == 1:
        L += [SINGLE_LAYOUT, ""]
    L += [result["study"].get("description", ""), "", "## Identity", "",
          f"- origin: `{result['origin']}`, kind: `{result['kind']}`, schema `{result['schema']}`",
          f"- study: `{result['study']['id']}`, sha256 `{result['study']['sha256']}`",
          f"- corpus (study, world, layouts, scenarios): sha256 `{result['corpus']['sha256']}`",
          f"- simlab {result['simlab']['version']}"]
    rp = result["replay"]
    L.append(f"- replay binary: `{rp['binary']}` sha256 `{rp['sha256']}`" if rp else "- replay binary: none (`--no-replay`: radio-only metrics)")
    if rp and "provenance" in rp:
        L.append("- " + R.provenance_line(rp["provenance"]))
    L += [f"- layouts ({result['layoutCount']}): {', '.join(f'`{x}`' for x in result['layouts'])}",
          f"- scenarios: {', '.join(f'`{x}`' for x in result['scenarios'])}; world `{result['world']}`",
          f"- seeds ({len(result['seeds'])}): {result['seeds'][0]} to {result['seeds'][-1]}",
          f"- design: `{result['design']['kind']}`" + (f" over {' x '.join(result['design']['factors'])}" if result["design"]["factors"] else ""),
          f"- recordings: {result['recordings']}; bootstrap: {result['bootstrap']['resamples']} resamples, seed {result['bootstrap']['seed']}",
          f"- strategies: {', '.join(f'`{s}`' for s in strategies) if strategies else 'none'}", ""]
    if run_info:
        L += [f"- run time (from run.json): {run_info.get('wallSeconds')} s with {run_info.get('jobs')} jobs", ""]
    L += ["## Base point and varied parameters", "", "| factor | unit | base | levels | valid range | simulator parameter | evidence class | variant |",
          "|---|---|---|---|---|---|---|---|"]
    for fd in result["factors"]:
        L.append(f"| `{fd['id']}` | {fd['unit']} | {lv(fd['base'])} | {', '.join(lv(x) for x in fd['levels'])} | "
                 f"{lv(fd['validRange'][0])} to {lv(fd['validRange'][1])} | {('`' + fd['registryRef'] + '`') if fd['registryRef'] else 'grid plan'} | "
                 f"{fd['evidenceClass']} | {fd['variant'] or '-'} |")
    L.append("")
    for fd in result["factors"]:
        L += [f"- `{fd['id']}`: {fd['assumptionNote']}"]
    L.append("")
    for fd in result["factors"]:
        L += [f"## Factor `{fd['id']}` ({fd['unit']})", ""]
        L += _factor_tables(fd, strategies)
        L.append(_direction(fd, "radio", "heard3Share"))
        L.append("")
        for s in strategies:
            L += [f"- {_direction(fd, s, m)}" for m in ("aisleCorrect", "wrongAisle")]
        if strategies:
            L.append("- Read the four aisle shares together: a falling wrong-aisle share can come from epochs that get no estimate at all (the failed share rises).")
        if not fd["commonRandomNumbers"]:
            L.append("- Differences to the base level are not common random numbers; independent bootstrap intervals are used.")
        for n in fd["estimatorDefaultNotes"]:
            L.append(f"- Note: level {lv(n['level'])} gives {n['parameter']} = {lv(n['value'])}, equal to the declared default of strategy "
                     f"`{n['strategy']}` (informational: the estimator is tuned to this value, not a gate).")
        for t in fd["thresholdCrossings"]:
            first = f"first failing level {lv(t['firstFailingLevel'])}" if t["firstFailingLevel"] is not None else "holds at every level"
            L.append(f"- Descriptive rule {t['metric']} {t['op']} {lv(t['value'])} ({t['source']}): {first}.")
        L.append("")
    L += ["## Ranking of factors by range effect", "",
          "The range effect is the difference between the largest and the smallest level mean. It depends on the swept range: a "
          "factor with a wide range looks important. The ranges are printed next to the effects.", ""]
    for rk in result["ranking"]:
        cols = ["factor", "range swept", "base"] + [f"range effect {m}" for m in rk["orderedBy"]] + [f"{rk['orderedBy'][0]} response"]
        L += [f"Basis `{rk['basis']}`, ordered by {', '.join(rk['orderedBy'])}:", "", "| " + " | ".join(cols) + " |", "|" + "---|" * len(cols)]
        for r in rk["rows"]:
            L.append("| " + " | ".join([f"`{r['factor']}`", f"{lv(r['range'][0])} to {lv(r['range'][1])} {r['unit']}", lv(r["base"])]
                                       + [g(r["rangeEffect"].get(m)) for m in rk["orderedBy"]] + [str(r["monotone"].get(rk["orderedBy"][0], "n/a"))]) + " |")
        L.append("")
    if result["grid"]:
        a, b = result["design"]["factors"]
        L += [f"## Pair grid `{a}` x `{b}`", ""]
        for s in (strategies or [None]):
            cols = [a, b, "n seeds"] + (["aisle correct", "wrong aisle", "undecided", "failed", "failure rate"] if s else []) + ["heard3Share"]
            L += [f"Strategy `{s}`:" if s else "Radio-only:", "", "| " + " | ".join(cols) + " |", "|" + "---|" * len(cols)]
            for c in result["grid"]:
                m = c["metrics"].get(s, {}) if s else {}
                row = [lv(c["levels"][a]), lv(c["levels"][b]), str(c["radio"]["heard3Share"]["n"]) if c["radio"].get("heard3Share") else "0"]
                if s:
                    row += [st(m.get(k)) for k in AISLE] + [st(m.get("failureRate"))]
                row.append(st(c["radio"].get("heard3Share")))
                L.append("| " + " | ".join(row) + " |")
            L.append("")
    expl = [(fd["id"], lv(p["level"])) for fd in result["factors"] for p in fd["points"] if p["exploratory"]]
    L += ["## Exploratory cells", ""]
    L += ([f"Fewer than 10 seeds: {len(expl)} levels are exploratory, for example `{expl[0][0]}` at {expl[0][1]}."] if expl
          else ["None: every level has at least 10 seeds."])
    L += ["", "## Warnings", ""] + ([f"- {w}" for w in result["warnings"]] or ["- none"])
    L += ["", "## What this report does not contain", "", EXCLUSION, "", MODEL_NOTE, ""]
    return "\n".join(L)


def _csv_rows(result: dict) -> List[List]:
    rows: List[List] = []
    strategies = list(result["strategies"]) or [""]
    for fd in result["factors"]:
        for p in fd["points"]:
            for s in strategies:
                m = p["metrics"].get(s, {}) if s else {}
                row = [fd["id"], lv(p["level"]), fd["variant"] or "", s or "none", p["radio"].get("heard3Share", {}).get("n", 0),
                       "true" if p["exploratory"] else "false", g(p["beaconsPer100m2"], 4)]
                for k in CSV_METRICS:
                    v = m.get(k)
                    row += [g(v["mean"], 6) if v else "", g(v["ci95"][0], 6) if v else "", g(v["ci95"][1], 6) if v else ""]
                for k in CSV_RADIO:
                    v = p["radio"].get(k)
                    row += [g(v["mean"], 6) if v else "", g(v["ci95"][0], 6) if v else "", g(v["ci95"][1], 6) if v else ""]
                rows.append(row)
    return rows


def _header() -> List[str]:
    cols = ["factor", "level", "variant", "strategy", "n", "exploratory", "beaconsPer100m2"]
    for k in CSV_METRICS + CSV_RADIO:
        cols += [k, f"{k}Lo", f"{k}Hi"]
    return cols


def levels_csv(result: dict) -> str:
    """`levels.csv`: first line is the label comment, one row per (factor, level, strategy)."""
    buf = io.StringIO()
    buf.write(f"# {result['label']} Local response around the base point, not a forecast.\n")
    w = csv.writer(buf, lineterminator="\n")
    w.writerow(_header())
    w.writerows(_csv_rows(result))
    return buf.getvalue()


def grid_csv(result: dict) -> str:
    buf = io.StringIO()
    buf.write(f"# {result['label']} Local response around the base point, not a forecast.\n")
    w = csv.writer(buf, lineterminator="\n")
    a, b = result["design"]["factors"]
    w.writerow(["factor", "level", "variant", "strategy", a, b] + _header()[4:])
    for c in result["grid"]:
        for s in (list(result["strategies"]) or [""]):
            m = c["metrics"].get(s, {}) if s else {}
            row = [f"{a} x {b}", f"{lv(c['levels'][a])} x {lv(c['levels'][b])}", "", s or "none", lv(c["levels"][a]), lv(c["levels"][b]),
                   c["radio"].get("heard3Share", {}).get("n", 0), "true" if c["exploratory"] else "false", g(c["beaconsPer100m2"], 4)]
            for k in CSV_METRICS:
                v = m.get(k)
                row += [g(v["mean"], 6) if v else "", g(v["ci95"][0], 6) if v else "", g(v["ci95"][1], 6) if v else ""]
            for k in CSV_RADIO:
                v = c["radio"].get(k)
                row += [g(v["mean"], 6) if v else "", g(v["ci95"][0], 6) if v else "", g(v["ci95"][1], 6) if v else ""]
            w.writerow(row)
    return buf.getvalue()
