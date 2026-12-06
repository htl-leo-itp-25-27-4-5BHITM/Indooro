"""Statistical tests of the signal model (design D12). Fixed seeds; tolerance = 4 standard errors (SE), where the SE
was computed from the estimator formula and checked once against the implementation (value in the comment)."""
from __future__ import annotations

import math

import numpy as np
import pytest

from indooro_sim import rng
from indooro_sim.layout import grid_from_layout
from indooro_sim.observation import aggregate
from indooro_sim.signal import Beacon, ShadowField, SignalParams, SignalSimulator

QUIET = SignalParams(sigma_shadow_db=0.0, sigma_fast_db=0.0, body_loss_db=0.0, beacon_offset_sigma_db=0.0,
                     loss_base=0.0, obstacle_model="none")


def static(x, y):
    def pose_many(t):
        n = len(t)
        return np.tile([x, y], (n, 1)), np.full(n, np.nan)
    return pose_many


def test_shadow_field_autocorrelation_and_variance():
    n = 4000  # fields; SE of a correlation estimate = sqrt((1 + rho^2) / n), 0.016 to 0.021 here
    a = np.empty(n)
    b = {lag: np.empty(n) for lag in (0.5, 1.0, 2.0, 4.0)}
    for i in range(n):
        f = ShadowField(rng.stream(11, "shadow", f"F{i}"), 5.0, 3.0)
        a[i] = f.at(10.0, 10.0)
        for lag in b:
            b[lag][i] = f.at(10.0 + lag, 10.0)
    for lag, vals in b.items():
        rho = math.exp(-lag / 3.0)
        corr = float((a * vals).mean() / 25.0)
        tol = 4 * math.sqrt((1 + rho * rho) / n)
        assert abs(corr - rho) < tol, (lag, corr, rho, tol)
    # SE of the variance estimate: 25 * sqrt(2 / n) = 0.56 dB^2 (measured offset of the implementation: +0.8 dB^2)
    assert abs(float((a ** 2).mean()) - 25.0) < 4 * 25.0 * math.sqrt(2 / n)


def test_path_loss_slope_without_randomness():
    sim = SignalSimulator([Beacon("S", 0.0, 0.0)], QUIET.with_(sensitivity_dbm=-200.0), 1)
    ds = np.arange(1.0, 20.01, 1.0)
    pts = []
    for d in ds:
        pk = sim.packets_vec(static(float(d), 0.0), 0.0, 3.0)
        assert pk
        pts.append(np.mean([r for _, _, r in pk]))
    slope = np.polyfit(np.log10(ds), pts, 1)[0]
    assert abs(slope - (-10 * QUIET.path_loss_n)) < 0.01 * QUIET.path_loss_n
    assert abs(pts[0] - QUIET.p1m_dbm) < 1e-9


def test_fast_fading_std():
    p = QUIET.with_(sigma_fast_db=3.5)
    sim = SignalSimulator([Beacon("S", 0.0, 0.0)], p, 2)
    pk = sim.packets_vec(static(2.0, 0.0), 0.0, 3000.0)
    r = np.array([x for _, _, x in pk])
    assert len(r) > 5000
    se = 3.5 / math.sqrt(2 * len(r))  # 0.032 dB
    assert abs(r.std() - 3.5) < 4 * se


def test_packet_loss_binomial_interval():
    lossless = SignalSimulator([Beacon("S", 0.0, 0.0)], QUIET, 3).packets_vec(static(2.0, 0.0), 0.0, 2600.0)
    lossy = SignalSimulator([Beacon("S", 0.0, 0.0)], QUIET.with_(loss_base=0.1), 3).packets_vec(static(2.0, 0.0), 0.0, 2600.0)
    slots = len(lossless)
    assert slots >= 5000
    share = len(lossy) / slots
    assert abs(share - 0.9) < 2.576 * math.sqrt(0.9 * 0.1 / slots)  # 99 % interval


def test_sensitivity_cut_off():
    p = SignalParams(sigma_shadow_db=0.0, sigma_fast_db=3.5, obstacle_model="none")
    sim = SignalSimulator([Beacon("S", 0.0, 0.0)], p, 4)
    pk = sim.packets_vec(static(25.0, 0.0), 0.0, 600.0)  # mean about -98 dBm: about half the packets lie below the cut-off
    assert pk and min(r for _, _, r in pk) >= p.sensitivity_dbm
    far = sim.packets_vec(static(200.0, 0.0), 0.0, 60.0)
    assert far == []


def test_ranging_aggregation_one_line_per_beacon_and_window():
    packets = [(0.1, "A", -70.4), (0.6, "A", -71.2), (0.7, "B", -80.0), (1.2, "A", -75.0), (3.9, "A", -60.5)]
    got = aggregate(packets, 0.0, 1.0)
    assert got == [(1.0, "A", -71, 2), (1.0, "B", -80, 1), (2.0, "A", -75, 1), (4.0, "A", -60, 1)]  # -60.5 rounds half up


def test_shelf_attenuation_on_direct_line():
    layout = {"gridSize": {"width": 12, "height": 3},
              "elements": [{"type": "shelf", "x": 4, "y": 0, "width": 2, "height": 3}]}
    g = grid_from_layout(layout)
    p = QUIET.with_(obstacle_model="per_metre", shelf_loss_db_per_m=2.0, shelf_loss_var_db=0.0)
    with_shelf = SignalSimulator([Beacon("S", 0.5, 1.5)], p, 5, grid=g).mean_rssi(Beacon("S", 0.5, 1.5), (9.5, 1.5), None)
    without = SignalSimulator([Beacon("S", 0.5, 1.5)], p.with_(obstacle_model="none"), 5, grid=g).mean_rssi(
        Beacon("S", 0.5, 1.5), (9.5, 1.5), None)
    assert abs((without - with_shelf) - 4.0) < 0.11  # 0.1 m line sampling
    assert without == pytest.approx(p.p1m_dbm - 10 * p.path_loss_n * math.log10(9.0))


def test_temporal_term_is_off_by_default_and_has_requested_std():
    assert SignalParams().sigma_people_db == 0.0
    p = QUIET.with_(sigma_people_db=4.0, tau_people_s=10.0)
    sim = SignalSimulator([Beacon("S", 0.0, 0.0)], p, 6)
    pk = sim.packets_vec(static(2.0, 0.0), 0.0, 6000.0)
    r = np.array([x for _, _, x in pk])
    # samples are correlated (tau 10 s, 2 per second): effective n = n / (1 + 2 tau_samples) ; allow 15 % relative
    assert abs(r.std() / 4.0 - 1.0) < 0.15
