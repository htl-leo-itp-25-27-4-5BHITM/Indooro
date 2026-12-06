#!/usr/bin/env python3
"""SYNTHETIC beacon signal experiments for the sprint interim report (issue #195).

Every number and figure produced here is SIMULATED with the model in indooro_sim/signal.py and the
parameters in docs/engineering/research/beacon-signal/PARAMETERS.md. Nothing here was measured by
the Indooro team. Fixed seeds; rerun gives identical output.

Install: pip install -c tools/sim-lab/constraints.txt -e "tools/sim-lab[experiments]" (extra `experiments`: scipy, pandas, matplotlib).

Usage: python experiments/sprint_beacon_signal.py --out ../../docs/engineering/research/beacon-signal [--layout FILE] [--quick]
"""
from __future__ import annotations

import argparse
import json
import math
import sys
import time
from pathlib import Path

import numpy as np

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from indooro_sim.estimators import GridBayesFilter, OffsetGridBayesFilter, TrilaterationBaseline  # noqa: E402
from indooro_sim.layout import load_layout, plan_beacons_grid  # noqa: E402
from indooro_sim.metrics import evaluate, run_estimator  # noqa: E402
from indooro_sim.signal import Beacon, SignalParams, SignalSimulator, invert_distance, path_loss_rssi  # noqa: E402
from indooro_sim.walker import Walk, random_tour  # noqa: E402

SEED = 20261209
MARK = "SIMULIERT (Modell, keine eigene Messung)"

ENVIRONMENTS = {
    "Freie Sicht, Gang": dict(),
    "Körper im Weg": dict(_behind=True),
    "1 Regal dazwischen (1 m)": dict(_shelf_m=1.0),
    "3 Regale dazwischen (3 m)": dict(_shelf_m=3.0),
}


def static_series(p: SignalParams, d: float, seconds: float, rng, behind=False, shelf_m=0.0, shadow=None):
    """Per-packet RSSI at a fixed distance; one shadowing draw per placement."""
    mean = float(path_loss_rssi(d, p)) - p.shelf_loss_db_per_m * shelf_m - (p.body_loss_db if behind else 0.0)
    mean += rng.normal(0, p.sigma_shadow_db) if shadow is None else shadow
    t, out = rng.uniform(0, p.adv_interval_s), []
    while t < seconds:
        if rng.random() >= p.loss_base:
            r = mean + rng.normal(0, p.sigma_fast_db)
            if r >= p.sensitivity_dbm:
                out.append((t, r))
        t += p.adv_interval_s + rng.uniform(0, 0.010)
    return np.array(out) if out else np.zeros((0, 2))


def ranging(series, period=1.0, seconds=60.0):
    """1 Hz aggregation like CoreLocation ranging: mean of the window's packets, NaN when none."""
    out = np.full(int(seconds / period), np.nan)
    for i in range(len(out)):
        m = (series[:, 0] >= i * period) & (series[:, 0] < (i + 1) * period)
        if m.any():
            out[i] = round(series[m, 1].mean())
    return out


def filters(z):
    """Causal filters on a 1 Hz RSSI series (NaN = no sample, filter holds its state)."""
    res = {"roh": z.copy()}
    for name, win in (("gleitender Mittelwert (5)", 5), ("Median (5)", 5)):
        o = np.full_like(z, np.nan)
        for i in range(len(z)):
            w = z[max(0, i - win + 1):i + 1]
            w = w[~np.isnan(w)]
            if len(w):
                o[i] = np.mean(w) if "Mittel" in name else np.median(w)
        res[name] = o
    o, s = np.full_like(z, np.nan), None
    for i, v in enumerate(z):
        if not np.isnan(v):
            s = v if s is None else s + 0.3 * (v - s)
        o[i] = np.nan if s is None else s
    res["EMA (alpha 0,3)"] = o
    o, x, P = np.full_like(z, np.nan), None, 16.0
    for i, v in enumerate(z):
        if x is not None:
            P += 1.0
        if not np.isnan(v):
            if x is None:
                x = v
            else:
                kg = P / (P + 12.0)
                x, P = x + kg * (v - x), (1 - kg) * P
        o[i] = np.nan if x is None else x
    res["Kalman (Q 1, R 12)"] = o
    return res


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--layout", default=str(Path(__file__).resolve().parents[3] / "backend/indooro_server/src/main/resources/default-layout.json"))
    ap.add_argument("--quick", action="store_true")
    a = ap.parse_args()
    t0 = time.time()
    out = Path(a.out)
    fig_dir = out / "figures"
    fig_dir.mkdir(parents=True, exist_ok=True)
    P = SignalParams()
    R: dict = {"label": MARK, "seed": SEED, "params": P.__dict__}

    # ---- E1 RSSI vs distance per environment: 40 placements x 60 s per distance ----
    rng = np.random.default_rng([SEED, 1])
    dists = [0.5, 1, 2, 3, 4, 6, 8, 10, 12, 15]
    e1 = {}
    fig, ax = plt.subplots(1, 2, figsize=(12, 4.5))
    for ei, (env, kw) in enumerate(ENVIRONMENTS.items()):
        rows = []
        for d in dists:
            vals, recv, sent = [], 0, 0
            for _ in range(40):
                s = static_series(P, d, 60, rng, behind=kw.get("_behind", False), shelf_m=kw.get("_shelf_m", 0.0))
                vals.extend(s[:, 1].tolist())
                recv += len(s)
                sent += int(60 / P.adv_interval_s)
            v = np.array(vals) if vals else np.array([np.nan])
            rows.append({"d_m": d, "mean": float(np.nanmean(v)), "median": float(np.nanmedian(v)), "std": float(np.nanstd(v)),
                         "q25": float(np.nanpercentile(v, 25)), "q75": float(np.nanpercentile(v, 75)),
                         "p05": float(np.nanpercentile(v, 5)), "p95": float(np.nanpercentile(v, 95)),
                         "packet_reception": recv / sent})
        e1[env] = rows
        ax[0].errorbar(dists, [r["median"] for r in rows], yerr=[[r["median"] - r["q25"] for r in rows], [r["q75"] - r["median"] for r in rows]],
                       marker="o", capsize=3, label=env)
        ax[1].plot(dists, [100 * r["packet_reception"] for r in rows], marker="o", label=env)
    ax[0].set(xscale="log", xlabel="Entfernung (m)", ylabel="RSSI (dBm), Median und Quartile", title="RSSI gegen Entfernung je Umgebung")
    ax[0].axhline(P.sensitivity_dbm, color="gray", ls=":", lw=1)
    ax[0].legend(fontsize=8)
    ax[1].set(xlabel="Entfernung (m)", ylabel="empfangene Pakete (%)", title="Paketempfang (Grundverlust 10 %, Empfangsgrenze −95 dBm)", ylim=(0, 100))
    ax[1].legend(fontsize=8)
    fig.suptitle(MARK, fontsize=9, color="darkred")
    fig.tight_layout()
    fig.savefig(fig_dir / "sim_rssi_distance.png", dpi=130)
    plt.close(fig)
    R["E1_rssi_vs_distance"] = e1

    # ---- E2 time series at 4 m, raw packets vs 1 Hz ranging vs filters; step response when the user walks away ----
    rng = np.random.default_rng([SEED, 2])
    s = static_series(P, 4.0, 120, rng, shadow=0.0)
    z = ranging(s, seconds=120)
    f = filters(z)
    fig, ax = plt.subplots(1, 2, figsize=(12, 4.2))
    ax[0].plot(s[:, 0], s[:, 1], ".", ms=3, color="lightgray", label="einzelne Pakete")
    tt = np.arange(len(z)) + 1
    for name in ("roh", "gleitender Mittelwert (5)", "Kalman (Q 1, R 12)"):
        ax[0].plot(tt, f[name], label=f"1 Hz {name}", lw=1.2)
    ax[0].axhline(float(path_loss_rssi(4.0, P)), color="k", ls="--", lw=1, label="Modellmittel 4 m")
    ax[0].set(xlabel="Zeit (s)", ylabel="RSSI (dBm)", title="RSSI bei konstant 4 m (stehender Empfänger)")
    ax[0].legend(fontsize=7)
    # filter quality: std while static, lag after a step from 2 m to 8 m
    stat, lag = {}, {}
    runs = 60 if a.quick else 300
    for name in f:
        stat[name], lag[name] = [], []
    for _ in range(runs):
        s1 = static_series(P, 2.0, 60, rng, shadow=0.0)
        s2 = static_series(P, 8.0, 60, rng, shadow=0.0)
        s2[:, 0] += 60
        zz = ranging(np.vstack([s1, s2]), seconds=120)
        ff = filters(zz)
        lo, hi = float(path_loss_rssi(2.0, P)), float(path_loss_rssi(8.0, P))
        for name, v in ff.items():
            stat[name].append(np.nanstd(v[20:60]))
            after = v[60:]
            hit = np.where(after <= lo + 0.9 * (hi - lo))[0]
            lag[name].append(float(hit[0] + 1) if len(hit) else np.nan)
    e2 = {name: {"std_static_db": float(np.mean(stat[name])), "seconds_to_90pct_after_step": float(np.nanmedian(lag[name]))} for name in f}
    names = list(e2)
    ax[1].scatter([e2[n]["seconds_to_90pct_after_step"] for n in names], [e2[n]["std_static_db"] for n in names], s=60)
    for n in names:
        ax[1].annotate(n, (e2[n]["seconds_to_90pct_after_step"], e2[n]["std_static_db"]), fontsize=8, xytext=(5, 4), textcoords="offset points")
    ax[1].set(xlabel="Sekunden bis 90 % nach Sprung 2 m → 8 m", ylabel="Reststreuung im Stand (dB)", title="Filter: Glättung gegen Verzögerung")
    ax[1].grid(alpha=0.3)
    fig.suptitle(MARK, fontsize=9, color="darkred")
    fig.tight_layout()
    fig.savefig(fig_dir / "sim_time_and_filters.png", dpi=130)
    plt.close(fig)
    R["E2_filters"] = e2
    R["E2_static_4m"] = {"packets": int(len(s)), "packet_std_db": float(s[:, 1].std()), "ranging_1hz_std_db": float(np.nanstd(z)),
                         "windows_without_sample": int(np.isnan(z).sum())}

    # ---- E3 distance estimated from RSSI: error grows with distance; effect of wrong constants and device offset ----
    rng = np.random.default_rng([SEED, 3])
    e3 = {}
    cases = {"Modell passt (kalibriert)": (P.p1m_dbm, P.path_loss_n, 0.0),
             "App-Konstanten (−72 dBm, n 2,8)": (-72.0, 2.8, 0.0),
             "kalibriert, anderes Gerät (−8 dB)": (P.p1m_dbm, P.path_loss_n, -8.0),
             "kalibriert, anderes Gerät (+8 dB)": (P.p1m_dbm, P.path_loss_n, 8.0)}
    fig, ax = plt.subplots(1, 2, figsize=(12, 4.2))
    box_data = []
    for name, (p1m, n, off) in cases.items():
        rows = []
        for d in (1, 2, 4, 6, 8, 10):
            est = []
            for _ in range(200):
                sr = static_series(P.with_(device_offset_db=0.0), d, 10, rng)
                zz = ranging(sr, seconds=10)
                zz = zz[~np.isnan(zz)]
                if len(zz) >= 3:
                    est.append(float(invert_distance(np.mean(zz[-5:]) + off, p1m, n)))
            est = np.array(est)
            rows.append({"d_m": d, "median_est_m": float(np.median(est)), "q25": float(np.percentile(est, 25)), "q75": float(np.percentile(est, 75)),
                         "p05": float(np.percentile(est, 5)), "p95": float(np.percentile(est, 95)), "median_abs_err_m": float(np.median(np.abs(est - d)))})
            if name.startswith("Modell passt"):
                box_data.append(est)
        e3[name] = rows
        ax[1].plot([r["d_m"] for r in rows], [r["median_est_m"] for r in rows], marker="o", label=name)
    ax[0].boxplot(box_data, tick_labels=[1, 2, 4, 6, 8, 10], showfliers=False)
    ax[0].plot(range(1, 7), [1, 2, 4, 6, 8, 10], "k--", lw=1, label="wahre Entfernung")
    ax[0].set(xlabel="wahre Entfernung (m)", ylabel="geschätzte Entfernung (m)", title="Entfernung aus RSSI, 5-s-Mittel, Modell passt", ylim=(0, 40))
    ax[0].legend(fontsize=8)
    ax[1].plot([1, 10], [1, 10], "k--", lw=1)
    ax[1].set(xlabel="wahre Entfernung (m)", ylabel="Median der Schätzung (m)", title="Systematischer Fehler bei falschen Konstanten", yscale="log")
    ax[1].legend(fontsize=7)
    fig.suptitle(MARK, fontsize=9, color="darkred")
    fig.tight_layout()
    fig.savefig(fig_dir / "sim_distance_estimation.png", dpi=130)
    plt.close(fig)
    R["E3_distance_estimation"] = e3

    # ---- E4 positioning on walks through the demo supermarket layout ----
    g = load_layout(a.layout)
    seeds = range(3) if a.quick else range(10)
    spacings = (8,) if a.quick else (6, 8, 10)
    world_cases = {
        "Standard": P,
        "anderes Gerät −8 dB": P.with_(device_offset_db=-8.0),
        "stärkere Abschattung (σ 7 dB)": P.with_(sigma_shadow_db=7.0),
        "Regale dämpfen wenig (0,5 dB/m)": P.with_(shelf_loss_db_per_m=0.5),
        "Regale dämpfen stark (4 dB/m)": P.with_(shelf_loss_db_per_m=4.0),
        "n = 2,8 statt 2,3": P.with_(path_loss_n=2.8),
        "Intervall 1 s, 30 % Verlust": P.with_(adv_interval_s=1.0, loss_base=0.3),
    }
    e4, cdfs = [], {}
    for sp in spacings:
        plan = plan_beacons_grid(g, sp)
        beacons = [Beacon(n_, x, y) for n_, x, y in plan]
        # estimator parameters are deliberately NOT the simulator's: fixed nominal values an installer would use
        est = {
            "Trilateration, App-Konstanten": lambda: TrilaterationBaseline(g, plan),
            "Trilateration, kalibriert": lambda: TrilaterationBaseline(g, plan, p1m=-65.0, n=2.3, max_d=20.0),
            "Bayes-Gitter ohne Karte im Signalmodell": lambda: OffsetGridBayesFilter(g, plan, p1m=-65.0, n=2.3, miss_weight=1.0),
            "Bayes-Gitter mit Regaldämpfung + Offset": lambda: OffsetGridBayesFilter(g, plan, p1m=-65.0, n=2.3, shelf_loss_db=3.0, miss_weight=1.0),
        }
        for wname, wp in world_cases.items():
            if sp != 8 and wname != "Standard":
                continue
            acc = {k: [] for k in est}
            for seed in seeds:
                sim = SignalSimulator(beacons, wp, seed=SEED + 1000 * sp + seed, grid=g)
                w = random_tour(g, np.random.default_rng([SEED, 4, seed]), n_stops=7)
                samples = sim.ios_ranging(w.pose, 0, w.duration)
                for k, make in est.items():
                    es = run_estimator(make(), samples, 0, w.duration)
                    acc[k].append(evaluate(g, w, es))
                    if sp == 8 and wname == "Standard":
                        cdfs.setdefault(k, []).extend(
                            [float(np.hypot(e.x - w.pose(e.t)[0][0], e.y - w.pose(e.t)[0][1])) for e in es if e.x is not None and e.t >= 5])
            for k, rs in acc.items():
                row = {"spacing_m": sp, "beacons": len(plan), "m2_per_beacon": round(g.width * g.height / len(plan), 1), "world": wname, "estimator": k, "runs": len(rs)}
                for m in ("p50", "p90", "p95", "failure_rate", "aisle_correct", "wrong_aisle", "jump_rate", "standing_jitter"):
                    v = np.array([r[m] for r in rs], dtype=float)
                    row[m] = float(np.nanmean(v))
                    row[m + "_sd_runs"] = float(np.nanstd(v))
                e4.append(row)
    R["E4_positioning"] = e4
    fig, ax = plt.subplots(1, 2, figsize=(12, 4.4))
    for k, v in cdfs.items():
        v = np.sort(np.array(v))
        ax[0].plot(v, np.arange(1, len(v) + 1) / len(v), label=k)
    ax[0].set(xlim=(0, 15), xlabel="Positionsfehler (m)", ylabel="Anteil der Epochen", title="Fehlerverteilung, 8 m Beacon-Abstand, Standardwelt")
    ax[0].grid(alpha=0.3)
    ax[0].legend(fontsize=7)
    std8 = [r for r in e4 if r["spacing_m"] == 8]
    worlds = list(world_cases)
    width = 0.2
    for i, k in enumerate(cdfs):
        vals = [next((r["aisle_correct"] for r in std8 if r["world"] == w_ and r["estimator"] == k), np.nan) for w_ in worlds]
        ax[1].bar(np.arange(len(worlds)) + i * width, [100 * v for v in vals], width, label=k)
    ax[1].set_xticks(np.arange(len(worlds)) + 1.5 * width)
    ax[1].set_xticklabels(worlds, rotation=30, ha="right", fontsize=7)
    ax[1].set(ylabel="richtiger Gang (%)", title="Gang-Trefferquote bei abweichender Funkwelt")
    fig.suptitle(MARK + ". Schätzer kennen die wahren Funkparameter nicht.", fontsize=9, color="darkred")
    fig.tight_layout()
    fig.savefig(fig_dir / "sim_positioning.png", dpi=130)
    plt.close(fig)

    # ---- E5 example walk map ----
    plan = plan_beacons_grid(g, 8)
    beacons = [Beacon(n_, x, y) for n_, x, y in plan]
    sim = SignalSimulator(beacons, P, seed=SEED + 77, grid=g)
    w = random_tour(g, np.random.default_rng([SEED, 5]), n_stops=6)
    samples = sim.ios_ranging(w.pose, 0, w.duration)
    fig, axs = plt.subplots(1, 2, figsize=(11, 7.5))
    for axx, (title, make) in zip(axs, (("Trilateration, App-Konstanten", lambda: TrilaterationBaseline(g, plan)),
                                        ("Bayes-Gitter mit Regaldämpfung + Offset", lambda: OffsetGridBayesFilter(g, plan, p1m=-65.0, n=2.3, shelf_loss_db=3.0, miss_weight=1.0)))):
        es = run_estimator(make(), samples, 0, w.duration)
        axx.imshow(g.blocked, cmap="Greys", alpha=0.35, extent=(0, g.width, g.height, 0))
        axx.plot(w.xy[:, 0], w.xy[:, 1], "-", color="tab:green", lw=2, label="wahrer Weg")
        axx.plot([e.x for e in es if e.x is not None], [e.y for e in es if e.x is not None], ".-", color="tab:red", ms=3, lw=0.6, label="Schätzung")
        axx.plot([b.x for b in beacons], [b.y for b in beacons], "^", color="tab:blue", ms=4, label="Beacon")
        axx.set(title=title, xlim=(0, g.width), ylim=(g.height, 0))
        axx.set_aspect("equal")
        axx.legend(fontsize=7, loc="lower left")
    fig.suptitle(MARK + ". Demo-Supermarkt 40 × 60 m, 41 Beacons im 8-m-Raster.", fontsize=9, color="darkred")
    fig.tight_layout()
    fig.savefig(fig_dir / "sim_walk_map.png", dpi=120)
    plt.close(fig)

    (out / "sprint_simulation_results.json").write_text(json.dumps(R, indent=1, default=float), encoding="utf-8")
    prev = [{k: (round(v, 2) if isinstance(v, float) else v) for k, v in r.items() if k in ("spacing_m", "world", "estimator", "p50", "p90", "aisle_correct", "wrong_aisle")}
            for r in e4 if r["world"] == "Standard"]
    print(json.dumps({"status": "ok", "report_path": str(out / "sprint_simulation_results.json"), "duration_seconds": round(time.time() - t0, 1),
                      "filters": e2, "preview": prev}, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
