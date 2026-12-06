#!/usr/bin/env python3
"""EXTERNAL REAL DATA: UJI library BLE dataset (Mendoza-Silva et al. 2018, DOI 10.5281/zenodo.1618692, CC BY 4.0).

Accent Systems iBKS105 beacons at -12 dBm in a university library with book stacks, three Android
phones, static fingerprints at surveyed points. NOT measured by the Indooro team, not a supermarket,
no iPhone. Used to (1) estimate signal parameters in an aisle environment with real shelving and
(2) compare positioning methods on real RSSI, calibrated on one campaign and tested on another.

Install: pip install -c tools/sim-lab/constraints.txt -e "tools/sim-lab[experiments]" (extra `experiments`: scipy, pandas, matplotlib).
All output of the simulator parts is SIMULATED; the UJI numbers are EXTERNAL.

Usage: python experiments/uji_library.py --data ../../research-data/external/uji-ble-db/data --out ../../docs/engineering/research/beacon-signal
Prints one JSON line; writes uji_library_results.json and figures/uji_*.png.
"""
from __future__ import annotations

import argparse
import json
import sys
import time
from pathlib import Path

import numpy as np
import pandas as pd
from scipy.optimize import minimize
from scipy.special import log_ndtr

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

NOT_HEARD = 100
CELL = 0.3
PHONES = {"1": "Galaxy A5 (2017)", "2": "bq Aquaris X5 Plus", "3": "Galaxy S6"}


def load(data: Path):
    r = data / "rss"
    ids = pd.read_csv(r / "lib_ids.csv", header=None, dtype=str)[0].values
    crd = pd.read_csv(r / "lib_crd.csv", header=None).values
    rss = pd.read_csv(r / "lib_rss.csv", header=None).values.astype(float)
    rss[rss == NOT_HEARD] = np.nan
    dep = pd.read_csv(data / "dep" / "lib.csv")
    obs = pd.read_csv(data / "obs" / "lib.csv")
    rects = []
    for _, g in obs.groupby("id"):
        rects.append((g.x.min(), g.y.min(), g.x.max(), g.y.max(), int(g["type"].iloc[0])))
    return ids, crd, rss, dep[["x", "y"]].values, np.array(rects)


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


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--seed", type=int, default=20261205)
    a = ap.parse_args()
    t0 = time.time()
    out = Path(a.out)
    (out / "figures").mkdir(parents=True, exist_ok=True)
    rng = np.random.default_rng(a.seed)
    ids, crd, rss, beacons, rects = load(Path(a.data))
    phone = np.array([i[0] for i in ids])
    camp = np.array([i[2] for i in ids])  # '2' = campaign 1 (24 points), '3' = campaign 4 (34 points)
    nB = len(beacons)

    # geometry per unique point
    pts, inv = np.unique(crd, axis=0, return_inverse=True)
    D = np.hypot(pts[:, None, 0] - beacons[None, :, 0], pts[:, None, 1] - beacons[None, :, 1])
    K = np.zeros_like(D)
    L = np.zeros_like(D)
    for i, p in enumerate(pts):
        for j, b in enumerate(beacons):
            K[i, j], L[i, j] = crossing(p, b, rects)
    d, k, l = D[inv], K[inv], L[inv]
    heard = ~np.isnan(rss)
    pidx = np.repeat((phone.astype(int) - 1)[:, None], nB, axis=1)

    # ---------- 1. signal statistics ----------
    # campaign digit '3' (34 points, all in the two cross corridors) calibrates; campaign digit '2'
    # (24 points, 18 of them inside stack aisles) is the test set: parameters never see the test points.
    cal = camp == "3"
    tst = camp == "2"
    f = lambda m, **kw: fit_model(d[m].ravel(), k[m].ravel(), np.nan_to_num(rss[m]).ravel(), heard[m].ravel(), pidx[m].ravel(), 3, **kw)
    fits = {
        "calibration_corridor_campaign_truncated_shelfcount": f(cal),
        "calibration_corridor_campaign_truncated_noshelf": f(cal, use_shelf=False),
        "calibration_corridor_campaign_ols_shelfcount": f(cal, truncated=False),
        "calibration_corridor_campaign_ols_noshelf": f(cal, use_shelf=False, truncated=False),
        "test_aisle_campaign_truncated_shelfcount": f(tst),
    }
    los = (k == 0) & heard
    # bootstrap over points for the main fit
    boot = []
    cal_pts = np.unique(inv[cal])
    for _ in range(40):
        sel = rng.choice(cal_pts, len(cal_pts))
        m = np.concatenate([np.where(cal & (inv == s))[0] for s in sel])
        boot.append(fit_model(d[m].ravel(), k[m].ravel(), np.nan_to_num(rss[m]).ravel(), heard[m].ravel(), pidx[m].ravel(), 3))
    ci = {key: [float(np.percentile([b[key] for b in boot], q)) for q in (2.5, 97.5)] for key in ("p1m", "n", "shelf_db", "sigma")}

    # static repeatability: std over the ~12 repeats at one point, per phone and beacon (needs >= 6 detections)
    stds, det_rate_by_bin = [], {}
    for ph in "123":
        for c in "23":
            for pi in np.unique(inv[(phone == ph) & (camp == c)]):
                m = (phone == ph) & (camp == c) & (inv == pi)
                r = rss[m]
                cnt = (~np.isnan(r)).sum(axis=0)
                sd = np.nanstd(np.where(cnt >= 6, r, np.nan), axis=0, ddof=1)
                stds.extend(sd[~np.isnan(sd)].tolist())
    stds = np.array(stds)
    # device offsets: mean per (point, beacon) across phones, pairwise differences
    means = {}
    for ph in "123":
        mm = np.full((len(pts), nB), np.nan)
        for pi in range(len(pts)):
            m = (phone == ph) & (inv == pi)
            if m.any():
                r = rss[m]
                ok = (~np.isnan(r)).sum(axis=0) >= 6
                mm[pi, ok] = np.nanmean(r[:, ok], axis=0)
        means[ph] = mm
    dev = {f"{PHONES[b]} minus {PHONES['1']}": {"mean_db": float(np.nanmean(means[b] - means["1"])), "std_db": float(np.nanstd(means[b] - means["1"]))} for b in "23"}
    # detection probability vs distance
    edges = np.array([0, 2, 4, 6, 8, 10, 12, 16])
    det = [{"d_from": float(edges[i]), "d_to": float(edges[i + 1]),
            "los": float(heard[(d >= edges[i]) & (d < edges[i + 1]) & (k == 0)].mean()) if ((d >= edges[i]) & (d < edges[i + 1]) & (k == 0)).any() else None,
            "nlos": float(heard[(d >= edges[i]) & (d < edges[i + 1]) & (k > 0)].mean()) if ((d >= edges[i]) & (d < edges[i + 1]) & (k > 0)).any() else None}
           for i in range(len(edges) - 1)]
    strong = heard[(d < 3) & (k == 0)]
    p_det_strong = float(strong.mean())
    # mean residual by crossing count (LOS model fitted on k == 0 only)
    fl = fit_model(d[los], np.zeros(los.sum()), rss[los], np.ones(los.sum(), bool), pidx[los], 3, use_shelf=False)
    mu_los = fl["p1m"] - 10 * fl["n"] * np.log10(np.maximum(d, 0.3)) + np.array(fl["phone_offsets"])[pidx]
    by_k = [{"shelves_crossed": int(c), "samples": int((heard & (k == c)).sum()), "detect_rate": float(heard[k == c].mean()),
             "mean_extra_loss_db_detected_only": float(-(rss - mu_los)[heard & (k == c)].mean())}
            for c in range(0, 7) if (k == c).sum() > 200]

    # ---------- 2. positioning on real data ----------
    xs = np.arange(14.9, 31.2, CELL)
    ys = np.arange(2.2, 14.9, CELL)
    gx, gy = np.meshgrid(xs, ys)
    cells = np.stack([gx.ravel(), gy.ravel()], axis=1)
    free = np.ones(len(cells), bool)
    for x0, y0, x1, y1, typ in rects:
        free &= ~((cells[:, 0] >= x0) & (cells[:, 0] <= x1) & (cells[:, 1] >= y0) & (cells[:, 1] <= y1))
    cells = cells[free]
    shelves = rects[rects[:, 4] == 1]

    def zone(p):
        """Stack aisle id when shelves lie within 1.2 m on both x sides at this y, else 0 (corridor)."""
        left = [s for s in shelves if s[1] <= p[1] <= s[3] and 0 <= p[0] - s[2] <= 1.2]
        right = [s for s in shelves if s[1] <= p[1] <= s[3] and 0 <= s[0] - p[0] <= 1.2]
        if left and right:
            return int(round(left[0][2] * 10)) * 100 + int(round(left[0][1]))
        return 0
    cell_zone = np.array([zone(c) for c in cells])
    cD = np.hypot(cells[:, None, 0] - beacons[None, :, 0], cells[:, None, 1] - beacons[None, :, 1])
    cK = np.array([[crossing(c, b, rects, step=0.1)[0] for b in beacons] for c in cells], dtype=float)

    def mu_cells(fit, shelf):
        return fit["p1m"] - 10 * fit["n"] * np.log10(np.maximum(cD, 0.3)) - (fit["shelf_db"] * cK if shelf else 0.0)

    offsets = np.arange(-24, 25, 3.0)

    def bayes(obs_seq, mu, sigma, sub, joint_offset=True, thr=-100.0, miss_w=1.0):
        """Static grid posterior. Heard: Gaussian. Silent: 1 - p0 * P(rssi > thr), p0 = scan detection rate."""
        ll = np.zeros((len(offsets) if joint_offset else 1, len(cells)))
        for z in obs_seq:
            h = ~np.isnan(z) & sub
            s = np.isnan(z) & sub
            for oi, c in enumerate(offsets if joint_offset else [0.0]):
                if h.any():
                    ll[oi] += -0.5 * (((z[h][None, :] - c - mu[:, h]) / sigma) ** 2).sum(axis=1)
                if s.any() and miss_w > 0:
                    above = np.exp(log_ndtr((mu[:, s] + c - thr) / sigma))
                    ll[oi] += miss_w * np.log(1.0 - p_det_strong * above + 1e-9).sum(axis=1)
        ll /= max(1.0, len(obs_seq) / 2.0)  # repeats at one spot share the same shadowing: do not count them as independent
        ll -= ll.max()
        post = np.exp(ll).sum(axis=0)
        post /= post.sum()
        mean = post @ cells
        j = int(np.argmin(((cells - mean) ** 2).sum(axis=1) - 0.5 * post / post.max()))
        return cells[j]

    def snap(p):
        return cells[int(np.argmin(((cells - p) ** 2).sum(axis=1)))]

    def trilat(obs_seq, p1m, n, sub, max_d=None):
        z = np.nanmean(np.array(obs_seq), axis=0)
        h = ~np.isnan(z) & sub
        dist = 10 ** ((p1m - z[h]) / (10 * n))
        if max_d is not None:
            keep = dist <= max_d
            h_idx = np.where(h)[0][keep]
            dist = dist[keep]
        else:
            h_idx = np.where(h)[0]
        if len(h_idx) < 3:
            return None
        bp = beacons[h_idx]
        w = 1.0 / np.maximum(dist, 0.5) ** 2
        p = np.average(bp, axis=0, weights=w)
        for _ in range(20):
            diff = p - bp
            r = np.maximum(np.hypot(diff[:, 0], diff[:, 1]), 1e-6)
            J = diff / r[:, None]
            H = (J * w[:, None]).T @ J + 1e-6 * np.eye(2)
            stp = np.linalg.solve(H, (J * w[:, None]).T @ (r - dist))
            p = p - stp
            if np.hypot(*stp) < 1e-3:
                break
        return cells[int(np.argmin(((cells - p) ** 2).sum(axis=1)))]

    def centroid(obs_seq, sub):
        z = np.nanmean(np.array(obs_seq), axis=0)
        h = np.where(~np.isnan(z) & sub)[0]
        if len(h) == 0:
            return None
        top = h[np.argsort(z[h])[-4:]]
        w = 10 ** (z[top] / 20.0)
        return snap((beacons[top] * w[:, None]).sum(axis=0) / w.sum())

    # radio map for kNN from the calibration campaign (per point mean, not-heard -> -105)
    cal_pts_idx = np.unique(inv[cal])
    rm = np.array([np.nan_to_num(np.nanmean(rss[cal & (inv == pi)], axis=0), nan=-105.0) for pi in cal_pts_idx])

    def knn(obs_seq, sub, kk=3):
        z = np.nan_to_num(np.nanmean(np.array(obs_seq), axis=0), nan=-105.0)
        dd = np.sqrt((((rm - z) * sub) ** 2).sum(axis=1))
        nn = np.argsort(dd)[:kk]
        return snap(pts[cal_pts_idx[nn]].mean(axis=0))

    fit_a5 = fit_model(d[cal & (phone == "1")].ravel(), k[cal & (phone == "1")].ravel(), np.nan_to_num(rss[cal & (phone == "1")]).ravel(),
                       heard[cal & (phone == "1")].ravel(), np.zeros(int((cal & (phone == "1")).sum()) * nB, int), 1)
    fit_a5.pop("phone_offsets")
    fits["calibration_corridor_campaign_phone_A5_only"] = fit_a5
    mu_s, mu_n = mu_cells(fit_a5, True), mu_cells(fit_a5, False)
    sig = max(fit_a5["sigma"], 4.0)
    # beacon subsets: farthest-point sampling keeps coverage even
    def subset(m):
        chosen = [0]
        while len(chosen) < m:
            dist = np.min(np.hypot(beacons[:, None, 0] - beacons[chosen][None, :, 0], beacons[:, None, 1] - beacons[chosen][None, :, 1]), axis=1)
            chosen.append(int(np.argmax(dist)))
        s = np.zeros(nB, bool)
        s[chosen] = True
        return s
    area = (pts[:, 0].max() - pts[:, 0].min() + 2) * (pts[:, 1].max() - pts[:, 1].min() + 2)
    methods = {
        "weighted_centroid_top4": lambda o, s: centroid(o, s),
        "trilateration_app_constants(-72,2.8,11m)": lambda o, s: trilat(o, -72.0, 2.8, s, 11.0),
        "trilateration_calibrated": lambda o, s: trilat(o, fit_a5["p1m"], fit_a5["n"], s),
        "bayes_grid_no_map": lambda o, s: bayes(o, mu_n, sig, s, joint_offset=False),
        "bayes_grid_shelf_aware": lambda o, s: bayes(o, mu_s, sig, s, joint_offset=False),
        "bayes_grid_shelf_aware_offset": lambda o, s: bayes(o, mu_s, sig, s, joint_offset=True),
        "knn3_fingerprint(survey)": lambda o, s: knn(o, s),
    }
    results = []
    cdf_data = {}
    for nb in (24, 12, 8, 6):
        sub = subset(nb)
        for epochs in (1, 5):
            for name, fn in methods.items():
                for ph in "123":
                    errs, zone_ok, n_tot, n_fail, cross, aisle_n, aisle_ok, aisle_wrong = [], 0, 0, 0, [], 0, 0, 0
                    for pi in np.unique(inv[tst & (phone == ph)]):
                        rows = np.where(tst & (phone == ph) & (inv == pi))[0]
                        for s0 in range(0, len(rows) - epochs + 1, epochs):
                            seq = [rss[r] for r in rows[s0:s0 + epochs]]
                            n_tot += 1
                            tz = zone(pts[pi])
                            aisle_n += int(tz != 0)
                            est = fn(seq, sub)
                            if est is None or np.any(np.isnan(est)):
                                n_fail += 1
                                continue
                            e = est - pts[pi]
                            errs.append(float(np.hypot(*e)))
                            cross.append(abs(float(e[0])))  # stacks run along y, so x error is cross-aisle
                            ez = zone(est)
                            zone_ok += int(ez == tz)
                            aisle_ok += int(tz != 0 and ez == tz)
                            aisle_wrong += int(tz != 0 and ez != 0 and ez != tz)
                    e = np.array(errs) if errs else np.array([np.nan])
                    results.append({"beacons": nb, "m2_per_beacon": round(float(area / nb), 1), "epochs": epochs, "method": name,
                                    "phone": PHONES[ph], "calibrated_on_this_phone": ph == "1", "n": n_tot,
                                    "failure_rate": n_fail / n_tot, "p50": float(np.nanpercentile(e, 50)), "p75": float(np.nanpercentile(e, 75)),
                                    "p90": float(np.nanpercentile(e, 90)), "p95": float(np.nanpercentile(e, 95)),
                                    "zone_correct": zone_ok / n_tot, "aisle_points": aisle_n, "aisle_correct": aisle_ok / max(aisle_n, 1), "wrong_aisle": aisle_wrong / max(aisle_n, 1), "cross_aisle_p50": float(np.nanmedian(cross)) if cross else None})
                    if epochs == 5 and nb in (24, 8):
                        cdf_data.setdefault((nb, name), []).extend(errs)

    # ---------- figures ----------
    fig, ax = plt.subplots(1, 2, figsize=(11, 4.2))
    for c, col, lab in ((0, "tab:blue", "freie Sicht (0 Regale)"), (1, "tab:orange", "1 Regal"), (3, "tab:red", "3 Regale")):
        m = heard & (k == c) & (pidx == 0)
        ax[0].scatter(d[m], rss[m], s=2, alpha=0.15, color=col, label=f"{lab}, n={m.sum()}")
    dd = np.linspace(0.5, 16, 100)
    fm = fits["calibration_corridor_campaign_truncated_shelfcount"]
    for c, col in ((0, "tab:blue"), (1, "tab:orange"), (3, "tab:red")):
        ax[0].plot(dd, fm["p1m"] - 10 * fm["n"] * np.log10(dd) - fm["shelf_db"] * c, color=col, lw=2)
    ax[0].set(xlabel="Entfernung Beacon-Smartphone (m)", ylabel="RSSI (dBm)", title="UJI-Bibliothek (externe reale Messung), Galaxy A5: RSSI gegen Entfernung")
    ax[0].legend(markerscale=5, fontsize=8)
    ax[1].hist(stds, bins=40, color="tab:gray")
    ax[1].axvline(np.median(stds), color="k", ls="--", label=f"Median {np.median(stds):.1f} dB")
    ax[1].set(xlabel="Standardabweichung über 12 Wiederholungen am selben Punkt (dB)", ylabel="Anzahl (Punkt, Beacon, Gerät)", title="Streuung bei festem Abstand")
    ax[1].legend()
    fig.tight_layout()
    fig.savefig(out / "figures" / "uji_rssi_distance.png", dpi=130)
    plt.close(fig)

    fig, ax = plt.subplots(1, 2, figsize=(11, 4.2), sharey=True)
    for a_i, nb in enumerate((24, 8)):
        for name in methods:
            e = np.sort(np.array(cdf_data.get((nb, name), [])))
            if len(e):
                ax[a_i].plot(e, np.arange(1, len(e) + 1) / len(e), label=name)
        ax[a_i].set(xlim=(0, 10), xlabel="Positionsfehler (m)", title=f"{nb} Beacons ({area / nb:.0f} m² je Beacon), 5 Messungen je Schätzung")
        ax[a_i].grid(alpha=0.3)
    ax[0].set_ylabel("Anteil der Schätzungen")
    ax[1].legend(fontsize=7)
    fig.suptitle("UJI-Bibliothek, Testkampagne, alle drei Geräte (externe reale Messung, statische Punkte)", fontsize=10)
    fig.tight_layout()
    fig.savefig(out / "figures" / "uji_positioning_cdf.png", dpi=130)
    plt.close(fig)

    summary = {
        "label": "EXTERNAL REAL DATA (UJI library, not measured by the Indooro team)",
        "dataset": {"doi": "10.5281/zenodo.1618692", "license": "CC BY 4.0", "fingerprints": int(len(ids)), "beacons": int(nB),
                    "points": int(len(pts)), "detected_share": float(heard.mean()), "beacon_model": "Accent Systems iBKS105, TX -12 dBm",
                    "phones": list(PHONES.values())},
        "fits": fits, "main_fit_ci95_bootstrap_over_points": ci, "los_only_fit": fl,
        "scan_detection_rate_strong_los_under_3m": p_det_strong, "static_std_db": {"median": float(np.median(stds)), "p25": float(np.percentile(stds, 25)), "p75": float(np.percentile(stds, 75)),
                          "p90": float(np.percentile(stds, 90)), "groups": int(len(stds))},
        "device_offsets": dev, "detection_by_distance": det, "by_shelves_crossed": by_k,
        "positioning": results, "seed": a.seed, "cell_m": CELL,
    }
    (out / "uji_library_results.json").write_text(json.dumps(summary, indent=1), encoding="utf-8")
    key = [r for r in results if r["epochs"] == 5 and r["beacons"] in (24, 8) and r["phone"] == PHONES["2"]]
    print(json.dumps({"status": "ok", "report_path": str(out / "uji_library_results.json"), "duration_seconds": round(time.time() - t0, 1),
                      "fit": fits["calibration_corridor_campaign_truncated_shelfcount"], "ci": ci, "static_std_median": float(np.median(stds)),
                      "preview": [{kk: (round(v, 2) if isinstance(v, float) else v) for kk, v in r.items() if kk in ("beacons", "method", "p50", "p90", "zone_correct", "aisle_correct", "wrong_aisle")} for r in key]}))
    return 0


if __name__ == "__main__":
    sys.exit(main())
