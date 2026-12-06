"""Motion in scenario, recording and CLI (EP-27 design D1, D6, D7, D8)."""
from __future__ import annotations

import hashlib
import json
import subprocess
import sys

import pytest

from conftest import DEMO, ROOM, generated, parse
from indooro_sim import generate, scenario
from indooro_sim import recording as rec

EP08_GOLDEN = "ae0ad0ad6911a79ca7aef26c05e3200e5602446b49b3e47c43ffaa2973ef6eb7"   # straight, seed 1, testroom
MOTION_TYPES = ("step", "heading")


def ble_only(text: str) -> list[str]:
    """Lines without step, heading and the session line."""
    return [l for l in text.splitlines() if json.loads(l)["type"] not in MOTION_TYPES + ("session",)]


def straight_with(motion=None, **top):
    doc = scenario.load_scenario("straight")
    if motion is not None:
        doc["motion"] = motion
    doc.update(top)
    return doc


def test_no_motion_key_is_byte_identical_to_the_ep08_output():
    g = generate.generate("straight", 1, layout=ROOM)
    assert hashlib.sha256((g.recording + g.layout + g.world).encode()).hexdigest() == EP08_GOLDEN
    assert not [l for l in parse(g.recording) if l["type"] in MOTION_TYPES]
    assert "motion" not in json.loads(g.world)


def test_motion_leaves_ble_and_truth_lines_byte_identical():
    plain = generate.generate("straight", 1, layout=ROOM)
    moved = generate.generate("straight", 1, layout=ROOM, motion="nominal")
    assert ble_only(moved.recording) == ble_only(plain.recording)
    assert moved.layout == plain.layout
    assert any(json.loads(l)["type"] in MOTION_TYPES for l in moved.recording.splitlines())
    p, m = parse(plain.recording)[0], parse(moved.recording)[0]
    assert p["source"]["parameterHash"] != m["source"]["parameterHash"]
    assert m["origin"] == "simulated" and {k: v for k, v in m["source"].items() if k != "parameterHash"} == \
        {k: v for k, v in p["source"].items() if k != "parameterHash"}


def test_world_json_lists_the_effective_motion_parameters():
    g = generate.generate(straight_with({"profile": "pessimistic", "p_miss": 0.1, "cart": True}), 1, layout=ROOM)
    m = json.loads(g.world)["motion"]
    assert m["profile"] == "pessimistic" and m["overrides"] == {"p_miss": 0.1} and m["cart"] is True
    assert m["parameters"]["p_miss"] == {"value": 0.1, "unit": "prob", "class": "assumption"}
    assert m["parameters"]["step_latency_s"]["value"] == 2.0
    assert len(m["parameters"]) == 19 and all(v["class"] == "assumption" for v in m["parameters"].values())


def test_cli_off_overrides_the_file_and_profile_overrides_the_profile():
    doc = straight_with({"profile": "pessimistic"})
    off = generate.generate(doc, 1, layout=ROOM, motion="off")
    assert not [l for l in parse(off.recording) if l["type"] in MOTION_TYPES]
    assert off.recording == generate.generate("straight", 1, layout=ROOM).recording
    kept = json.loads(generate.generate(doc, 1, layout=ROOM).world)["motion"]["profile"]
    swapped = json.loads(generate.generate(doc, 1, layout=ROOM, motion="optimistic").world)["motion"]["profile"]
    assert (kept, swapped) == ("pessimistic", "optimistic")


def test_cli_motion_flag(tmp_path):
    run = lambda *a: subprocess.run([sys.executable, "-m", "indooro_sim.cli", *a], capture_output=True, text=True)
    r = run("generate", "straight", "--seed", "1", "--out", str(tmp_path / "a"), "--layout", ROOM, "--motion", "nominal")
    assert r.returncode == 0, r.stderr
    text = (tmp_path / "a" / "straight-seed1.jsonl").read_text()
    assert '"type":"heading"' in text and '"type":"step"' in text
    r = run("generate", "straight", "--seed", "1", "--out", str(tmp_path / "b"), "--layout", ROOM, "--motion", "turbo")
    assert r.returncode == 2 and "turbo" in r.stderr


def test_unknown_motion_key_and_out_of_range_are_invalid_input(tmp_path):
    assert any("stride" in p for p, _ in scenario.validate_scenario(straight_with({"stride": 1})))
    f = tmp_path / "s.json"
    f.write_text(json.dumps(straight_with({"stride": 1})), encoding="utf-8")
    with pytest.raises(scenario.ScenarioError) as e:
        scenario.load_scenario_file(f)
    assert "stride" in str(e.value)
    with pytest.raises(scenario.ScenarioError) as e:
        scenario.resolve(straight_with({"p_miss": 0.9}))
    assert "p_miss" in str(e.value)


def test_ble_plan_change_leaves_motion_lines_unchanged():
    base = scenario.load_scenario("motion-straight")
    full = generate.generate(base, 7, layout=DEMO)
    fewer = dict(base)
    fewer["beacons"] = {**base["beacons"], "maxCount": len(json.loads(full.world)["beaconsActual"]) - 1}
    less = generate.generate(fewer, 7, layout=DEMO)
    assert less.recording != full.recording

    def motion_lines(g):
        return [l for l in g.recording.splitlines() if json.loads(l)["type"] in MOTION_TYPES]
    assert motion_lines(full) == motion_lines(less) and motion_lines(full)
    world = scenario.load_scenario("motion-straight")
    world["world"] = {"sigma_shadow_db": 7.0, "path_loss_n": 2.6}
    assert motion_lines(generate.generate(world, 7, layout=DEMO)) == motion_lines(full)


def test_rerun_is_byte_identical_and_seed_changes_motion(tmp_path):
    a = generate.generate("motion-straight", 7, layout=ROOM)
    b = generate.generate("motion-straight", 7, layout=ROOM)
    assert (a.recording, a.layout, a.world) == (b.recording, b.layout, b.world)
    c = generate.generate("motion-straight", 8, layout=ROOM)
    mot = lambda g: [l for l in g.recording.splitlines() if json.loads(l)["type"] in MOTION_TYPES]
    assert mot(a) != mot(c)
    run = lambda out: subprocess.run([sys.executable, "-m", "indooro_sim.cli", "generate", "motion-straight", "--seed", "7",
                                      "--out", str(out)], capture_output=True, text=True)
    assert run(tmp_path / "A").returncode == 0 and run(tmp_path / "B").returncode == 0
    for f in (tmp_path / "A").iterdir():
        assert f.read_bytes() == (tmp_path / "B" / f.name).read_bytes()


def test_hash_changes_with_a_motion_parameter():
    def h(p):
        g = generate.generate(straight_with({"profile": "nominal", "p_miss": p}), 7, layout=ROOM)
        return parse(g.recording)[0]["source"]["parameterHash"], json.loads(g.world)["motion"]["parameters"]["p_miss"]["value"]
    (h1, v1), (h2, v2) = h(0.03), h(0.04)
    assert h1 != h2 and (v1, v2) == (0.03, 0.04)


def test_line_order_truth_heading_step_measurement_on_equal_t():
    lines = [{"type": "measurement", "t": 5.0, "beacon": "SIM01"}, {"type": "step", "t": 5.0},
             {"type": "heading", "t": 5.0}, {"type": "truth", "t": 5.0, "kind": "continuous"},
             {"type": "step", "t": 4.0}]
    assert [l["type"] for l in rec.order_lines(lines)] == ["step", "truth", "heading", "step", "measurement"]
    parsed = parse(generated("motion-straight", 1, ROOM).recording)
    ts = [l["t"] for l in parsed[2:]]
    assert ts == sorted(ts)
    rank = {"truth": 0, "heading": 1, "step": 2, "measurement": 3}
    for a, b in zip(parsed[2:], parsed[3:]):
        if a["t"] == b["t"]:
            assert rank[a["type"]] <= rank[b["type"]]


def test_counter_reset_event_through_the_scenario():
    doc = straight_with({"profile": "nominal", "p_miss": 0.0}, durationS=60,
                        events=[{"kind": "step_counter_reset", "atS": 10}])
    doc["walker"] = {"kind": "aisle_traverse"}
    lines = [l for l in parse(generate.generate(doc, 1, layout=DEMO).recording) if l["type"] == "step"]
    t0 = parse(generate.generate(doc, 1, layout=DEMO).recording)[0]["t"]
    drops = [b for a, b in zip(lines, lines[1:]) if b["steps"] < a["steps"]]
    assert len(drops) == 1 and 10 <= drops[0]["t"] - t0 <= 10 + 1.0 + 0.8 + 1e-6
    # an event without atS is invalid, and without motion the event changes nothing but the hash
    bad = straight_with({"profile": "nominal"}, events=[{"kind": "step_counter_reset"}])
    assert scenario.validate_scenario(bad)
    plain = generate.generate(straight_with(events=[{"kind": "step_counter_reset", "atS": 10}]), 1, layout=ROOM)
    assert not [l for l in parse(plain.recording) if l["type"] in MOTION_TYPES]


def test_motion_lines_use_the_app_record_keys():
    lines = parse(generated("motion-straight", 1, DEMO).recording)
    step = next(l for l in lines if l["type"] == "step" and l["steps"] > 0)
    head = next(l for l in lines if l["type"] == "heading")
    assert set(step) == {"type", "t", "steps", "distance", "source"} and step["source"] == "pedometer"
    assert set(head) == {"type", "t", "degrees", "accuracy", "source"} and head["source"] == "compass"
    first = next(l for l in lines if l["type"] == "step")
    assert first["steps"] == 0 and first["t"] == lines[0]["t"]


def test_motion_recordings_pass_conformance_and_anonymization(conformance, recording_schema, anonymized):
    for sid in ("motion-straight", "motion-compass-disturbed", "motion-undercount-cart"):
        text = generated(sid, 1, ROOM).recording
        assert conformance.check_text(recording_schema, text)[0] == []
        assert anonymized.check_lines(anonymized.split_lines(text)) == []
