"""Heading stream (EP-27 design D4). Tolerances are 4 standard errors measured once and written next to the assertion."""
from __future__ import annotations

import numpy as np
import pytest

from indooro_sim import motion as M
from indooro_sim.walker import Walk
from motion_helpers import line_walk, spec, standing_walk


def heads(walk, sp, seed, duration, start=0.0):
    return M.heading_lines(walk, sp, seed, duration, start)


def err(lines, truth_deg):
    return M.wrap180(np.array([l["degrees"] for l in lines]) - truth_deg)


def test_bearing_convention_plus_x_is_90_and_up_is_0():
    # optimistic: bias 0, drift 0, noise 0.5. Tolerance 6 degrees from the spec (measured mean error < 0.2).
    mid = heads(line_walk(100.0), spec("optimistic"), 1, 100.0)[100:400]
    assert abs(err(mid, 90.0).mean()) < 6.0
    up = heads(line_walk(100.0, direction=(0.0, -1.0)), spec("optimistic"), 1, 100.0)[100:400]
    assert abs(err(up, 0.0).mean()) < 6.0
    down = heads(line_walk(100.0, direction=(0.0, 1.0)), spec("optimistic"), 1, 100.0)[100:400]
    assert abs(err(down, 180.0).mean()) < 6.0


def test_north_offset_shifts_every_bearing():
    mid = heads(line_walk(100.0), spec("optimistic", north_offset_deg=30.0), 1, 100.0)[100:400]
    assert abs(err(mid, 120.0).mean()) < 6.0


def test_turn_response_of_the_lag_filter():
    # turn from +x (90) to +y (180) at 20 s; zero bias, drift and noise (outside the registry range, so unchecked)
    walk = Walk(np.array([0.0, 20.0, 40.0]), np.array([[0.0, 0.0], [20.0, 0.0], [20.0, 20.0]]))
    sp = spec(unchecked={"heading_noise_sd_deg": 0.0, "heading_drift_sd_deg": 0.0, "heading_bias_sd_deg": 0.0,
                         "heading_lag_s": 0.5, "heading_rate_hz": 5.0})
    lines = heads(walk, sp, 1, 40.0)
    dt = 0.2
    frac = {l["t"]: (l["degrees"] - 90.0) / 90.0 for l in lines}
    t63 = min(t for t, f in frac.items() if t >= 20.0 and f >= 0.63)
    t95 = min(t for t, f in frac.items() if t >= 20.0 and f >= 0.95)
    assert t63 - 20.0 <= 0.5 + dt + 1e-9 and t95 - 20.0 <= 1.5 + dt + 1e-9
    values = [f for _, f in sorted(frac.items())]
    assert values[99] == pytest.approx(0.0, abs=1e-3) and values[-1] == pytest.approx(1.0, abs=1e-3)


def test_turn_takes_the_short_way_around_north():
    # +x (90) to up (0): the lag passes 45, never 180
    walk = Walk(np.array([0.0, 20.0, 40.0]), np.array([[0.0, 50.0], [20.0, 50.0], [20.0, 30.0]]))
    sp = spec(unchecked={"heading_noise_sd_deg": 0.0, "heading_drift_sd_deg": 0.0, "heading_bias_sd_deg": 0.0})
    d = np.array([l["degrees"] for l in heads(walk, sp, 1, 40.0)])
    assert d.min() < 1.0 and d.max() < 91.0 and d.max() > 89.0
    # 350 -> 10 style crossing: east-north-east walk turning left of up
    walk2 = Walk(np.array([0.0, 20.0, 40.0]), np.array([[0.0, 0.0], [-3.0, -20.0], [3.0, -40.0]]))
    d2 = np.array([l["degrees"] for l in heads(walk2, sp, 1, 40.0)])
    assert ((d2 > 300) | (d2 < 40)).all()


def test_drift_is_bounded_with_the_set_standard_deviation():
    sp = spec(heading_drift_sd_deg=4.0, heading_noise_sd_deg=0.5, heading_bias_sd_deg=0.0)
    e = np.array([err(heads(standing_walk(1800.0), sp, s, 1800.0), 0.0) for s in range(100)])
    # measured: pooled std 4.06 (expected sqrt(16 + 0.25) = 4.03), per-seed SE 0.04 -> tolerance 0.2 around 4.0
    assert abs(e.std() - 4.0) < 0.2
    assert np.abs(e).max() <= 6 * 4.0          # measured maximum 18.2


def test_noise_standard_deviation():
    sp = spec(heading_drift_sd_deg=0.0, heading_noise_sd_deg=3.0, heading_bias_sd_deg=0.0)
    e = np.concatenate([err(heads(standing_walk(600.0), sp, s, 600.0), 0.0) for s in range(20)])
    assert abs(e.std() - 3.0) < 0.05           # measured 3.005, SE 0.009, 4 SE = 0.04 plus slack


def test_bias_is_per_run_and_has_the_set_spread():
    sp = spec(heading_bias_sd_deg=8.0, heading_drift_sd_deg=0.0, heading_noise_sd_deg=0.5)
    means = np.array([err(heads(standing_walk(10.0), sp, s, 10.0), 0.0).mean() for s in range(300)])
    assert abs(means.std() - 8.0) < 1.4        # SE of a std over 300 draws 0.33, 4 SE = 1.3
    one = heads(standing_walk(10.0), sp, 1, 10.0)
    assert np.std(err(one, 0.0)) < 1.0          # constant within a run (noise 0.5 only)


def test_disturbance_zone_bias_and_accuracy():
    zone = M.Zone(x=40.0, y=0.0, w=20.0, h=20.0, bias_deg=25.0, accuracy_add_deg=30.0)
    sp = spec("optimistic", zones=(zone,))
    lines = heads(line_walk(100.0), sp, 2, 100.0)
    inside = [l for l in lines if 40.0 <= 10.0 + (l["t"]) < 60.0]
    outside = [l for l in lines if l["t"] < 25.0 or l["t"] > 65.0]
    base = sp.params.heading_accuracy_base_deg
    assert inside and all(l["accuracy"] == base + 30.0 for l in inside)
    assert all(l["accuracy"] == base for l in outside)
    assert abs(err(inside[5:], 90.0).mean() - 25.0) < 6.0
    assert abs(err(outside, 90.0).mean()) < 6.0


def test_invalid_zone_gives_accuracy_minus_one():
    zone = M.Zone(x=40.0, y=0.0, w=20.0, h=20.0, invalid=True)
    sp = spec("optimistic", zones=(zone,))
    lines = heads(line_walk(100.0), sp, 2, 100.0)
    for l in lines:
        in_zone = 40.0 <= 10.0 + l["t"] < 60.0
        assert l["accuracy"] == (-1.0 if in_zone else sp.params.heading_accuracy_base_deg)


def test_dropout_rate_is_binomial():
    sp = spec(heading_dropout_prob=0.1, heading_rate_hz=10.0)
    n = len(heads(standing_walk(600.0), sp, 1, 600.0))
    # 6001 samples, p = 0.1: sigma = sqrt(6001 * 0.1 * 0.9) = 23.2; 4 sigma = 93
    assert abs(n - 6001 * 0.9) < 93
    assert len(heads(standing_walk(60.0), spec(), 1, 60.0)) == 301


def test_facing_bearing_for_a_walk_that_never_moves():
    sp = spec("optimistic", facing_bearing_deg=135.0)
    assert abs(err(heads(standing_walk(60.0), sp, 1, 60.0), 135.0).mean()) < 6.0
    assert abs(err(heads(standing_walk(60.0), spec("optimistic"), 1, 60.0), 0.0).mean()) < 6.0


def test_degrees_in_range_and_two_decimals():
    sp = spec("pessimistic", north_offset_deg=359.0)
    for l in heads(line_walk(100.0, direction=(0.0, -1.0)), sp, 3, 100.0):
        assert 0.0 <= l["degrees"] < 360.0 and round(l["degrees"], 2) == l["degrees"]
        assert l["source"] == "compass" and set(l) == {"type", "t", "degrees", "accuracy", "source"}


def test_heading_holds_while_standing_after_a_walk():
    walk = Walk(np.array([0.0, 10.0, 30.0]), np.array([[0.0, 0.0], [10.0, 0.0], [10.0, 0.0]]))
    lines = heads(walk, spec("optimistic"), 1, 30.0)
    assert abs(err(lines[-20:], 90.0).mean()) < 6.0
