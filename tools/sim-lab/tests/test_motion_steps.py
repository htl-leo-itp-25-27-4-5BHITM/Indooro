"""Step stream (EP-27 design D3). Tolerances are 4 standard errors measured once and written next to the assertion."""
from __future__ import annotations

import numpy as np
import pytest

from indooro_sim import motion as M
from motion_helpers import line_walk, spec, standing_walk


def steps(walk, sp, seed, duration, start=0.0):
    return M.step_lines(walk, sp, seed, duration, start)


def test_standing_gives_only_the_zero_line():
    lines = steps(standing_walk(120.0), spec(), 3, 120.0, 1800000000.0)
    assert lines == [{"type": "step", "t": 1800000000.0, "steps": 0, "distance": 0.0, "source": "pedometer"}]


def test_mean_count_follows_path_length():
    # 100 m at 1 m/s, nominal, 200 seeds; 5 s tail so that every delayed report has arrived.
    # Measured: mean 134.19, SE 0.52 (200 seeds); expected 100/0.72*(1-0.03) = 134.72. Tolerance 4 SE = 2.1.
    n = np.array([steps(line_walk(), spec(), s, 105.0)[-1]["steps"] for s in range(200)])
    assert abs(n.mean() - 100 / 0.72 * (1 - 0.03)) < 2.1


def test_cart_p_miss_undercounts():
    # cart_p_miss 0.20. Measured: mean 110.91, SE 0.54; expected 0.8 * 138.9 = 111.11. Tolerance 4 SE = 2.2.
    n = np.array([steps(line_walk(), spec(cart=True), s, 105.0)[-1]["steps"] for s in range(200)])
    assert abs(n.mean() - 100 / 0.72 * (1 - 0.20)) < 2.2
    n0 = np.array([steps(line_walk(), spec(), s, 105.0)[-1]["steps"] for s in range(200)])
    assert n.mean() < n0.mean() - 15


def test_steps_and_distance_are_monotone_and_lines_only_on_change():
    for seed in range(5):
        lines = steps(line_walk(60.0), spec("pessimistic"), seed, 70.0)
        assert lines[0]["steps"] == 0
        for a, b in zip(lines, lines[1:]):
            assert b["steps"] > a["steps"] and b["distance"] >= a["distance"] and b["t"] >= a["t"]


def test_latency_and_batching_with_zero_jitter():
    sp = spec(step_latency_s=1.0, step_latency_sd=0.0, step_report_period_s=2.0, p_miss=0.0)
    walk = line_walk(40.0)
    lines = steps(walk, sp, 4, 50.0)
    times = [l["t"] for l in lines[1:]]
    assert len(times) > 5
    for a, b in zip(times, times[1:]):
        k = round((b - a) / 2.0)
        assert k >= 1 and abs((b - a) - 2.0 * k) <= 1e-3
    # a line at time t counts only steps whose true time + 1.0 s lies at or before t: reconstruct the true step times
    z_len, _, _ = M.person_draws(4)
    # every reported count is at most the number of true steps that happened at least 1.0 s earlier
    from indooro_sim import rng
    l_person = float(np.clip(0.72 * (1 + 0.06 * z_len), 0.55, 0.85))
    lengths = l_person * np.maximum(0.5, 1 + 0.05 * rng.stream(4, "motion", "step", "length").normal(size=200))
    true_t = np.cumsum(lengths)            # speed 1 m/s: true time equals path length
    for l in lines[1:]:
        assert (true_t <= l["t"] - 1.0 + 1e-9).sum() >= l["steps"]
        assert l["t"] >= true_t[l["steps"] - 1] + 1.0 - 1e-9


def test_distance_sums_counted_step_lengths_and_bias():
    base = steps(line_walk(60.0), spec(p_miss=0.0, step_latency_sd=0.0), 2, 70.0)[-1]
    biased = steps(line_walk(60.0), spec(p_miss=0.0, step_latency_sd=0.0, distance_bias=0.1), 2, 70.0)[-1]
    assert base["steps"] == biased["steps"] and biased["distance"] == pytest.approx(base["distance"] * 1.1, abs=0.02)
    assert base["distance"] == pytest.approx(60.0, abs=1.0)


def test_counter_reset_restarts_the_count():
    sp = spec(p_miss=0.0, reset_times_s=(40.0,))
    lines = steps(line_walk(100.0), sp, 5, 100.0)
    after = [l for l in lines if l["t"] >= 40.0]
    first = after[0]
    prev = [l for l in lines if l["t"] < 40.0][-1]
    assert first["t"] <= 40.0 + sp.params.step_report_period_s + sp.params.step_latency_s
    assert first["steps"] < prev["steps"] and first["steps"] == 0 and first["distance"] == 0.0
    assert all(b["steps"] > a["steps"] for a, b in zip(after, after[1:]))
    assert after[-1]["steps"] > 30


def test_false_steps_only_while_standing():
    sp = spec(false_step_rate_hz=0.1)
    # 200 s standing at 0.1 /s: mean 20 false steps; measured over 50 seeds mean 20.34, SE 0.65 -> tolerance 4 SE = 2.6
    n = np.array([steps(standing_walk(200.0), sp, s, 205.0)[-1]["steps"] for s in range(50)])
    assert abs(n.mean() - 20.0) < 2.6
    # while walking (speed 1 m/s) there is no false step: a walk without standing tail gets the same count
    walking = spec(false_step_rate_hz=0.0, p_miss=0.0)
    with_false = spec(false_step_rate_hz=0.1, p_miss=0.0)
    for seed in range(5):
        a = steps(line_walk(40.0), walking, seed, 40.0)[-1]["steps"]
        b = steps(line_walk(40.0), with_false, seed, 40.0)[-1]["steps"]
        assert a == b, seed


def test_step_keys_equal_app_record_keys():
    line = steps(line_walk(10.0), spec(), 1, 20.0)[1]
    assert set(line) == {"type", "t", "steps", "distance", "source"} and line["source"] == "pedometer"
    assert isinstance(line["steps"], int)


def test_person_draws_do_not_depend_on_the_walk_length():
    short = steps(line_walk(20.0), spec(), 6, 30.0)
    long = steps(line_walk(200.0), spec(), 6, 210.0)
    # same person (step length, report phase): the first report times agree
    assert [l["t"] for l in short[1:4]] == [l["t"] for l in long[1:4]]
