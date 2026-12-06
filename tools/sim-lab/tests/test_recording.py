from __future__ import annotations

import copy
import hashlib
import json

import pytest

from conftest import DEMO, ROOM, generated, parse
from indooro_sim import __version__, generate, scenario


def test_origin_label_and_source():
    lines = parse(generated("straight", 1, ROOM).recording)
    s = lines[0]
    assert s["type"] == "session" and s["origin"] == "simulated" and s["schema"] == "indooro-recording/3"
    assert s["source"]["generator"] == "indooro-sim-lab" and s["source"]["version"] == __version__
    assert s["source"]["seed"] == 1 and s["source"]["scenarioId"] == "straight"
    assert len(s["source"]["parameterHash"]) == 64
    assert not {"app", "deviceModel", "os"} & set(s)
    assert lines[1]["type"] == "layout"


def test_parameter_hash_changes_with_n():
    base = scenario.load_scenario("straight")
    a, b = copy.deepcopy(base), copy.deepcopy(base)
    a["world"] = {"path_loss_n": 2.3}
    b["world"] = {"path_loss_n": 2.9}
    ha = parse(generated(a, 1, ROOM).recording)[0]["source"]["parameterHash"]
    hb = parse(generated(b, 1, ROOM).recording)[0]["source"]["parameterHash"]
    assert ha != hb


def test_replay_layout_has_declared_beacons_matching_measurements():
    g = generated("straight", 1, DEMO)
    layout = json.loads(g.layout)
    beacons = [e for e in layout["elements"] if e["type"] == "beacon"]
    lines = parse(g.recording)
    declared = lines[0]["beacons"]
    assert len(beacons) == len(declared) >= 8
    assert {b["beaconId"] for b in beacons} == {d["id"] for d in declared}
    used = {l["beacon"] for l in lines if l["type"] == "measurement"}
    assert used <= {b["beaconId"] for b in beacons}
    for b in beacons:
        assert {"beaconId", "beaconUUID", "beaconMajor", "beaconMinor", "x", "y"} <= set(b)
    assert not any("x" in l or "y" in l for l in lines if l["type"] == "measurement")
    assert "exportDate" not in layout


def test_misplaced_beacon_declares_offset_but_radiates_from_truth():
    g = generated("misplaced-beacon", 1, DEMO)
    layout = json.loads(g.layout)
    world = json.loads(g.world)
    actual = {b["id"]: b for b in world["beaconsActual"]}["SIM03"]
    declared = {e["beaconId"]: e for e in layout["elements"] if e["type"] == "beacon"}["SIM03"]
    assert declared["x"] == pytest.approx(actual["x"] + 3.0, abs=1e-3) and declared["y"] == pytest.approx(actual["y"], abs=1e-3)
    # the RSSI of SIM03 equals that of the plain straight scenario: it follows the true position
    plain = [l for l in parse(generated("straight", 1, DEMO).recording) if l.get("beacon") == "SIM03"]
    moved = [l for l in parse(g.recording) if l.get("beacon") == "SIM03"]
    assert plain == moved


def test_unknown_declared_beacon_is_invalid_input():
    sc = scenario.load_scenario("straight")
    sc["declared"] = {"positionOffsetsM": {"SIM99": [1, 0]}}
    with pytest.raises(scenario.ScenarioError, match="SIM99"):
        generate.generate(sc, 1, layout=ROOM)


def test_silent_window_for_dead_beacon():
    sc = scenario.load_scenario("straight")
    sc["walker"] = {"kind": "aisle_traverse", "untilS": 150}
    sc["durationS"] = 150
    base = parse(generated(sc, 1, DEMO).recording)
    counts = {}
    for l in base:
        if l["type"] == "measurement":
            counts[l["beacon"]] = counts.get(l["beacon"], 0) + 1
    loud = max(counts, key=counts.get)
    sc = copy.deepcopy(sc)
    sc["events"] = [{"kind": "beacon_dead", "beacon": loud, "fromS": 60, "toS": 120}]
    lines = parse(generated(sc, 1, DEMO).recording)
    t0 = lines[0]["t"]
    mine = [l["t"] - t0 for l in lines if l.get("beacon") == loud]
    before = [l["t"] - t0 for l in base if l.get("beacon") == loud and 60 < l["t"] - t0 <= 120]
    assert before, "the beacon is heard in the window without the event"
    assert mine and not [t for t in mine if 60 < t <= 120]


def test_flaky_beacon_loses_packets():
    sc = scenario.load_scenario("standing")
    base = [l for l in parse(generated(sc, 1, ROOM).recording) if l.get("beacon") == "SIM01"]
    sc2 = copy.deepcopy(sc)
    sc2["events"] = [{"kind": "beacon_flaky", "beacon": "SIM01", "fromS": 0, "lossProb": 0.9}]
    flaky = [l for l in parse(generated(sc2, 1, ROOM).recording) if l.get("beacon") == "SIM01"]
    assert len(flaky) < len(base)


def test_truth_lines_once_per_second_continuous():
    lines = parse(generated("standing", 1, ROOM).recording)
    t0 = lines[0]["t"]
    cont = [l for l in lines if l["type"] == "truth" and l["kind"] == "continuous"]
    assert [round(l["t"] - t0, 3) for l in cont] == [float(i) for i in range(121)]


def test_lines_sorted_with_truth_before_measurement():
    lines = parse(generated("straight", 1, DEMO).recording)[2:]
    assert [l["t"] for l in lines] == sorted(l["t"] for l in lines)
    for a, b in zip(lines, lines[1:]):
        if a["t"] == b["t"]:
            assert not (a["type"] == "measurement" and b["type"] == "truth")


def test_rssi_packets_mode_has_no_accuracy():
    sc = scenario.load_scenario("straight")
    sc["device"] = {"mode": "rssi_packets"}
    m = [l for l in parse(generated(sc, 1, ROOM).recording) if l["type"] == "measurement"]
    assert m and all(l["source"] == "rssi" and "accuracy" not in l and "proximity" not in l for l in m)


def test_output_has_no_absolute_path_or_clock():
    g = generated("straight", 1, DEMO)
    for text in (g.recording, g.layout, g.world):
        assert "/home" not in text and "/tmp" not in text and "\r" not in text


def test_version_matches_pyproject():
    import tomllib
    from conftest import SIMLAB_ROOT
    assert tomllib.loads((SIMLAB_ROOT / "pyproject.toml").read_text())["project"]["version"] == __version__
