from __future__ import annotations

import math

import pytest

from conftest import DEMO, ROOM, generated, parse
from indooro_sim import observation, scenario
from indooro_sim.params import ObservationParams

OBS = ObservationParams()


@pytest.mark.parametrize("rssi,power,expected_acc,prox", [
    (-59, -59, 0.89976 + 0.111, "near"),            # ratio 1: a * 1 + c
    (-50, -59, (50 / 59) ** 10, "immediate"),      # ratio < 1
    (-80, -59, 0.89976 * (80 / 59) ** 7.7095 + 0.111, "far"),
])
def test_accuracy_reference_values(rssi, power, expected_acc, prox):
    acc = observation.accuracy(rssi, power, OBS)
    assert acc == pytest.approx(expected_acc, rel=1e-12)
    assert observation.proximity(acc, OBS) == prox


def test_accuracy_floor_and_domain():
    assert observation.accuracy(-1, -90, OBS) >= OBS.acc_floor
    with pytest.raises(ValueError):
        observation.accuracy(5, -59, OBS)


def test_every_ranging_line_is_pipeline_valid():
    for sid in ("straight", "standing", "pause"):
        for line in parse(generated(sid, 1, DEMO).recording):
            if line["type"] == "measurement" and line["source"] == "ranging":
                assert line["rssi"] < 0
                assert math.isfinite(line["accuracy"]) and line["accuracy"] > 0
                assert line["proximity"] in ("immediate", "near", "far")


def test_wrong_measured_power_changes_accuracy_only():
    a = [l for l in parse(generated("straight", 1, DEMO).recording) if l["type"] == "measurement"]
    b = [l for l in parse(generated("wrong-measured-power", 1, DEMO).recording) if l["type"] == "measurement"]
    assert [(l["t"], l["beacon"], l["rssi"]) for l in a] == [(l["t"], l["beacon"], l["rssi"]) for l in b]
    assert [l["accuracy"] for l in a] != [l["accuracy"] for l in b]


def test_declared_measured_power_follows_world_p1m():
    s = parse(generated("straight", 1, ROOM).recording)[0]
    assert {b["measuredPower"] for b in s["beacons"]} == {-66}
    sc = scenario.load_scenario("straight")
    sc["world"] = {"p1m_dbm": -60.0}
    assert {b["measuredPower"] for b in parse(generated(sc, 1, ROOM).recording)[0]["beacons"]} == {-60}
