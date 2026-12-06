"""Calibration report `indooro-model-calibration/1` (design D4). EXTERNAL data in, a comparison out; defaults are never changed.

`load`, `crossing` and `fit_model` were moved here unchanged from `experiments/uji_library.py` (task 4.1) so that the sprint
figures and this report use one implementation. scipy is imported lazily (extra `proto` or `experiments`); the rest of the
package and the `simlab` CLI work without it.

Leakage rule: every parameter that is compared with a simulator default, and every detection-rate parameter an estimator may
use (`p_det_strong`), is fitted on the UJI calibration campaign (digit `3`) only. Evaluation units (campaign `2`) are never an
input of any fitted number in this module. Pooled descriptive statistics are labelled `descriptive` and are not estimator inputs.
"""
from __future__ import annotations

import json
import math
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

import numpy as np

from . import DatasetError, EXIT_INVALID, fetch, registry
from .. import __version__, params
from .adapters import pascacio, uci, uji
from .convert import DEFAULT_DATA_ROOT, LABEL, RSSI_MAX, RSSI_MIN

NOT_HEARD = uji.NOT_HEARD
PHONES = uji.PHONES
FIT_CAMPAIGN, TEST_CAMPAIGN = "3", "2"
SCHEMA_ID = "indooro-model-calibration/1"
DIST_EDGES = np.array([0, 2, 4, 6, 8, 10, 12, 16])


# ----------------------------------------------------------------------------------------- moved library code (task 4.1)

def load(data: Path):
    """UJI library zone as numpy arrays: ids (strings), crd, rss (NaN = not heard), beacon xy, obstacle rectangles."""
    raw = uji.read_raw(Path(data))
    rss = raw["rss"].copy()
    rss[rss == NOT_HEARD] = np.nan
    return np.array(raw["ids"], dtype=object), raw["crd"], rss, np.array([[x, y] for _, x, y in raw["dep"]]), np.array(raw["rects"])


def crossing(p, b, rects, step=0.05):
    """(number of shelves crossed, metres inside shelves) on the straight line p-b. Pillars ignored."""
    d = np.hypot(*(b - p))
    n = max(2, int(d / step))
    t = (np.arange(1, n) / n)[:, None]
    pts = p + (b - p) * t
    count, inside = 0, np.zeros(len(pts), bool)
    for x0, y0, x1, y1, typ in rects:
        if typ != 1:
            continue
        m = (pts[:, 0] >= x0) & (pts[:, 0] <= x1) & (pts[:, 1] >= y0) & (pts[:, 1] <= y1)
        if m.any():
            count += 1
            inside |= m
    return count, inside.sum() * d / n


def fit_model(d, k, z, heard, phone_idx, n_phones, thr=-100.0, use_shelf=True, truncated=True):
    """z = p1m - 10 n log10(d) - a*k + off[phone] + N(0, s), fitted on detected samples only.

    `truncated`: maximum likelihood for a normal distribution truncated below at `thr` (a sample
    exists only when it was above the receiver threshold). Without it: ordinary least squares on
    detected samples, which is biased towards loud values at long range. Non-detections are NOT
    used: in this dataset most of them are scan-timing losses, not threshold effects (strong
    beacons are missed too), so a censored (Tobit) model is wrong here.
    """
    from scipy.optimize import minimize
    from scipy.special import log_ndtr
    ld = np.log10(np.maximum(d, 0.3))[heard]
    kk, zz, pi = k[heard], z[heard], phone_idx[heard]

    def unpack(th):
        p1m, n, a, ls = th[:4]
        off = np.concatenate([[0.0], th[4:]])
        return p1m, n, (a if use_shelf else 0.0), np.exp(ls), off

    def nll(th):
        p1m, n, a, s, off = unpack(th)
        mu = p1m - 10 * n * ld - a * kk + off[pi]
        ll = -0.5 * ((zz - mu) / s) ** 2 - np.log(s)
        if truncated:
            ll = ll - log_ndtr((mu - thr) / s)
        return -ll.sum()
    th0 = np.concatenate([[-70, 2.0, 2.0, np.log(6.0)], np.zeros(n_phones - 1)])
    res = minimize(nll, th0, method="L-BFGS-B")
    p1m, n, a, s, off = unpack(res.x)
    return {"p1m": float(p1m), "n": float(n), "shelf_db": float(a), "sigma": float(s), "phone_offsets": off.tolist(),
            "samples": int(heard.sum())}


# ----------------------------------------------------------------------------------------------------------- UJI geometry

class Geometry:
    """Per fingerprint row and beacon: distance, shelves crossed, metres inside shelves, heard flag, phone index."""

    def __init__(self, ids, crd, rss, beacons, rects):
        self.ids, self.rss = ids, rss
        self.phone = np.array([i[0] for i in ids])
        self.camp = np.array([i[2] for i in ids])
        pts, inv = np.unique(crd, axis=0, return_inverse=True)
        inv = inv.reshape(-1)
        self.pts, self.inv, self.nB = pts, inv, len(beacons)
        D = np.hypot(pts[:, None, 0] - beacons[None, :, 0], pts[:, None, 1] - beacons[None, :, 1])
        K, L = np.zeros_like(D), np.zeros_like(D)
        for i, p in enumerate(pts):
            for j, b in enumerate(beacons):
                K[i, j], L[i, j] = crossing(p, b, rects)
        self.d, self.k, self.l = D[inv], K[inv], L[inv]
        self.heard = ~np.isnan(rss)
        self.pidx = np.repeat((self.phone.astype(int) - 1)[:, None], self.nB, axis=1)

    def mask(self, campaign: str) -> np.ndarray:
        return self.camp == campaign


def _fit(g: Geometry, rows: np.ndarray, **kw):
    f = lambda a: a[rows].ravel()
    return fit_model(f(g.d), f(g.k), np.nan_to_num(g.rss[rows]).ravel(), f(g.heard), f(g.pidx), 3, **kw)


def _pct(vals, q):
    return float(np.percentile(vals, q))


def _interval(vals) -> Tuple[float, float]:
    return _pct(vals, 2.5), _pct(vals, 97.5)


def _p_det_strong(g: Geometry, rows: np.ndarray) -> Tuple[float, int]:
    sel = (g.d[rows] < 3) & (g.k[rows] == 0)
    return (float(g.heard[rows][sel].mean()) if sel.any() else float("nan")), int(sel.sum())


def fit_report(g: Geometry, n_boot: int, seed: int) -> Dict[str, Any]:
    """Everything fitted on the calibration campaign only (`FIT_CAMPAIGN`)."""
    rng = np.random.default_rng(seed)
    cal = g.mask(FIT_CAMPAIGN)
    rows = np.where(cal)[0]
    if rows.size == 0:
        raise DatasetError("E_NO_CALIBRATION_UNITS", f"no fingerprint of campaign {FIT_CAMPAIGN} (calibration)", EXIT_INVALID)
    main = _fit(g, rows)
    pdet, pdet_n = _p_det_strong(g, rows)
    cal_pts = np.unique(g.inv[rows])
    boot, boot_pdet = [], []
    for _ in range(n_boot):
        sel = rng.choice(cal_pts, len(cal_pts))
        m = np.concatenate([rows[g.inv[rows] == s] for s in sel])
        boot.append(_fit(g, m))
        boot_pdet.append(_p_det_strong(g, m)[0])
    ci = lambda key: _interval([b[key] for b in boot]) if boot else (math.nan, math.nan)
    offs = [_interval([b["phone_offsets"][i] for b in boot]) if boot else (math.nan, math.nan) for i in range(3)]
    # mean metres inside shelves per crossing: converts the simulator's dB-per-metre model into dB per crossed shelf
    cross = g.k[rows][g.k[rows] > 0]
    metres = g.l[rows][g.k[rows] > 0]
    per_cross_m = float(metres.sum() / cross.sum()) if cross.sum() > 0 else float("nan")
    mu_params = {"p1m": main["p1m"], "n": main["n"], "shelf_db": main["shelf_db"], "sigma": main["sigma"]}
    res = _residuals(g, rows, main)
    return {"main": main, "ci": {k: ci(k) for k in ("p1m", "n", "shelf_db", "sigma")}, "phone_ci": offs,
            "pDetStrong": pdet, "pDetStrongN": pdet_n, "pDetCi": _interval(boot_pdet) if boot_pdet else (math.nan, math.nan),
            "metresPerCrossing": per_cross_m, "residuals": res, "points": int(cal_pts.size), "boot": len(boot), "params": mu_params}


def _residuals(g: Geometry, rows, fit) -> Dict[str, Any]:
    h = g.heard[rows]
    mu = (fit["p1m"] - 10 * fit["n"] * np.log10(np.maximum(g.d[rows], 0.3)) - fit["shelf_db"] * g.k[rows]
          + np.array(fit["phone_offsets"])[g.pidx[rows]])
    r = (g.rss[rows] - mu)[h]
    if r.size == 0:
        return {"samples": 0}
    return {"samples": int(r.size), "mean": float(r.mean()), "std": float(r.std()), "p5": _pct(r, 5), "p50": _pct(r, 50), "p95": _pct(r, 95)}


def detection_tables(g: Geometry, rows: np.ndarray) -> Dict[str, Any]:
    d, k, h = g.d[rows], g.k[rows], g.heard[rows]
    by_dist = []
    for i in range(len(DIST_EDGES) - 1):
        m = (d >= DIST_EDGES[i]) & (d < DIST_EDGES[i + 1])
        los, nlos = m & (k == 0), m & (k > 0)
        by_dist.append({"fromM": float(DIST_EDGES[i]), "toM": float(DIST_EDGES[i + 1]),
                        "los": float(h[los].mean()) if los.any() else None, "losN": int(los.sum()),
                        "nlos": float(h[nlos].mean()) if nlos.any() else None, "nlosN": int(nlos.sum())})
    by_k = [{"shelvesCrossed": int(c), "samples": int((k == c).sum()), "detectRate": float(h[k == c].mean())}
            for c in range(0, 8) if (k == c).sum() > 0]
    return {"byDistance": by_dist, "byShelvesCrossed": by_k}


def static_std(g: Geometry) -> Dict[str, Any]:
    """Standard deviation over the repeats at one point (>= 6 detections), per (phone, point, beacon); descriptive, all campaigns."""
    per_point: Dict[int, List[float]] = {}
    for ph in sorted(set(g.phone)):
        for pi in np.unique(g.inv):
            m = (g.phone == ph) & (g.inv == pi)
            if not m.any():
                continue
            r = g.rss[m]
            cnt = (~np.isnan(r)).sum(axis=0)
            ok = cnt >= 6
            if ok.any():
                sd = np.nanstd(r[:, ok], axis=0, ddof=1)
                per_point.setdefault(int(pi), []).extend(sd[~np.isnan(sd)].tolist())
    allv = np.array([v for vs in per_point.values() for v in vs])
    by_point = [{"point": p, "campaign": str(g.camp[g.inv == p][0]), "x": float(g.pts[p][0]), "y": float(g.pts[p][1]),
                 "median": float(np.median(v)), "groups": len(v)} for p, v in sorted(per_point.items()) if v]
    out = {"descriptive": True, "note": "pooled over both campaigns; never an estimator input", "groups": int(allv.size), "byPoint": by_point}
    if allv.size:
        out.update({"median": float(np.median(allv)), "p25": _pct(allv, 25), "p75": _pct(allv, 75), "p90": _pct(allv, 90)})
    return out


# ------------------------------------------------------------------------------------------------------------ reports

def _row(name: str, default: float, lo: float, hi: float, est: float, unit: str, note: str) -> Dict[str, Any]:
    ok = not (math.isnan(lo) or math.isnan(hi))
    verdict = "inside" if ok and lo <= default <= hi else "outside"
    return {"parameter": name, "simulatorDefault": round(float(default), 4), "fittedEstimate": round(float(est), 4),
            "fittedLow": round(float(lo), 4), "fittedHigh": round(float(hi), 4), "unit": unit, "verdict": verdict, "note": note}


def comparison_table(fr: Dict[str, Any]) -> List[Dict[str, Any]]:
    sp = params.SignalParams()
    main, ci = fr["main"], fr["ci"]
    total_default = math.sqrt(sp.sigma_shadow_db ** 2 + sp.sigma_fast_db ** 2)
    no_shelf = math.isnan(fr["metresPerCrossing"])
    per_cross_default = sp.shelf_loss_db if no_shelf else sp.shelf_loss_db_per_m * fr["metresPerCrossing"]
    offs = [fr["phone_ci"][1], fr["phone_ci"][2]]
    lo = min(o[0] for o in offs)
    hi = max(o[1] for o in offs)
    off_est = float(np.mean([abs(o) for o in main["phone_offsets"][1:]]))
    loss_lo, loss_hi = 1.0 - fr["pDetCi"][1], 1.0 - fr["pDetCi"][0]
    return [
        _row("p1m_dbm", sp.p1m_dbm, ci["p1m"][0], ci["p1m"][1], main["p1m"], "dBm", "RSSI at 1 m; Android receivers, library, -12 dBm transmitters"),
        _row("path_loss_n", sp.path_loss_n, ci["n"][0], ci["n"][1], main["n"], "1", "path-loss exponent, line of sight and shelves"),
        _row("shelf_loss_per_crossing_db", per_cross_default, ci["shelf_db"][0], ci["shelf_db"][1], main["shelf_db"], "dB",
             ("no shelf crossing in the calibration geometry: simulator default = shelf_loss_db (count model), fitted value is not identified" if no_shelf else
              f"simulator default = shelf_loss_db_per_m x {fr['metresPerCrossing']:.3f} m of shelf per crossing (mean over the calibration geometry); fitted = loss per crossed shelf")),
        _row("total_residual_sigma_db", total_default, ci["sigma"][0], ci["sigma"][1], main["sigma"], "dB",
             "simulator default = sqrt(sigma_shadow_db^2 + sigma_fast_db^2); fitted = residual sigma of the truncated fit"),
        _row("loss_base", sp.loss_base, loss_lo, loss_hi, 1.0 - fr["pDetStrong"], "1",
             f"packet loss for strong line-of-sight beacons (< 3 m, no shelf) = 1 - detection rate, n = {fr['pDetStrongN']}; scan timing losses of a phone, not only radio loss"),
        _row("device_offset_db", sp.device_offset_db, lo, hi, off_est, "dB",
             "fitted: offsets of the other two phones relative to phone 1 (hull of the two 95 % intervals); the simulator uses one absolute offset per run, so only the spread is comparable"),
    ]


def caveats(entry: Dict[str, Any], extra: Optional[List[str]] = None) -> List[str]:
    out = [f"Receiver: {entry['receiver']}. Not an iPhone; CoreLocation behaviour is not represented.",
           f"Environment: {entry['environment']}. Not a supermarket.", f"Data is static ({entry['motion']}); no walking."]
    out += entry["mappingLimits"] + (extra or [])
    out.append("Parameter proposals are text only. The simulator defaults (params.py) and MODEL.md are changed only by a reviewed edit citing this report.")
    return out


def _header(entry: Dict[str, Any], what: str) -> Dict[str, Any]:
    return {"schema": SCHEMA_ID, "origin": "external", "label": LABEL, "tool": f"indooro-sim-lab-{__version__}", "report": what,
            "dataset": {"id": entry["id"], "doi": entry["doi"], "licence": entry["licence"]["id"], "citation": entry["citation"],
                        "receiver": entry["receiver"]}}


def calibrate_uji(entry: Dict[str, Any], data: Path, n_boot: int = 100, seed: int = 20261205) -> Dict[str, Any]:
    ids, crd, rss, beacons, rects = load(data)
    g = Geometry(ids, crd, rss, beacons, rects)
    fr = fit_report(g, n_boot, seed)
    cal_rows = np.where(g.mask(FIT_CAMPAIGN))[0]
    rep = _header(entry, "uji-library-calibration")
    main = fr["main"]
    rep["fit"] = {"campaign": FIT_CAMPAIGN, "role": "calibration", "samples": main["samples"], "points": fr["points"],
                  "bootstrap": {"replicates": fr["boot"], "seed": seed, "interval": "95 % percentile, resampling points"},
                  "evaluationCampaign": TEST_CAMPAIGN, "evaluationUsedForFit": False,
                  "note": "every fitted number below, including p_det_strong, uses campaign 3 only (the research script pooled both campaigns for p_det_strong)"}
    rep["parameters"] = {k: {"estimate": main[k], "low": fr["ci"][k][0], "high": fr["ci"][k][1]} for k in ("p1m", "n", "shelf_db", "sigma")}
    rep["phoneOffsets"] = [{"phone": PHONES[str(i + 1)], "estimate": main["phone_offsets"][i], "low": fr["phone_ci"][i][0], "high": fr["phone_ci"][i][1],
                            "reference": i == 0} for i in range(3)]
    rep["detection"] = {"fitCampaign": FIT_CAMPAIGN, "pDetStrong": {"estimate": fr["pDetStrong"], "n": fr["pDetStrongN"],
                                                                  "low": fr["pDetCi"][0], "high": fr["pDetCi"][1]},
                        **detection_tables(g, cal_rows)}
    rep["staticStd"] = static_std(g)
    rep["residuals"] = fr["residuals"]
    rep["comparison"] = comparison_table(fr)
    rep["proposals"] = [f"{r['parameter']}: simulator {r['simulatorDefault']} {r['unit']} is outside the fitted interval "
                        f"[{r['fittedLow']}, {r['fittedHigh']}]; candidate for a reviewed parameter edit (text only)"
                        for r in rep["comparison"] if r["verdict"] == "outside"]
    rep["caveats"] = caveats(entry, ["Shelf crossings are counted on the straight line between point and beacon; pillars are ignored."])
    return rep


def calibrate_pascacio(entry: Dict[str, Any], root: Path) -> Dict[str, Any]:
    msgs = [m for m in pascacio.read_messages(root) if RSSI_MIN <= m["rssi"] <= RSSI_MAX]
    if not msgs:
        raise DatasetError("E_FORMAT", "no usable message", EXIT_INVALID)
    rep = _header(entry, "pascacio-subset-a-calibration")
    per_dev: Dict[int, Dict[str, Any]] = {}
    for dev in sorted({m["dev"] for m in msgs}):
        mm = [m for m in msgs if m["dev"] == dev]
        d = np.array([m["dist"] for m in mm], dtype=float)
        z = np.array([m["rssi"] for m in mm], dtype=float)
        f = fit_model(d, np.zeros_like(d), z, np.ones(len(d), bool), np.zeros(len(d), int), 1, use_shelf=False, truncated=False)
        pooled = [float(np.std(z[d == dv], ddof=1)) for dv in np.unique(d) if (d == dv).sum() > 1]
        sender = []
        for (mi, dv) in sorted({(m["minor"], m["dist"]) for m in mm}):
            zz = np.array([m["rssi"] for m in mm if m["minor"] == mi and m["dist"] == dv])
            if len(zz) > 1:
                sender.append(float(np.std(zz, ddof=1)))
        dur = 0.0
        for key in {(m["minor"], m["dist"]) for m in mm}:
            ts = [m["t"] for m in mm if (m["minor"], m["dist"]) == key]
            dur += max(ts) - min(ts)
        per_dev[dev] = {"receiver": pascacio.RECEIVERS.get(dev, f"Android receiver {dev}"), "messages": len(mm), "p1m": f["p1m"], "n": f["n"],
                        "pooledStdMedian": float(np.median(pooled)) if pooled else None,
                        "perSenderStdMedian": float(np.median(sender)) if sender else None,
                        "messagesPerSecond": len(mm) / dur if dur > 0 else None}
    p1ms = [v["p1m"] for v in per_dev.values()]
    rep["perReceiver"] = [{"device": k, **v} for k, v in per_dev.items()]
    rep["p1mSpread"] = {"min": min(p1ms), "max": max(p1ms), "std": float(np.std(p1ms)), "receivers": len(p1ms)}
    rep["fit"] = {"method": "ordinary least squares of RSSI against -10 n log10(d) per receiver, all messages of Subset A", "campaign": None}
    rep["caveats"] = caveats(entry, ["n of about 1 to 1.5 reflects phone transmitters and multipath; it is NOT transferable to beacons (ble-datasets.md section 2B)."])
    return rep


def calibrate_uci(entry: Dict[str, Any], root: Path) -> Dict[str, Any]:
    beacons, rows = uci.read_labeled(uci.labeled_csv(root))
    per_b = {b: [0, 0] for b in beacons}
    per_c: Dict[str, List[int]] = {}
    for loc, _date, vals in rows:
        for b, v in zip(beacons, vals):
            heard = RSSI_MIN <= v <= RSSI_MAX
            per_b[b][0] += 1
            per_b[b][1] += heard
            c = per_c.setdefault(loc, [0, 0])
            c[0] += 1
            c[1] += heard
    tot, det = sum(v[0] for v in per_b.values()), sum(v[1] for v in per_b.values())
    rep = _header(entry, "uci-detection-calibration")
    rate = lambda v: round(v[1] / v[0], 6) if v[0] else None
    rep["detection"] = {"rows": len(rows), "values": tot, "rate": round(det / tot, 6) if tot else None,
                        "perBeacon": {b: {"values": v[0], "detections": v[1], "rate": rate(v)} for b, v in per_b.items()},
                        "perCell": {c: {"values": v[0], "detections": v[1], "rate": rate(v)} for c, v in sorted(per_c.items())}}
    rep["fit"] = {"method": "detection rates only; no path-loss fit (detections are a small share of all beacon-cell values)", "campaign": None}
    rep["caveats"] = caveats(entry, ["Cell labels are zones; coordinates need the hand-made geometry sidecar."])
    return rep


def markdown(rep: Dict[str, Any]) -> str:
    d = rep["dataset"]
    out = [f"# Calibration report: {d['id']}", "", f"**{rep['label']}.** Origin `{rep['origin']}`.", "", f"- Citation: {d['citation']}",
           f"- Licence: {d['licence']}", f"- DOI: {d['doi']}", f"- Receiver: {d['receiver']}", f"- Tool: {rep['tool']}", ""]
    if "fit" in rep and rep["fit"].get("campaign"):
        f = rep["fit"]
        out += [f"Fit campaign: `{f['campaign']}` ({f['role']}), {f['samples']} detected samples, {f['points']} points; intervals: {f['bootstrap']['interval']}, "
                f"{f['bootstrap']['replicates']} replicates, seed {f['bootstrap']['seed']}. Evaluation campaign {f['evaluationCampaign']} not used.", ""]
    if "parameters" in rep:
        out += ["## Fitted parameters", "", "| parameter | estimate | 95 % low | 95 % high |", "|---|---|---|---|"]
        out += [f"| {k} | {v['estimate']:.3f} | {v['low']:.3f} | {v['high']:.3f} |" for k, v in rep["parameters"].items()]
        out += ["", "| phone | offset to phone 1 (dB) | low | high |", "|---|---|---|---|"]
        out += [f"| {o['phone']} | {o['estimate']:.2f} | {o['low']:.2f} | {o['high']:.2f} |" for o in rep["phoneOffsets"]]
    if "comparison" in rep:
        out += ["", "## Simulator default versus fitted interval", "", "| parameter | simulator default | fitted estimate | fitted 95 % interval | verdict | note |", "|---|---|---|---|---|---|"]
        out += [f"| `{r['parameter']}` | {r['simulatorDefault']} {r['unit']} | {r['fittedEstimate']} | [{r['fittedLow']}, {r['fittedHigh']}] | {r['verdict']} | {r['note']} |"
                for r in rep["comparison"]]
        if rep.get("proposals"):
            out += ["", "Proposals (text only, never applied automatically):", ""] + [f"- {p}" for p in rep["proposals"]]
    if "detection" in rep and "byDistance" in rep["detection"]:
        out += ["", "## Detection by distance (calibration campaign)", "", "| from m | to m | line of sight | shelf in the way |", "|---|---|---|---|"]
        fmt = lambda v, n: "-" if v is None else f"{v:.2f} (n={n})"
        out += [f"| {r['fromM']:g} | {r['toM']:g} | {fmt(r['los'], r['losN'])} | {fmt(r['nlos'], r['nlosN'])} |" for r in rep["detection"]["byDistance"]]
    if "staticStd" in rep and "median" in rep["staticStd"]:
        s = rep["staticStd"]
        out += ["", f"Static standard deviation (descriptive, all campaigns): median {s['median']:.2f} dB, p90 {s['p90']:.2f} dB, {s['groups']} groups."]
    if "perReceiver" in rep:
        out += ["", "## Per receiver", "", "| receiver | messages | p1m (dBm) | n | pooled std (dB) | per-sender std (dB) | messages/s |", "|---|---|---|---|---|---|---|"]
        f = lambda v: "-" if v is None else f"{v:.2f}"
        out += [f"| {r['receiver']} | {r['messages']} | {r['p1m']:.1f} | {r['n']:.2f} | {f(r['pooledStdMedian'])} | {f(r['perSenderStdMedian'])} | {f(r['messagesPerSecond'])} |" for r in rep["perReceiver"]]
        s = rep["p1mSpread"]
        out += ["", f"Spread of p1m across receivers: {s['min']:.1f} to {s['max']:.1f} dBm (std {s['std']:.1f} dB)."]
    if "detection" in rep and "perBeacon" in rep["detection"]:
        out += ["", f"Detection rate over all beacon-cell values: {rep['detection']['rate']} ({rep['detection']['values']} values, {rep['detection']['rows']} rows)."]
    out += ["", "## Caveats", ""] + [f"- {c}" for c in rep["caveats"]]
    out += ["", f"Every figure derived from this report must print the citation and the licence ({d['licence']}).", ""]
    return "\n".join(out)


def run(dataset_id: str, data_root: Optional[Path] = None, out: Optional[Path] = None, *, reg: Optional[Dict[str, Any]] = None,
        allow_unpinned: bool = False, n_boot: int = 100, seed: int = 20261205) -> Tuple[List[str], List[str]]:
    """Verify, calibrate, write `<id>.calibration.json` and `.md`. No command modifies params.py or MODEL.md."""
    entry = registry.get(dataset_id, reg)
    root = Path(data_root or DEFAULT_DATA_ROOT) / dataset_id
    info = fetch.verify(entry, root, allow_unpinned)
    if dataset_id == "uji-ble-db":
        rep = calibrate_uji(entry, root / "data", n_boot, seed)
    elif dataset_id == "pascacio-ble-range":
        rep = calibrate_pascacio(entry, root)
    else:
        rep = calibrate_uci(entry, root)
    out_dir = Path(out) if out else (DEFAULT_DATA_ROOT.parent / "calibration" / dataset_id)
    out_dir.mkdir(parents=True, exist_ok=True)
    names = [f"{dataset_id}.calibration.json", f"{dataset_id}.calibration.md"]
    (out_dir / names[0]).write_text(json.dumps(_clean(rep), indent=1, sort_keys=True) + "\n", encoding="utf-8", newline="\n")
    (out_dir / names[1]).write_text(markdown(rep), encoding="utf-8", newline="\n")
    return names, list(info["warnings"])


def _clean(o):
    """JSON-safe: tuples to lists, NaN to null."""
    if isinstance(o, dict):
        return {k: _clean(v) for k, v in o.items()}
    if isinstance(o, (list, tuple)):
        return [_clean(v) for v in o]
    if isinstance(o, (np.floating, float)):
        return None if not math.isfinite(float(o)) else float(o)
    if isinstance(o, (np.integer,)):
        return int(o)
    if isinstance(o, np.bool_):
        return bool(o)
    return o
