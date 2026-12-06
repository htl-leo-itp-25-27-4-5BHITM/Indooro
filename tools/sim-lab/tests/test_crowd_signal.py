"""Crowd in the signal chain (EP-59 design D6 and D9 tests 5 and 6)."""
from __future__ import annotations

import numpy as np
import pytest

from conftest import DEMO, ROOM
from indooro_sim import crowd, generate, scenario
from indooro_sim.params import CrowdParams, SignalParams
from indooro_sim.signal import Beacon, SignalSimulator
from indooro_sim.walker import Walk


def _resolved(sid, layout=DEMO, **kw):
    return scenario.resolve(scenario.load_scenario(sid), layout, **kw)


def _packets(r, seed, crowd_on):
    walk = generate.build_walk(r, seed)
    duration = float(r.scenario.get("durationS", walk.duration))
    model = crowd.build_model(r.grid, r.crowd, seed, duration + 1) if (crowd_on and r.crowd) else None
    sim = SignalSimulator(generate._beacons(r), r.signal, seed, grid=r.grid, crowd=model)
    return sim.packets_vec(walk.pose_many, 0.0, duration)


def test_crowd_on_minus_off_is_exactly_the_crowd_loss_and_no_packet_appears():
    r = _resolved("pause", crowd="busy")
    off, on = _packets(r, 1, False), _packets(r, 1, True)
    base = {(t, b): v for t, b, v in off}
    diffs = [base[(t, b)] - v for t, b, v in on if (t, b) in base]
    assert diffs and min(diffs) >= -1e-9 and max(diffs) > 1.0, "crowd must lower some packets"
    assert all((t, b) in base for t, b, _ in on), "no packet exists only in the crowd run"
    assert len(on) <= len(off)


def test_difference_equals_the_crowd_loss_plus_carry_loss_term_by_term():
    r = _resolved("pause", crowd="busy", carry="pocket")
    walk = generate.build_walk(r, 1)
    model = crowd.build_model(r.grid, r.crowd, 1, walk.duration + 1)
    sim_off = SignalSimulator(generate._beacons(r), r.signal, 1, grid=r.grid)
    sim_on = SignalSimulator(generate._beacons(r), r.signal, 1, grid=r.grid, crowd=model)
    t = np.linspace(1.0, walk.duration - 1, 200)
    xy, hd = walk.pose_many(t)
    for b in sim_on.beacons[:6]:
        want = model.loss_series(xy, (b.x, b.y), t) + r.crowd.params.pocket_loss_db
        got = sim_off._mean_many(b, xy, hd, t) - sim_on._mean_many(b, xy, hd, t)
        assert np.allclose(got, want, atol=1e-9)
        # scalar path agrees with the vector path
        assert sim_on.mean_rssi(b, tuple(xy[5]), float(hd[5]), float(t[5])) == pytest.approx(sim_on._mean_many(b, xy, hd, t)[5], abs=1e-9)


def test_pocket_shifts_every_packet_by_pocket_loss():
    r_hand, r_pocket = _resolved("straight"), _resolved("straight", carry="pocket")
    assert r_hand.crowd is None and r_pocket.crowd is not None and r_pocket.crowd.params.crowd_density_per_100m2 == 0
    off, on = _packets(r_hand, 1, False), _packets(r_pocket, 1, True)
    base = {(t, b): v for t, b, v in off}
    d = [base[(t, b)] - v for t, b, v in on]
    assert d and np.allclose(d, r_pocket.crowd.params.pocket_loss_db, atol=1e-9)


def test_unknown_carry_value_raises():
    with pytest.raises(scenario.ScenarioError) as e:
        _resolved("straight", carry="jacket")
    assert "hand" in str(e.value) and "pocket" in str(e.value)


def _crossing_agent():
    """One agent walking across the x axis at x = 2 between t = 0 and t = 10 (speed 1 m/s), crossing at t = 5."""
    return Walk(np.array([0.0, 10.0]), np.array([[2.0, -5.0], [2.0, 5.0]]), "cross")


def test_loss_is_correlated_across_aligned_beacons_but_not_for_the_ar1_term():
    """Receiver at the origin, beacon A at (4, 0) and B at (8, 0) on the same line, one agent crossing at x = 2 (between
    receiver and A): both links are blocked at the same time. Measured sample correlation of the two loss series over
    100 packets: 1.0 (identical series). The AR(1) stand-in (independent per beacon) gives a mean correlation of about 0
    over 200 runs (|mean| < 0.1; value printed below)."""
    p = CrowdParams()
    model = crowd.CrowdModel(p, [_crossing_agent()])
    t = np.linspace(0.0, 10.0, 100)
    rx = np.zeros((100, 2))
    la, lb = model.loss_series(rx, (4.0, 0.0), t), model.loss_series(rx, (8.0, 0.0), t)
    assert la.max() == pytest.approx(10.0) and la.std() > 1.0
    corr = float(np.corrcoef(la, lb)[0, 1])
    assert corr > 0.5, corr
    sig = SignalParams(sigma_people_db=4.0, tau_people_s=2.0, sigma_shadow_db=0.0, sigma_fast_db=0.0, body_loss_db=0.0,
                       beacon_offset_sigma_db=0.0, loss_base=0.0, obstacle_model="none")
    sim = SignalSimulator([Beacon("A", 4.0, 0.0), Beacon("B", 8.0, 0.0)], sig, 3)
    runs = [float(np.corrcoef(sim._temporal(sim.beacons[0], t, k), sim._temporal(sim.beacons[1], t, k))[0, 1]) for k in range(200)]
    ar1 = float(np.mean(runs))
    assert abs(ar1) < 0.1, ar1          # single 100-packet runs scatter (autocorrelated series); the mean over 200 runs is about 0
    print(f"geometric correlation {corr:.3f}, AR(1) correlation {ar1:.3f}")


def test_a_crossing_behind_the_nearer_beacon_blocks_only_the_far_link():
    p = CrowdParams()
    agent = Walk(np.array([0.0, 10.0]), np.array([[6.0, -5.0], [6.0, 5.0]]))
    model = crowd.CrowdModel(p, [agent])
    t = np.array([5.0])
    rx = np.zeros((1, 2))
    assert model.loss_series(rx, (4.0, 0.0), t)[0] == 0.0 and model.loss_series(rx, (8.0, 0.0), t)[0] == pytest.approx(10.0)
