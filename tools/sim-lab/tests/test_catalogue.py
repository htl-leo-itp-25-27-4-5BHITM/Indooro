"""Catalogue: every scenario generates on both built-in layouts and the recording validates."""
from __future__ import annotations

import json

import jsonschema
import pytest

from conftest import DEMO, ROOM, generated, parse
from indooro_sim import scenario
from indooro_sim.layout import grid_from_layout

IDS = ["standing", "straight", "aisle-change", "u-turn", "pass-beacon", "pause", "sparse-area", "beacons-dead",
       "misplaced-beacon", "wrong-measured-power", "device-offset", "crowd-body", "slow-interval"]
MOTION_IDS = ["motion-straight", "motion-pause-tour", "motion-undercount-cart", "motion-compass-disturbed",
              "motion-north-offset"]
CROWD_IDS = ["crowd-light", "crowd-busy", "crowd-pocket"]
ALL_IDS = IDS + MOTION_IDS + CROWD_IDS
WORLDS = ["nominal", "pessimistic", "optimistic"]


def test_catalogue_is_the_defined_set():
    assert sorted(scenario.catalogue_ids()) == sorted(ALL_IDS)
    assert scenario.world_names() == sorted(WORLDS)


@pytest.mark.parametrize("layout", [DEMO, ROOM])
@pytest.mark.parametrize("sid", ALL_IDS)
def test_scenario_generates_and_validates(sid, layout, conformance, recording_schema, anonymized):
    g = generated(sid, 1, layout)
    text = g.recording
    violations, _warnings = conformance.check_text(recording_schema, text)
    assert violations == []
    validator = jsonschema.Draft202012Validator(recording_schema)
    for line in parse(text):
        assert not list(validator.iter_errors(line)), line
    assert anonymized.check_lines(anonymized.split_lines(text)) == []
    assert conformance.resolve_origin(parse(text)[0]) == "simulated"


@pytest.mark.parametrize("layout", [DEMO, ROOM])
@pytest.mark.parametrize("sid", ALL_IDS)
def test_truth_is_walkable(sid, layout):
    g = generated(sid, 1, layout)
    grid = grid_from_layout(json.loads(g.layout))
    truth = [l for l in parse(g.recording) if l["type"] == "truth"]
    assert truth
    for l in truth:
        assert grid.walkable((int(l["x"]), int(l["y"]))), (sid, l)


@pytest.mark.parametrize("world", WORLDS)
def test_named_worlds_generate(world, conformance, recording_schema):
    g = generated("straight", 1, ROOM, world)
    assert conformance.check_text(recording_schema, g.recording)[0] == []


def test_world_files_hold_middle_low_high_of_the_registry():
    from indooro_sim import params
    for name in WORLDS:
        doc = json.loads((scenario.SCENARIO_DIR / "worlds" / f"{name}.json").read_text(encoding="utf-8"))
        assert doc["name"] == name and doc["params"]
        for key, value in doc["params"].items():
            s = params.PARAMS[key]
            bad, good = (s.low, s.high) if s.bad_end == "low" else (s.high, s.low)
            expect = {"nominal": round((s.low + s.high) / 2, 6), "pessimistic": bad, "optimistic": good}[name]
            assert value == pytest.approx(expect), (name, key)
    nominal = json.loads((scenario.SCENARIO_DIR / "worlds/nominal.json").read_text(encoding="utf-8"))["params"]
    assert all(nominal[k] == pytest.approx(params.PARAMS[k].value) for k in nominal), "nominal equals the registry defaults"


def test_pause_has_standing_windows():
    g = generated("pause", 1, DEMO)
    truth = [l for l in parse(g.recording) if l["type"] == "truth" and l.get("kind") == "continuous"]
    windows, run = [], 1
    for a, b in zip(truth, truth[1:]):
        if (a["x"], a["y"]) == (b["x"], b["y"]):
            run += 1
        else:
            windows.append(run)
            run = 1
    windows.append(run)
    long_windows = [w for w in windows if (w - 1) >= 8]  # n truth points = n - 1 seconds standing
    assert len(long_windows) >= 5
    assert sum(1 for l in parse(g.recording) if l["type"] == "truth" and "marker" in l) >= 5


def test_aisle_change_visits_two_aisles_in_order():
    seq = json.loads(generated("aisle-change", 1, DEMO).world)["walk"]["aisleIds"]
    assert len(set(seq)) >= 2 and seq[0] != seq[-1]


def test_beacons_dead_events_silence_beacons():
    g = generated("beacons-dead", 1, DEMO)
    lines = parse(g.recording)
    t0 = lines[0]["t"]
    m = [l for l in lines if l["type"] == "measurement"]
    assert not [l for l in m if l["beacon"] == "SIM01"]
    for b in ("SIM02", "SIM03", "SIM04"):
        assert not [l for l in m if l["beacon"] == b and 90 < l["t"] - t0 <= 150]


@pytest.mark.parametrize("layout", [DEMO, ROOM])
@pytest.mark.parametrize("sid", MOTION_IDS)
def test_motion_scenarios_have_heading_and_step_lines(sid, layout):
    lines = parse(generated(sid, 1, layout).recording)
    assert [l for l in lines if l["type"] == "heading"]
    steps = [l for l in lines if l["type"] == "step"]
    assert steps[0]["steps"] == 0 and steps[-1]["steps"] > 0, (sid, layout)


def test_motion_scenarios_are_motion_scenarios():
    for sid in MOTION_IDS:
        assert scenario.load_scenario(sid)["motion"]["profile"] == "nominal"


def test_non_motion_scenarios_have_no_motion_key_and_no_motion_lines():
    for sid in ("straight", "pause"):
        assert "motion" not in scenario.load_scenario(sid)
        assert not [l for l in parse(generated(sid, 1, ROOM).recording) if l["type"] in ("step", "heading")]


def _mean_rssi(g, beacon=None):
    vals = {}
    for l in parse(g.recording):
        if l["type"] == "measurement":
            vals.setdefault(l["beacon"]["id"] if isinstance(l.get("beacon"), dict) else l["beacon"], []).append(l["rssi"])
    return {k: sum(v) / len(v) for k, v in vals.items()}


@pytest.mark.parametrize("layout", [DEMO, ROOM])
def test_crowd_busy_lowers_the_mean_rssi_of_at_least_one_beacon(layout):
    from indooro_sim import generate
    busy = _mean_rssi(generated("crowd-busy", 1, layout))
    without = _mean_rssi(generate.generate("crowd-busy", 1, layout=layout, crowd="off"))
    common = set(busy) & set(without)
    assert common and any(busy[b] < without[b] - 0.01 for b in common), (layout, busy, without)
