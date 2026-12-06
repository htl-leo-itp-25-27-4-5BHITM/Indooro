"""Moments of the random channel terms against channel/vectors/statistics.json (EP-25).

The file states, per term, the quantity, the number of draws and the tolerance as a multiple of the standard error.
Each implementation draws with its own seeded generator; no test compares a draw with another language's draw.
`tests/test_signal_statistics.py` (EP-08) tests the same terms with its own sizes; this file adds that the sizes and
tolerances of the shared file are what the sim-lab is checked against.
"""
from __future__ import annotations

import json
import math

import numpy as np
import pytest

from conftest import REPO_ROOT
from indooro_sim import rng
from indooro_sim.params import SignalParams
from indooro_sim.signal import Beacon, ShadowField, SignalSimulator

STATS = {t["term"]: t for t in json.loads((REPO_ROOT / "channel/vectors/statistics.json").read_text(encoding="utf-8"))["terms"]}
QUIET = SignalParams(sigma_shadow_db=0.0, sigma_fast_db=0.0, body_loss_db=0.0, beacon_offset_sigma_db=0.0,
                     loss_base=0.0, obstacle_model="none")


def standard_error(kind: str, n: int, sigma: float = 1.0, p: float = 0.0, rho: float = 0.0) -> float:
    """Formulas of channel/README.md."""
    return {"mean_normal": sigma / math.sqrt(n), "std_normal": sigma / math.sqrt(2 * (n - 1)),
            "binomial_rate": math.sqrt(p * (1 - p) / n), "correlation": (1 - rho * rho) / math.sqrt(n)}[kind]


def static(x, y):
    def pose_many(t):
        n = len(t)
        return np.tile([x, y], (n, 1)), np.full(n, np.nan)
    return pose_many


def check(term, quantity, estimate, n, sigma=1.0, p=0.0):
    entry = next(c for c in STATS[term]["checks"] if c["quantity"] == quantity)
    se = standard_error(entry["standardError"], n, sigma=sigma, p=p, rho=entry["expected"])
    tol = STATS[term]["toleranceStdErrors"] * se
    assert abs(estimate - entry["expected"]) <= tol, (term, quantity, estimate, entry["expected"], tol)


def test_statistics_file_is_consistent_with_the_registry_defaults_it_sets():
    assert {t["toleranceStdErrors"] for t in STATS.values()} == {4}
    assert all(t["draws"] >= 100 for t in STATS.values())


def test_fast_fading_moments():
    t = STATS["fast_fading"]
    sigma = t["params"]["sigma_fast_db"]
    sim = SignalSimulator([Beacon("S", 0.0, 0.0)], QUIET.with_(sigma_fast_db=sigma), 2)
    packets = sim.packets_vec(static(1.0, 0.0), 0.0, 12000.0)  # 1 m: mean RSSI equals p1m_dbm exactly
    draws = np.array([r for _, _, r in packets][: t["draws"]]) - QUIET.p1m_dbm
    assert len(draws) == t["draws"]
    check("fast_fading", "mean", float(draws.mean()), len(draws), sigma=sigma)
    check("fast_fading", "std", float(draws.std(ddof=1)), len(draws), sigma=sigma)


def test_shadow_field_std_and_correlation_at_one_decorrelation_distance():
    t = STATS["shadow_field"]
    sigma, d_corr, n = t["params"]["sigma_shadow_db"], t["params"]["d_corr_m"], t["draws"]
    a, b = np.empty(n), np.empty(n)
    for i in range(n):
        f = ShadowField(rng.stream(21, "shadow", f"F{i}"), sigma, d_corr)
        a[i], b[i] = f.at(10.0, 10.0), f.at(10.0 + d_corr, 10.0)
    check("shadow_field", "std", float(a.std(ddof=1)), n, sigma=sigma)
    check("shadow_field", "correlation", float(np.corrcoef(a, b)[0, 1]), n)


def test_packet_loss_rate():
    t = STATS["packet_loss"]
    p = t["params"]["loss_base"]
    lossless = SignalSimulator([Beacon("S", 0.0, 0.0)], QUIET, 3).packets_vec(static(1.0, 0.0), 0.0, 11000.0)
    lossy = SignalSimulator([Beacon("S", 0.0, 0.0)], QUIET.with_(loss_base=p), 3).packets_vec(static(1.0, 0.0), 0.0, 11000.0)
    slots = len(lossless)
    assert slots >= t["draws"]
    check("packet_loss", "rate", 1.0 - len(lossy) / slots, slots, p=p)


def test_beacon_offset_moments():
    t = STATS["beacon_offset"]
    sigma = t["params"]["beacon_offset_sigma_db"]
    beacons = [Beacon(f"B{i}", 0.0, 0.0) for i in range(t["draws"])]
    sim = SignalSimulator(beacons, QUIET.with_(beacon_offset_sigma_db=sigma), 4)
    draws = np.array(list(sim.unit_offset.values()))
    check("beacon_offset", "mean", float(draws.mean()), len(draws), sigma=sigma)
    check("beacon_offset", "std", float(draws.std(ddof=1)), len(draws), sigma=sigma)


def test_no_cross_language_draw_comparison():
    # Needles are assembled so that this file does not contain them literally.
    needles = ("mulberry" + "32", "make_synthetic" + "_", "synthetic" + ".ts")
    for path in (REPO_ROOT / "tools/sim-lab/tests").glob("test_channel_*.py"):
        text = path.read_text(encoding="utf-8")
        assert not [n for n in needles if n in text], path.name
