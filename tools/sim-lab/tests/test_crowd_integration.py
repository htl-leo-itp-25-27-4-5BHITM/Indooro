"""Crowd in scenario, recording and CLI (EP-59 tasks 4.1; design D6, D9 tests 5 and 7)."""
from __future__ import annotations

import hashlib
import json
import subprocess
import sys

import pytest

from conftest import DEMO, ROOM, parse
from indooro_sim import generate, scenario
from indooro_sim.cli import main

# EP-08 golden digest of `straight`, seed 1, testroom (the same constant as test_golden_and_performance.py)
EP08_GOLDEN = "ae0ad0ad6911a79ca7aef26c05e3200e5602446b49b3e47c43ffaa2973ef6eb7"


def _digest(g) -> str:
    return hashlib.sha256((g.recording + g.layout + g.world).encode("utf-8")).hexdigest()


def _hash(g) -> str:
    return parse(g.recording)[0]["source"]["parameterHash"]


def test_no_key_gives_the_ep08_output_and_world_has_no_crowd_section():
    g = generate.generate("straight", 1, layout=ROOM)
    assert _digest(g) == EP08_GOLDEN
    assert "crowd" not in json.loads(g.world) and "crowd" not in json.loads(g.world)["parameters"]


def test_crowd_off_equals_the_scenario_without_the_key():
    plain = scenario.load_scenario("pause")
    with_crowd = dict(plain, crowd={"profile": "busy"})
    off = generate.generate(with_crowd, 1, layout=ROOM, crowd="off")
    base = generate.generate(plain, 1, layout=ROOM)
    assert (off.recording, off.layout, off.world) == (base.recording, base.layout, base.world)
    assert generate.generate(with_crowd, 1, layout=ROOM).recording != base.recording


def test_command_line_profile_wins_over_the_file_profile():
    sc = dict(scenario.load_scenario("pause"), crowd={"profile": "light"})
    a = generate.generate(sc, 1, layout=DEMO, crowd="busy")
    b = generate.generate("crowd-busy", 1, layout=DEMO)
    assert a.recording.split("\n", 1)[1] == b.recording.split("\n", 1)[1]


def test_schema_rejects_unknown_crowd_key_and_bad_profile():
    doc = scenario.load_scenario("crowd-busy")
    for bad in ({"profile": "busy", "colour": 1}, {"profile": "packed"}, {"carry_mode": "pocket"}):
        doc["crowd"] = bad
        assert scenario.validate_scenario(doc), bad
    doc["crowd"] = {"profile": "busy", "crowd_loss_db": 12}
    assert scenario.validate_scenario(doc) == []
    doc["device"]["carry"] = "jacket"
    assert scenario.validate_scenario(doc)


def test_two_runs_are_byte_identical_and_the_seed_matters():
    a, b = generate.generate("crowd-busy", 1, layout=DEMO), generate.generate("crowd-busy", 1, layout=DEMO)
    assert (a.recording, a.layout, a.world) == (b.recording, b.layout, b.world)
    assert generate.generate("crowd-busy", 2, layout=DEMO).recording != a.recording


def test_world_provenance_and_parameter_hash():
    on, off = generate.generate("crowd-busy", 1, layout=DEMO), generate.generate("crowd-busy", 1, layout=DEMO, crowd="off")
    world = json.loads(on.world)
    assert world["origin"] == "simulated" and parse(on.recording)[0]["origin"] == "simulated"
    c = world["crowd"]
    assert c["profile"] == "busy" and c["origin"] == "simulated" and c["agentCount"] > 0 and c["walkableAreaM2"] > 0
    assert c["parameters"]["crowd_density_per_100m2"]["value"] == 3.0
    assert c["parameters"]["crowd_loss_db"]["class"] == "literature" and c["parameters"]["crowd_edge_m"]["class"] == "assumption"
    assert _hash(on) != _hash(off)
    plain_a, plain_b = generate.generate("pause", 1, layout=DEMO), generate.generate("pause", 1, layout=DEMO)
    assert _hash(plain_a) == _hash(plain_b)


def test_crowd_changes_only_measurements_and_the_hash():
    on = parse(generate.generate("crowd-busy", 1, layout=DEMO).recording)
    off = parse(generate.generate("crowd-busy", 1, layout=DEMO, crowd="off").recording)
    assert [l for l in on if l["type"] == "truth"] == [l for l in off if l["type"] == "truth"]
    assert [l for l in on if l["type"] == "measurement"] != [l for l in off if l["type"] == "measurement"]
    assert not any(l["type"] not in ("session", "layout", "truth", "measurement") for l in on)


def test_cli_dump_crowd_writes_agents_and_changes_nothing_else(tmp_path):
    args = ["generate", "crowd-busy", "--seed", "1", "--layout", ROOM]
    assert main(args + ["--out", str(tmp_path / "a")]) == 0
    assert main(args + ["--out", str(tmp_path / "b"), "--dump-crowd"]) == 0
    assert not (tmp_path / "a" / "crowd-agents.jsonl").exists()
    rows = [json.loads(l) for l in (tmp_path / "b" / "crowd-agents.jsonl").read_text().splitlines()]
    assert rows and set(rows[0]) == {"agent", "t", "x", "y"}
    for name in ("crowd-busy-seed1.jsonl", "crowd-busy-seed1.layout.json", "crowd-busy-seed1.world.json"):
        assert (tmp_path / "a" / name).read_bytes() == (tmp_path / "b" / name).read_bytes()


def test_cli_crowd_and_carry_flags(tmp_path, capsys):
    assert main(["generate", "straight", "--seed", "1", "--out", str(tmp_path / "x"), "--crowd", "normal", "--carry", "pocket"]) == 0
    world = json.loads((tmp_path / "x" / "straight-seed1.world.json").read_text())
    assert world["crowd"]["profile"] == "normal" and world["crowd"]["parameters"]["carry_mode"]["value"] == "pocket"
    assert main(["generate", "straight", "--seed", "1", "--out", str(tmp_path / "y"), "--carry", "pocket"]) == 0
    assert json.loads((tmp_path / "y" / "straight-seed1.world.json").read_text())["crowd"]["agentCount"] == 0


def test_describe_limits_names_the_crowd_limits(capsys):
    assert main(["describe", "limits", "--format", "markdown"]) == 0
    out = capsys.readouterr().out.lower()
    for needle in ("planar", "beacon height", "independen"):
        assert needle in out
