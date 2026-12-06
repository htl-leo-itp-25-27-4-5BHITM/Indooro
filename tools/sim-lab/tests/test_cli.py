from __future__ import annotations

import json
import subprocess
import sys

from indooro_sim import limits


def run(*args):
    return subprocess.run([sys.executable, "-m", "indooro_sim.cli", *args], capture_output=True, text=True)


def test_cli_does_not_import_research_prototypes():
    code = ("import sys, indooro_sim.cli; "
            "bad = [m for m in ('indooro_sim.estimators', 'indooro_sim.metrics', 'scipy') if m in sys.modules]; "
            "sys.exit(1 if bad else 0)")
    r = subprocess.run([sys.executable, "-c", code], capture_output=True, text=True)
    assert r.returncode == 0, r.stderr


def test_generate_writes_three_files(tmp_path):
    r = run("generate", "straight", "--seed", "1", "--out", str(tmp_path), "--layout", "builtin:testroom")
    assert r.returncode == 0, r.stderr
    assert sorted(p.name for p in tmp_path.iterdir()) == ["straight-seed1.jsonl", "straight-seed1.layout.json",
                                                         "straight-seed1.world.json"]
    assert str(tmp_path) not in r.stdout


def test_missing_scenario_lists_ids():
    r = run("generate", "does-not-exist", "--seed", "1", "--out", "X")
    assert r.returncode == 2
    assert "straight" in r.stderr and "beacons-dead" in r.stderr


def test_missing_arguments_exit_2():
    assert run("generate", "straight").returncode == 2
    assert run().returncode == 2


def test_unknown_layout_and_world_exit_2(tmp_path):
    assert run("generate", "straight", "--seed", "1", "--out", str(tmp_path), "--layout", "builtin:nope").returncode == 2
    assert run("generate", "straight", "--seed", "1", "--out", str(tmp_path), "--world", "nope").returncode == 2


def test_describe_params_json_entries_complete():
    r = run("describe", "params", "--format", "json")
    assert r.returncode == 0
    for e in json.loads(r.stdout):
        assert e["value"] is not None and e["unit"] and e["low"] is not None and e["high"] is not None
        assert e["sourceClass"] in ("literature", "external_data", "assumption") and e["refs"]


def test_describe_params_markdown_flag_equals_format():
    assert run("describe", "params", "--markdown").stdout == run("describe", "params", "--format", "markdown").stdout


def test_describe_limits_markdown_has_the_section():
    r = run("describe", "limits", "--format", "markdown")
    assert r.returncode == 0 and "## What the simulator cannot represent" in r.stdout
    assert r.stdout == limits.markdown()


def test_describe_scenarios_lists_all():
    ids = [e["id"] for e in json.loads(run("describe", "scenarios").stdout)]
    assert len(ids) == 21 and "crowd-body" in ids and "crowd-busy" in ids  # 13 BLE + 5 motion + 3 crowd (EP-59)


def test_validate_ok_and_invalid(tmp_path):
    good = tmp_path / "g.json"
    good.write_text(json.dumps({"schema": "indooro-sim-scenario/1", "id": "x", "layout": {"builtin": "testroom"},
                                "walker": {"kind": "stand"}}))
    assert run("validate", str(good)).returncode == 0
    bad = tmp_path / "b.json"
    bad.write_text("{not json")
    assert run("validate", str(bad)).returncode == 2
    assert run("validate", str(tmp_path / "missing.json")).returncode == 2


def test_named_world_changes_the_parameter_hash(tmp_path):
    hashes = []
    for w in ("nominal", "pessimistic"):
        out = tmp_path / w
        assert run("generate", "straight", "--seed", "1", "--out", str(out), "--layout", "builtin:testroom", "--world", w).returncode == 0
        hashes.append(json.loads((out / "straight-seed1.jsonl").read_text().splitlines()[0])["source"]["parameterHash"])
    assert hashes[0] != hashes[1]
