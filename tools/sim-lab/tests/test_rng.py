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
