"""Markdown report of a benchmark result (design D10). Tables are the contract; figures are optional.

The report starts with the origin label and the audit status. Aisle partitions are always shown as all four shares
together. The headline per strategy is the WORSE of the `matched` and `mismatched` family values, never `matched` alone.
"""
from __future__ import annotations

from typing import Dict, List, Optional

from . import audit as A, regression as G, replay_adapter as R

HEADLINE = ("aisleCorrect", "wrongAisle", "failureRate", "jumpRate", "p90", "p95")
SCENARIO_COLS = ("p90", "p95", "failureRate", "jumpRate", "timeToFirstFix", "standingJitter", "recoveryTime")
WORSE = {"aisleCorrect": "lower"}


def fmt(v: Optional[float], digits: int = 3) -> str:
    return "n/a" if v is None else f"{v:.{digits}f}"


def stat(s: Optional[dict], digits: int = 3) -> str:
    if not s or s.get("value") is None:
        return "n/a"
    lo, hi = s["ci95"]
    return f"{fmt(s['value'], digits)} [{fmt(lo, digits)}, {fmt(hi, digits)}]"


def _aggs(result: dict, strategy: str) -> Dict[tuple, dict]:
    return {(a["scenario"], a["family"]): a for a in result["aggregates"] if a["strategy"] == strategy and not a.get("archetype")}


def banner(result: dict) -> List[str]:
    checks = result["audit"]["checks"]
    ext = next((c for c in checks if c["id"] == "external-cross-check"), {"status": "missing"})
    lines = [f"> **{result['label']}**", ">", f"> {A.summary(checks)}"]
    failed = [c["id"] for c in checks if c.get("passed") is False]
    if failed:
        lines.append(f"> Audit checks failed: {', '.join(failed)}")
    if ext["status"] == "missing":
        lines.append("> No external real-data cross-check attached.")
    lines += [f"> Warning: {w}" for w in result.get("warnings", [])]
    return lines


def _calibration(cells) -> tuple:
    n = covered_n = covered = 0
    for c in cells:
        for r in c["runs"]:
            cal = r["metrics"].get("calibration") or {}
            n += cal.get("aisleN", 0)
            cov = cal.get("coverage") or {}
            covered_n += cov.get("n", 0)
            covered += cov.get("covered", 0)
    return n, (covered / covered_n if covered_n else None), covered_n


def calibration_counts(result: dict, strategy: str, scenario: str) -> tuple:
    return _calibration(c for c in result["cells"] if c["strategy"] == strategy and c["scenario"] == scenario)


def archetype_sections(result: dict) -> List[str]:
    """Headline "worst archetype" and the table per archetype of a store-families result (EP-83 D7)."""
    arch_aggs = [a for a in result["aggregates"] if a.get("archetype")]
    if not arch_aggs:
        return []
    out = ["## Headline (worst archetype)", "",
           "Each cell is the worst archetype value of the strategy (aggregate over the stores of one archetype, 95 % bootstrap interval); the "
           "archetype is named in brackets. An archetype with fewer than two stores is marked `exploratory` and is not gated.", "",
           "| strategy | stores | " + " | ".join(HEADLINE) + " |", "|---|---|" + "---|" * len(HEADLINE)]
    for info in result["strategies"]:
        mine = [a for a in arch_aggs if a["strategy"] == info["id"]]
        cells = []
        for m in HEADLINE:
            cand = [(a, a["metrics"].get(m)) for a in mine if a["metrics"].get(m, {}).get("value") is not None]
            if not cand:
                cells.append("n/a")
                continue
            higher_worse = WORSE.get(m, "higher") == "higher"
            a, s = (max if higher_worse else min)(cand, key=lambda c: c[1]["value"])
            cells.append(f"{stat(s)} ({a['archetype']}{', exploratory' if a['stores'] < 2 else ''})")
        out.append(f"| {info['id']} | {sum(a['stores'] for a in mine)} | " + " | ".join(cells) + " |")
    out += ["", "## Per archetype", "",
            "Stores are the strata of an archetype, seeds are resampled within each cell. Aisle shares (all four together): correct / wrong / "
            "undecided / failed. The worst store is the store with the lowest mean `aisleCorrect` over its cells.", "",
            "| strategy | archetype | stores | seeds/cell | aisle c / w / u / f | p90 | failureRate | jumpRate | ECE (n) | spread coverage (n) | worst store | note |",
            "|---|---|---|---|---|---|---|---|---|---|---|---|"]
    for info in result["strategies"]:
        for a in sorted((x for x in arch_aggs if x["strategy"] == info["id"]), key=lambda x: x["archetype"]):
            mine = [c for c in result["cells"] if c["strategy"] == info["id"] and c.get("archetype") == a["archetype"]]
            mm = a["metrics"]
            shares = " / ".join(fmt(mm[k]["value"], 3) for k in ("aisleCorrect", "wrongAisle", "aisleUndecided", "aisleFailed"))
            n_cal, cov, cov_n = _calibration(mine)
            per_store: Dict[str, List[float]] = {}
            for c in mine:
                v = (c["summary"].get("aisleCorrect") or {}).get("value")
                if v is not None:
                    per_store.setdefault(c["layout"], []).append(v)
            worst = min(((sum(v) / len(v), l) for l, v in per_store.items()), default=None)
            seeds = min((c["n"] for c in mine), default=0)
            note = f"exploratory ({a['stores']} store)" if a["stores"] < 2 else ""
            out.append(f"| {info['id']} | {a['archetype']} | {a['stores']} | {seeds} | {shares} | {stat(mm['p90'])} | {stat(mm['failureRate'])} | "
                       f"{stat(mm['jumpRate'])} | {fmt(mm['ece']['value'])} ({n_cal}) | {fmt(cov)} ({cov_n}) | "
                       f"{'n/a' if worst is None else f'{worst[1]} ({fmt(worst[0])})'} | {note} |")
    out.append("")
    return out


def exclusion_section(result: dict) -> List[str]:
    chk = next((c for c in result["audit"]["checks"] if c["id"] == "store-family-held-out"), None)
    ex = ((chk or {}).get("details") or {}).get("exclusions") if isinstance(chk, dict) else None
    if chk is None:
        return []
    out = ["## Scenario exclusions", "", "Scenarios that do not apply to a generated store (cells that do not exist are not scored):", ""]
    if not ex:
        return out + ["none", ""]
    return out + ["| layout | scenario | reason |", "|---|---|---|"] + [f"| {e['layout']} | {e['id']} | {e['reason']} |" for e in ex] + [""]


def render(result: dict, run_info: Optional[dict] = None) -> str:
    out: List[str] = [f"# Positioning benchmark report: suite {result['suite']}", ""]
    out += banner(result)
    out += ["", "## Run identity", "",
            f"- origin: `{result['origin']}`, suite `{result['suite']}`",
            f"- corpus {result['corpus']['version']}, sha256 `{result['corpus']['sha256']}`",
            f"- simulator: simlab {result['simlab']['version']}",
            f"- replay binary: {result['replay']['binary']}, version {result['replay'].get('version') or 'not reported'}, sha256 `{result['replay']['sha256']}`"]
    if "provenance" in result["replay"]:
        out.append("- " + R.provenance_line(result["replay"]["provenance"]))
    out.append("- strategies: " + ", ".join(f"`{s['id']}` ({s['pipelineRevision']})" for s in result["strategies"]))
    if run_info:
        out.append(f"- runtime (measured on this machine): {run_info['wallSeconds']} s wall, {run_info['recordings']} recordings, "
                   f"generation {run_info['generateSeconds']} s, replay {run_info['replaySeconds']} s, {run_info['jobs']} job(s)")
    else:
        out.append("- runtime: not recorded (no run.json given)")
    rule = G.load_rule()["gated"]
    out += ["", "## Headline (worst family)", "",
            "Each cell is the worse of the `matched` and `mismatched` family value (95 % bootstrap interval), labelled \"worst family\". "
            "The family that was worse is named in brackets." if result["origin"] != "external" else
            "External data have no simulator family: every point is filed under the schema placeholder `mismatched` (estimator defaults not "
            "fitted on this dataset), so the values below are over all evaluation points; `seeds/cell` counts points.", "",
            "| strategy | seeds/cell | " + " | ".join(HEADLINE) + " |", "|---|---|" + "---|" * len(HEADLINE)]
    for info in result["strategies"]:
        aggs = _aggs(result, info["id"])
        fam = [aggs.get((None, f)) for f in ("matched", "mismatched")]
        fam = [a for a in fam if a]
        seeds = min((c["n"] for c in result["cells"] if c["strategy"] == info["id"]), default=0)
        cells = []
        for m in HEADLINE:
            cand = [(a["family"], a["metrics"].get(m)) for a in fam if a["metrics"].get(m, {}).get("value") is not None]
            if not cand:
                cells.append("n/a")
                continue
            higher_worse = WORSE.get(m, "higher") == "higher"
            name, s = (max if higher_worse else min)(cand, key=lambda c: c[1]["value"])
            cells.append(f"{stat(s)} ({name})")
        out.append(f"| {info['id']} | {seeds} | " + " | ".join(cells) + " |")
    out += ["", "Gated metrics and provisional tolerances: " + ", ".join(f"{k} {v['tolerance']:g}" for k, v in rule.items()) + ".", ""]
    out += archetype_sections(result)
    for info in result["strategies"]:
        aggs = _aggs(result, info["id"])
        out += [f"## Per scenario: {info['id']}", "",
                "Aisle shares (all four together): correct / wrong / undecided / failed. Calibration: expected calibration error with the "
                "number of eligible aisle reports; spread coverage with its count.", "",
                "| scenario | family | seeds | runs | aisle c / w / u / f | " + " | ".join(SCENARIO_COLS) + " | ECE (n) | spread coverage (n) |",
                "|---|---|---|---|---|" + "---|" * len(SCENARIO_COLS) + "---|---|"]
        for (scenario, family), a in sorted(((k, v) for k, v in aggs.items() if k[0]), key=lambda kv: kv[0][0]):
            fam_name = next((c["family"] for c in result["cells"] if c["strategy"] == info["id"] and c["scenario"] == scenario), "")
            mm = a["metrics"]
            shares = " / ".join(fmt(mm[k]["value"], 3) for k in ("aisleCorrect", "wrongAisle", "aisleUndecided", "aisleFailed"))
            n_cal, cov, cov_n = calibration_counts(result, info["id"], scenario)
            seeds = min(c["n"] for c in result["cells"] if c["strategy"] == info["id"] and c["scenario"] == scenario)
            out.append(f"| {scenario} | {fam_name} | {seeds} | {a['runs']} | {shares} | " +
                       " | ".join(stat(mm[k]) for k in SCENARIO_COLS) + f" | {fmt(mm['ece']['value'])} ({n_cal}) | {fmt(cov)} ({cov_n}) |")
        out.append("")
    if result.get("comparisons"):
        out += ["## Paired strategy differences", "", "Per-recording differences (b minus a) over identical recordings, 95 % bootstrap interval.", "",
                "| a | b | group | " + " | ".join(("failureRate", "aisleCorrect", "wrongAisle", "p90", "jumpRate")) + " |",
                "|---|---|---|" + "---|" * 5]
        for c in result["comparisons"]:
            group = c["scenario"] or f"family {c['family']}"
            out.append(f"| {c['a']} | {c['b']} | {group} | " + " | ".join(stat(c["metrics"].get(k)) for k in ("failureRate", "aisleCorrect", "wrongAisle", "p90", "jumpRate")) + " |")
        out.append("")
    out += exclusion_section(result)
    exploratory = [c for c in result["cells"] if c["exploratory"]]
    out += ["## Exploratory cells", ""]
    if exploratory:
        out += ["Cells with fewer than 10 seeds: intervals are exploratory only.", "", "| layout | scenario | world | strategy | seeds |", "|---|---|---|---|---|"]
        out += [f"| {c['layout']} | {c['scenario']} | {c['world']} | {c['strategy']} | {c['n']} |" for c in exploratory]
    else:
        out.append("none")
    out += ["", "## Audit", "", "| check | result | details |", "|---|---|---|"]
    for c in result["audit"]["checks"]:
        res = c.get("status") if "status" in c else ("passed" if c["passed"] else "FAILED")
        details = c.get("details")
        text = details if isinstance(details, str) else ", ".join(f"{k}={v}" for k, v in (details or {}).items() if k != "margins")
        out.append(f"| {c['id']} | {res} | {text[:300].replace('|', '/')} |")
    if result["origin"] == "external":
        out += ["", "A passing audit is necessary, not sufficient: the numbers above come from a public dataset (static points, Android "
                "receivers), not from the Indooro team's own measurements. Quote the label with every number.", ""]
    else:
        out += ["", "A passing audit is necessary, not sufficient: the numbers above are model predictions on synthetic recordings.", ""]
    return "\n".join(out)
