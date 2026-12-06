"""The sections of the report. Every figure and table is built through `provenance.figure` and `provenance.table`.

Reads only the result and the epoch data; no new metric and no new statistic is computed here except pooling of numbers
that the result already holds (calibration bins) and percentiles of pooled epoch errors (EP-09's `percentile7`).
"""
from __future__ import annotations

import math
import re
from typing import Dict, List, Optional, Sequence, Tuple

from .. import audit as A, replay_adapter as RA
from ..metrics import percentile7
from . import provenance as P, svg as S, tables as T
from .epochs import EpochData, OPEN_AREA
from .load import Loaded

SHARES = ("aisleCorrect", "wrongAisle", "aisleUndecided", "aisleFailed")
PCTS = (("p50", "P50"), ("p75", "P75"), ("p90", "P90"), ("p95", "P95"))
SUITE_TEXT = {"smoke": "smoke suite: not a score",
              "tuning": "tuning suite: parameters may have been tuned on it, not a score",
              "scoring": "scoring suite: the fixed corpus used for scoring"}
VERDICT_LINE = "This report shows one run. It contains no pass or fail verdict."
DIFF_METRICS = ("failureRate", "aisleCorrect", "wrongAisle", "p90", "jumpRate")
MIN_CAL_N = 30


def anchor(text: str) -> str:
    return re.sub(r"[^A-Za-z0-9_-]+", "-", text).strip("-") or "x"


def _h(level: int, text: str, ident: str = "") -> str:
    return f'<h{level}{f" id={chr(34)}{P.esc(ident)}{chr(34)}" if ident else ""}>{P.esc(text)}</h{level}>'


def _fig(svg_markup: str, caption: str, prov: P.Provenance, fig_id: str, table_caption: str, header: Sequence[str],
         rows: Sequence[Sequence[object]], table_id: str) -> str:
    return (P.figure(svg_markup, caption, prov, fig_id) + "\n<details open><summary>Data of the figure</summary>\n"
            + T.data_table(table_caption, header, rows, prov, table_id) + "\n</details>")


def _note(text: str) -> str:
    return f'<p class="note">{P.esc(text)}</p>'


def _agg(doc: dict, sid: str, scenario: Optional[str] = None, family: Optional[str] = None) -> Optional[dict]:
    for a in doc["aggregates"]:
        if a["strategy"] == sid and a["scenario"] == scenario and a["family"] == family:
            return a
    return None


def _seeds(doc: dict, sid: str, scenario: Optional[str] = None, family: Optional[str] = None) -> int:
    ns = [c["n"] for c in doc["cells"] if c["strategy"] == sid and (scenario is None or c["scenario"] == scenario)
          and (family is None or c["family"] == family)]
    return min(ns) if ns else 0


def _families(doc: dict) -> List[str]:
    return sorted({c["family"] for c in doc["cells"]})


def _mv(agg: Optional[dict], key: str) -> Optional[dict]:
    return agg["metrics"].get(key) if agg else None


def _val(agg: Optional[dict], key: str) -> Optional[float]:
    s = _mv(agg, key)
    return s.get("value") if s else None


def _interval(agg: Optional[dict], key: str) -> Tuple[Optional[float], Optional[float]]:
    s = _mv(agg, key)
    if not s or s.get("value") is None:
        return None, None
    lo, hi = s["ci95"]
    return lo, hi


# 1 banner ---------------------------------------------------------------------------------------------------------------
def banner(ld: Loaded, title: str) -> str:
    doc, prov = ld.doc, ld.prov
    checks = doc["audit"]["checks"]
    failed = [c["id"] for c in checks if c.get("passed") is False]
    out = ['<section id="sec-banner" class="banner">', f"<h1>{P.esc(title)}</h1>",
           f'<p class="origin">{P.badge(prov)} <strong>{P.esc(prov.label_text)}</strong>'
           + (f" {P.esc(P.SIMULATED_DE)}" if prov.origin == "simulated" else "") + "</p>"]
    if doc["label"] != prov.label_text:
        out.append(f'<p>Label in the result: {P.esc(doc["label"])}</p>')
        if prov.word not in doc["label"].upper():
            out.append(f'<p class="warn">Warning: the label in the result does not name its origin ({P.esc(prov.origin)}); '
                       f"the origin text above comes from the origin field.</p>")
    if failed:
        out.append(f'<p class="alarm">AUDIT FAILED: {P.esc(", ".join(failed))}</p>')
    out.append(f"<p>{P.esc(A.summary(checks))}</p>")
    suite = doc["suite"]
    out.append(f'<p>{P.esc(SUITE_TEXT.get(suite, f"suite {suite}"))}</p>')
    seeds = [c["n"] for c in doc["cells"]]
    seed_text = "n/a" if not seeds else (str(min(seeds)) if min(seeds) == max(seeds) else f"{min(seeds)} to {max(seeds)}")
    r = doc["replay"]
    out.append("<dl>"
               f"<dt>Suite</dt><dd>{P.esc(suite)}</dd>"
               f"<dt>Corpus</dt><dd>version {P.esc(doc['corpus']['version'])}, sha256 <code>{P.esc(doc['corpus']['sha256'])}</code></dd>"
               f"<dt>Simulator and tools</dt><dd>simlab {P.esc(doc['simlab']['version'])}</dd>"
               f"<dt>Replay binary</dt><dd>{P.esc(r['binary'])}, version {P.esc(r.get('version') or 'not reported')}, "
               f"sha256 <code>{P.esc(r['sha256'])}</code></dd>"
               f"<dt>Seeds per cell</dt><dd>{P.esc(seed_text)}</dd></dl>")
    out.append(f"<p><strong>{P.esc(VERDICT_LINE)}</strong></p></section>")
    return "\n".join(out)


# 2 headline -------------------------------------------------------------------------------------------------------------
def headline(ld: Loaded) -> str:
    doc, prov = ld.doc, ld.prov
    out = ['<section id="sec-headline">', _h(2, "Headline: aisle shares, failures and error per strategy")]
    keys = [(sid, fam) for sid in ld.strategy_ids for fam in _families(doc) if _agg(doc, sid, family=fam)]
    rows = [(sid, fam, _seeds(doc, sid, family=fam)) + tuple(T.stat_text(_mv(_agg(doc, sid, family=fam), k)) for k in SHARES)
            for sid, fam in keys]
    bars = [(f"{sid} / {fam}", [_val(_agg(doc, sid, family=fam), k) for k in SHARES], f"n={_seeds(doc, sid, family=fam)}") for sid, fam in keys]
    out.append(_fig(S.stacked_bar(bars, prov, "Aisle shares per strategy and family", "f1"),
                    "The four aisle shares of every strategy and family, always together (fixed order: correct, wrong, undecided, failed). "
                    "n is the number of seeds per cell.", prov, "f1-shares", "Aisle shares with 95 percent intervals (n = seeds)",
                    ("strategy", "family", "seeds", *SHARES), rows, "t-headline"))
    legend = [(ld.style[s], s) for s in ld.strategy_ids]
    for fig_id, tid, metrics, label, fmt, unit, xlabel in (
            ("f1b-rates", "t-rates", (("failureRate", "failure rate"), ("jumpRate", "jump rate")), "rate", T.share, "share of epochs or epoch pairs", "share"),
            ("f1c-errors", "t-errors", (("p90", "P90 error (m)"), ("p95", "P95 error (m)")), "metres", T.metres, "metres", "error in metres")):
        prow, trows = [], []
        for key, name in metrics:
            for fam in _families(doc):
                items = []
                for sid in ld.strategy_ids:
                    a = _agg(doc, sid, family=fam)
                    lo, hi = _interval(a, key)
                    v = _val(a, key)
                    items.append(S.Item(ld.style[sid], v, lo, hi, False, "" if v is not None else "n/a"))
                    trows.append((sid, fam, name, T.stat_text(_mv(a, key), fmt)))
                prow.append((f"{name} / {fam}", items))
        out.append(_fig(S.dot_plot(prow, prov, f"{label} per strategy and family", fig_id, xlabel, legend, xmin=0.0),
                        f"Point and 95 percent interval over seeds ({label}, per strategy and family).", prov, fig_id,
                        f"{label} with 95 percent intervals", ("strategy", "family", "metric", "value [95 percent interval] (n = seeds)"),
                        trows, tid))
    out.append("<h3>Per scenario</h3>")
    rows = []
    for sid in ld.strategy_ids:
        for scen in sorted({c["scenario"] for c in doc["cells"] if c["strategy"] == sid}):
            a = _agg(doc, sid, scenario=scen)
            fam = next((c["family"] for c in doc["cells"] if c["strategy"] == sid and c["scenario"] == scen), "")
            rows.append((sid, scen, fam, _seeds(doc, sid, scenario=scen)) + tuple(T.stat_text(_mv(a, k)) for k in SHARES)
                        + (T.stat_text(_mv(a, "failureRate")), T.stat_text(_mv(a, "p90"), T.metres), T.stat_text(_mv(a, "p95"), T.metres),
                           T.stat_text(_mv(a, "jumpRate"))))
    out.append(T.data_table("Per scenario: all four aisle shares together, with seeds", ("strategy", "scenario", "family", "seeds", *SHARES,
                            "failureRate", "p90 (m)", "p95 (m)", "jumpRate"), rows, prov, "t-scenarios"))
    out.append("</section>")
    return "\n".join(out)


# 3 differences ----------------------------------------------------------------------------------------------------------
def differences(ld: Loaded) -> str:
    doc, prov = ld.doc, ld.prov
    out = ['<section id="sec-differences">', _h(2, "Strategy differences (paired)")]
    comps = doc.get("comparisons") or []
    if not comps:
        out += [_note("No paired differences: the result holds a single strategy."), "</section>"]
        return "\n".join(out)
    out.append(_note("Difference b minus a over identical recordings, 95 percent bootstrap interval. A hollow marker means the interval "
                     "contains zero: no clear difference."))
    trows = []
    for c in comps:
        group = c.get("scenario") or f"family {c.get('family')}"
        for m in DIFF_METRICS:
            s = c["metrics"].get(m)
            trows.append((f"{c['b']} minus {c['a']}", group, m, T.stat_text(s, T.metres if m == "p90" else T.share), T.difference_rule(s)))
    header = ("pair", "group", "metric", "difference [95 percent interval] (n = seeds)", "reading")
    for fig_id, metrics, xlabel, title in (("f4a-differences-shares", ("aisleCorrect", "wrongAisle"), "difference of share (b minus a)", "Paired differences of aisle shares"),
                                           ("f4b-differences-p90", ("p90",), "difference in metres (b minus a)", "Paired differences of P90 error")):
        rows = []
        for c in comps:
            group = c.get("scenario") or f"family {c.get('family')}"
            items = []
            for m in metrics:
                s = c["metrics"].get(m)
                lo, hi = (s["ci95"] if s and s.get("value") is not None else (None, None))
                v = s.get("value") if s else None
                items.append(S.Item(ld.style.get(c["b"], 0), v, lo, hi, T.interval_contains_zero(s), "" if v is not None else "n/a"))
            rows.append((f"{group} ({'/'.join(metrics)})", items))
        sel = [r for r in trows if r[2] in metrics]
        out.append(_fig(S.dot_plot(rows, prov, title, fig_id, xlabel, [(ld.style.get(c, 0), c) for c in sorted({x['b'] for x in comps})], zero_line=True),
                        title + ": point and 95 percent interval; hollow means no clear difference.", prov, fig_id, title, header, sel,
                        "t-" + fig_id.split("-")[0]))
    out.append(T.data_table("All paired differences", header, trows, prov, "t-differences"))
    out.append("</section>")
    return "\n".join(out)


# 4 error distribution and zones -----------------------------------------------------------------------------------------
def _quantile_points(errors: Sequence[float]) -> List[Tuple[float, float]]:
    return [(float(percentile7(errors, q / 2.0)), q / 200.0) for q in range(0, 201)]


def distribution(ld: Loaded, data: Optional[EpochData], notes: Sequence[str]) -> str:
    doc, prov = ld.doc, ld.prov
    out = ['<section id="sec-distribution">', _h(2, "Error distribution and zones")]
    for n in notes:
        out.append(f'<p class="warn">{P.esc(n)}</p>')
    legend = [(ld.style[s], s) for s in ld.strategy_ids]
    if data is None:
        out.append(_note("The error CDF and the zone view need the per-epoch files of `simlab benchmark run --keep-replay DIR` "
                         "and `--replay-dir DIR`. Without them only the percentile markers from the aggregates are shown. "
                         "Four points do not define a curve, so no line joins them."))
        prow, trows = [], []
        for fam in _families(doc):
            for key, name in PCTS:
                items = []
                for sid in ld.strategy_ids:
                    a = _agg(doc, sid, family=fam)
                    lo, hi = _interval(a, key)
                    v = _val(a, key)
                    items.append(S.Item(ld.style[sid], v, lo, hi, False, "" if v is not None else "n/a"))
                    trows.append((sid, fam, name, T.stat_text(_mv(a, key), T.metres)))
                prow.append((f"{name} / {fam}", items))
        out.append(_fig(S.dot_plot(prow, prov, "Error percentiles per strategy and family", "f2b", "error in metres", legend, xmin=0.0),
                        "Percentile markers with 95 percent intervals (no connecting line).", prov, "f2b-markers",
                        "Error percentiles with 95 percent intervals", ("strategy", "family", "percentile", "metres [95 percent interval] (n = seeds)"),
                        trows, "t-markers"))
        out.append("</section>")
        return "\n".join(out)
    xmax = 1.0
    series, trows = [], []
    for sid in ld.strategy_ids:
        errs = data.errors.get(sid, [])
        total, failed = data.total.get(sid, 0), data.failed.get(sid, 0)
        if errs:
            xmax = max(xmax, float(math.ceil(percentile7(errs, 99.0))))
            series.append((sid, ld.style[sid], _quantile_points(errs)))
        pct = [T.metres(percentile7(errs, q)) for _, q in (("p50", 50.0), ("p75", 75.0), ("p90", 90.0), ("p95", 95.0))]
        trows.append((sid, total, len(errs), failed, f"{(failed / total if total else 0.0):.4f}", *pct) if errs else
                     (sid, total, 0, failed, f"{(failed / total if total else 0.0):.4f}", "no estimate in any epoch", "", "", ""))
    out.append(_fig(S.step_curve(series, prov, "Error CDF per strategy", "f2a", "error in metres (x axis ends at the pooled 99th percentile)", xmax),
                    "Cumulative distribution of the position error over all pooled epochs with an estimate "
                    f"({data.runs_used} of {data.runs_total} runs).", prov, "f2a-cdf", "Pooled epochs behind the CDF",
                    ("strategy", "epochs", "with estimate (in the curve)", "without estimate (not in the curve)", "share without estimate",
                     "P50 (m)", "P75 (m)", "P90 (m)", "P95 (m)"), trows, "t-cdf"))
    out.append(_note("Epochs without an estimate are not in this curve (one curve per strategy); their number and share are in the table. "
                     "Epochs are pooled over seeds, scenarios and worlds; they are strongly autocorrelated within a walk."))
    out.append(_h(3, "Error per zone"))
    out.append(_note("Zone = truth aisle segment; open area = no aisle at the truth position. Zone ids are comparable only inside one layout, "
                     "so there is one panel per layout. Marker = median error, whisker end = P90 error. No interval is drawn: epochs of one walk are "
                     f"strongly autocorrelated. Zones with fewer than {T.MIN_ZONE_EPOCHS} epochs are shown as insufficient data, never as zero."))
    for layout in sorted(data.zones):
        zones = data.zones[layout]
        order = sorted(zones, key=lambda z: (z != OPEN_AREA, z))
        prow, trows = [], []
        for z in order:
            items = []
            for sid in ld.strategy_ids:
                st = zones[z].get(sid)
                if st is None or st.insufficient or st.median is None:
                    n = st.n if st else 0
                    items.append(S.Item(ld.style[sid], None, note=T.insufficient(n)))
                    trows.append((z, sid, st.n if st else 0, st.failed if st else 0, T.insufficient(n), "", ""))
                else:
                    items.append(S.Item(ld.style[sid], st.median, st.median, st.p90))
                    trows.append((z, sid, st.n, st.failed, "", T.metres(st.median), T.metres(st.p90)))
            prow.append((z, items))
        fid = "f3-zones-" + anchor(layout)
        out.append(_fig(S.dot_plot(prow, prov, f"Error per zone, layout {layout}", fid, "error in metres (marker: median, whisker end: P90)", legend, xmin=0.0),
                        f"Median and P90 error per zone, layout {layout}.", prov, fid, f"Error per zone, layout {layout}",
                        ("zone", "strategy", "epochs with estimate", "epochs without estimate", "status", "median (m)", "P90 (m)"), trows,
                        "t-" + fid))
    out.append("</section>")
    return "\n".join(out)


# 5 calibration ----------------------------------------------------------------------------------------------------------
def calibration(ld: Loaded) -> str:
    doc, prov = ld.doc, ld.prov
    out = ['<section id="sec-calibration">', _h(2, "Calibration of the aisle probability")]
    pooled: Dict[str, Dict[int, List[float]]] = {}
    for c in doc["cells"]:
        for r in c["runs"]:
            for b in ((r["metrics"].get("calibration") or {}).get("aisleBins") or []):
                acc = pooled.setdefault(c["strategy"], {}).setdefault(int(b["bin"]), [0.0, 0.0, 0.0])
                acc[0] += b["n"]
                acc[1] += b["n"] * b["observed"]
                acc[2] += b["n"] * b["meanProbability"]
    if not pooled:
        out += [_note("No run reported an aisle probability, so there is no calibration figure."), "</section>"]
        return "\n".join(out)
    series, trows = [], []
    for sid in ld.strategy_ids:
        bins = pooled.get(sid)
        if not bins:
            continue
        pts = []
        for b in sorted(bins):
            n, obs, mp = bins[b]
            pts.append((mp / n, obs / n, int(n)))
            trows.append((sid, f"{b / 10:.1f}", int(n), T.share(mp / n), T.share(obs / n), f"fewer than {MIN_CAL_N} epochs" if n < MIN_CAL_N else ""))
        series.append((sid, ld.style[sid], pts))
    out.append(_fig(S.reliability(series, prov, "Calibration of the aisle probability", "f5", MIN_CAL_N),
                    "Mean reported probability against observed correctness per bin of 0.1, pooled over all runs of the strategy; "
                    f"hollow markers have fewer than {MIN_CAL_N} epochs.", prov, "f5-calibration", "Calibration bins",
                    ("strategy", "bin from", "epochs", "mean probability", "observed share correct", "remark"), trows, "t-calibration"))
    out.append("</section>")
    return "\n".join(out)


# 6 exploratory, warnings, audit -----------------------------------------------------------------------------------------
def exploratory(ld: Loaded) -> str:
    doc, prov = ld.doc, ld.prov
    out = ['<section id="exploratory">', _h(2, "Exploratory cells, warnings and audit")]
    cells = [c for c in doc["cells"] if c["exploratory"]]
    if cells:
        out.append(_note("Cells with fewer than 10 seeds: their intervals are exploratory only."))
        out.append(T.data_table("Exploratory cells", ("layout", "scenario", "world", "strategy", "seeds"),
                                [(c["layout"], c["scenario"], c["world"], c["strategy"], c["n"]) for c in cells], prov, "t-exploratory"))
    else:
        out.append(_note("No exploratory cells: every cell has at least 10 seeds."))
    warnings = doc.get("warnings") or []
    out.append(_h(3, "Warnings of the result"))
    out.append("<ul>" + "".join(f"<li>{P.esc(w)}</li>" for w in warnings) + "</ul>" if warnings else _note("none"))
    rows = []
    for c in doc["audit"]["checks"]:
        res = c["status"] if "status" in c else ("passed" if c.get("passed") else "FAILED")
        d = c.get("details")
        text = d if isinstance(d, str) else ", ".join(f"{k}={v}" for k, v in (d or {}).items() if k != "margins")
        rows.append((c["id"], res, text[:300]))
    out.append(T.data_table("Audit checks stored in the result", ("check", "result", "details"), rows, prov, "t-audit"))
    out.append(_note("A passing audit is necessary, not sufficient."))
    out.append("</section>")
    return "\n".join(out)


# 7 identity and limits ---------------------------------------------------------------------------------------------------
LIMITS = {
    "simulated": ("No statement about the real store: every number is a model prediction on synthetic recordings.",
                  "The simulator and the estimators come from the same team; agreement with the simulator's model is not accuracy in a store.",),
    "external": ("No statement about the real store: the numbers come from a public dataset recorded by others, with their receivers and their site.",
                 "Static points of the dataset are resampled; the temporal correlation of the original recording is lost.",),
    "measured": ("This tool does not verify how the data was recorded; the origin is taken from the input file.",
                 "A measured result is only as good as the recording protocol behind it.",),
}


def identity_and_limits(ld: Loaded, run_json: Optional[dict]) -> str:
    doc, prov = ld.doc, ld.prov
    out = ['<section id="sec-identity">', _h(2, "Run identity")]
    rows = [("origin", doc["origin"]), ("suite", doc["suite"]), ("corpus version", doc["corpus"]["version"]),
            ("corpus sha256", doc["corpus"]["sha256"]), ("simlab", doc["simlab"]["version"]),
            ("replay binary", f"{doc['replay']['binary']} {doc['replay'].get('version') or 'version not reported'}"),
            ("replay sha256", doc["replay"]["sha256"])]
    if "provenance" in doc["replay"]:
        rows.append(("replay provenance", RA.provenance_line(doc["replay"]["provenance"]).removeprefix("replay provenance: ")))
    for s in doc["strategies"]:
        rows.append((f"strategy {s['id']}", f"pipeline revision {s['pipelineRevision']}, config sha256 {s['configSha256'][:12]}"))
    if run_json:
        rows.append(("job run time (wall clock of this job, not a positioning result)",
                     f"{run_json.get('wallSeconds', 'n/a')} s for {run_json.get('recordings', 'n/a')} recordings with {run_json.get('jobs', 'n/a')} job(s); "
                     f"generation {run_json.get('generateSeconds', 'n/a')} s, replay {run_json.get('replaySeconds', 'n/a')} s"))
    else:
        rows.append(("job run time", "not provided (no run.json given)"))
    out.append(T.data_table("Run identity", ("item", "value"), rows, prov, "t-identity"))
    if run_json:
        out.append(_note("Run times describe the benchmark job on the machine that ran it; they are not positioning results."))
    out += ['</section>', '<section id="sec-limits">', _h(2, "What this report does not show"), "<ul>"]
    items = list(LIMITS[prov.origin]) + [
        "Zones are per layout; zone ids of different layouts are not comparable.",
        "Epochs of one walk are strongly autocorrelated; intervals are over seeds, not over epochs.",
        {"smoke": "This is the smoke suite: a quick check on a small corpus, not a score.",
         "tuning": "This is the tuning suite: parameters may have been tuned on it, so it is not a score.",
         "scoring": "This is the scoring suite; a score is still a number on this corpus only."}.get(doc["suite"], f"Suite: {doc['suite']}."),
        "No pass or fail verdict, no target and no comparison with a baseline: the regression gate is a separate command (`simlab benchmark check`).",
    ]
    out += [f"<li>{P.esc(i)}</li>" for i in items] + ["</ul>", "</section>"]
    return "\n".join(out)
