from __future__ import annotations

import numpy as np
import pytest

from indooro_sim import rng


def test_same_inputs_same_draws():
    a = rng.stream(7, "shadow", "SIM01").random(5)
    b = rng.stream(7, "shadow", "SIM01").random(5)
    assert np.array_equal(a, b)


def test_keys_names_and_seeds_are_independent():
    base = rng.stream(7, "shadow", "SIM01").random(5)
    for other in (rng.stream(7, "shadow", "SIM02"), rng.stream(7, "packets", "SIM01"), rng.stream(8, "shadow", "SIM01")):
        assert not np.array_equal(base, other.random(5))


def test_adding_a_key_does_not_change_other_keys():
    ids = ["SIM%02d" % i for i in range(1, 9)]
    full = {i: rng.stream(3, "unit", i).normal() for i in ids}
    reduced = {i: rng.stream(3, "unit", i).normal() for i in ids if i != "SIM05"}
    assert all(full[i] == reduced[i] for i in reduced)


def test_global_state_is_not_used():
    np.random.seed(1)
    a = rng.stream(1, "walker").random(3)
    np.random.seed(2)
    assert np.array_equal(a, rng.stream(1, "walker").random(3))


def test_invalid_keys():
    with pytest.raises(TypeError):
        rng.stream(1, "walker", 1.5)
    with pytest.raises(ValueError):
        rng.stream(-1, "walker")


def test_motion_stream_is_deterministic_and_has_its_own_id():
    assert rng.STREAM_ID["motion"] == 9 and len(set(rng.STREAM_ID.values())) == len(rng.STREAM_ID)
    for key in ("person", "step", "heading"):
        a = rng.stream(5, "motion", key).random(6)
        assert np.array_equal(a, rng.stream(5, "motion", key).random(6))
    keys = [rng.stream(5, "motion", k).random(4).tolist() for k in ("person", "step", "heading")]
    assert len({tuple(k) for k in keys}) == 3
    assert not np.array_equal(rng.stream(5, "motion", "step").random(4), rng.stream(6, "motion", "step").random(4))


def test_motion_stream_is_independent_of_ble_streams():
    before = {k: rng.stream(9, "motion", k).normal(size=5) for k in ("person", "step", "heading")}
    for name in ("shadow", "unit", "packets", "failures"):       # BLE streams, any beacon key set
        for beacon in ("SIM01", "SIM02", "SIM99"):
            rng.stream(9, name, beacon).random(100)
    after = {k: rng.stream(9, "motion", k).normal(size=5) for k in ("person", "step", "heading")}
    assert all(np.array_equal(before[k], after[k]) for k in before)
    assert not np.array_equal(rng.stream(9, "motion", "step").random(5), rng.stream(9, "packets", "step").random(5))


def test_crowd_stream_is_keyed_by_agent_index_only():
    """EP-59: the stream `crowd` is deterministic, independent of other streams and of other agent indices."""
    assert rng.STREAM_ID["crowd"] not in {v for k, v in rng.STREAM_ID.items() if k != "crowd"}
    a = rng.stream(5, "crowd", 3).random(6)
    assert np.array_equal(a, rng.stream(5, "crowd", 3).random(6))
    assert not np.array_equal(a, rng.stream(5, "crowd", 4).random(6))
    assert not np.array_equal(a, rng.stream(5, "people", 3).random(6))
    # drawing agent 4 first (or adding a beacon stream) does not change agent 3
    rng.stream(5, "crowd", 4).random(100)
    rng.stream(5, "shadow", "SIM99").random(100)
    assert np.array_equal(a, rng.stream(5, "crowd", 3).random(6))
