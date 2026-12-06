"""Exit codes, errors without output files, help, replay failure (spec: Inputs are validated; Replay failure)."""
from __future__ import annotations

import hashlib
import os
import subprocess
import sys
from pathlib import Path

import pytest

from .conftest import DATA, MINI_LAYOUT

SIMLAB_ROOT = Path(__file__).resolve().parents[2]


def sha(p):
    return hashlib.sha256(Path(p).read_bytes()).hexdigest()


def run(*args, env=None):
    e = dict(os.environ, **(env or {}))
    if "INDOORO_REPLAY_BIN" not in (env or {}):
        e.pop("INDOORO_REPLAY_BIN", None)
    r = subprocess.run([sys.executable, "-m", "indooro_sim.cli", "plan-optimize", *map(str, args)], capture_output=True, text=True, env=e,
                       cwd=SIMLAB_ROOT, timeout=600)
    return r.returncode, r.stdout, r.stderr


def test_help_lists_the_documented_options():
    rc, out, _ = run("--help")
    assert rc == 0
    for opt in ("--layout", "--budget", "--baseline-plan", "--fixed-plan", "--candidates-csv", "--suite", "--strategy", "--max-evals",
                "--time-limit-min", "--no-replay", "--seed", "--out"):
        assert opt in out


def test_budget_below_fixed_exits_2_and_writes_nothing(tmp_path):
    fixed = tmp_path / "fixed.csv"
    fixed.write_text("minor,x_m,y_m,mount,notes\n" + "".join(f"{i},{i + 1},3,wall,\n" for i in range(1, 9)))
    out = tmp_path / "o"
    rc, _, err = run("--layout", MINI_LAYOUT, "--budget", 6, "--fixed-plan", fixed, "--no-replay", "--out", out)
    assert rc == 2 and "E_BUDGET_BELOW_FIXED" in err and not out.exists()


def test_position_outside_the_layout_exits_2(tmp_path):
    base = tmp_path / "base.csv"
    base.write_text("minor,x_m,y_m,mount,notes\n1,3,3,wall,\n9,55,2,wall,\n")
    out = tmp_path / "o"
    rc, _, err = run("--layout", MINI_LAYOUT, "--budget", 5, "--baseline-plan", base, "--no-replay", "--out", out)
    assert rc == 2 and "E_PLAN_OUTSIDE_LAYOUT" in err and "minor 9" in err and not out.exists()


def test_no_candidates_exits_2(tmp_path):
    out = tmp_path / "o"
    rc, _, err = run("--layout", MINI_LAYOUT, "--budget", 5, "--planner-dir", tmp_path, "--no-replay", "--out", out)
    assert rc == 2 and "E_NO_CANDIDATES" in err and not out.exists()


def test_candidates_csv_replaces_the_planner(tmp_path):
    cand = tmp_path / "c.csv"
    cand.write_text("id,x_m,y_m,mount,notes\n" + "".join(f"{i},{2 + 2 * i},{2 + (i % 3) * 5},wall,\n" for i in range(10)))
    base = tmp_path / "base.csv"
    base.write_text("minor,x_m,y_m,mount,notes\n1,3,3,wall,\n2,9,3,wall,\n3,15,3,wall,\n")
    out = tmp_path / "o"
    rc, _, err = run("--layout", MINI_LAYOUT, "--budget", 4, "--planner-dir", tmp_path, "--candidates-csv", cand, "--baseline-plan", base, "--no-replay", "--out", out)
    assert rc == 0, err
    import json
    doc = json.loads((out / "plan-proposal.json").read_text())
    assert doc["candidates"]["source"] == "c.csv" and doc["candidates"]["count"] == 10


def test_budget_larger_than_candidates_exits_2(tmp_path):
    rc, _, err = run("--layout", MINI_LAYOUT, "--budget", 200, "--no-replay", "--out", tmp_path / "o")
    assert rc == 2 and "E_BUDGET_EXCEEDS_CANDIDATES" in err


def test_invalid_budget_and_seed_overlap_exit_2(tmp_path):
    rc, _, err = run("--layout", MINI_LAYOUT, "--budget", 0, "--no-replay", "--out", tmp_path / "o")
    assert rc == 2 and "E_BUDGET_INVALID" in err
    import json
    suite = json.loads((SIMLAB_ROOT / "optimize/suites/quick.json").read_text())
    suite["seeds"] = [1001]
    for w in suite["worlds"]:
        w["file"] = str((SIMLAB_ROOT / "optimize/suites" / w["file"]).resolve())
    sp = tmp_path / "s.json"
    sp.write_text(json.dumps(suite))
    rc, _, err = run("--layout", MINI_LAYOUT, "--budget", 5, "--suite", sp, "--no-replay", "--out", tmp_path / "o")
    assert rc == 2 and "E_SEED_OVERLAP" in err


def test_design_seeds_must_not_overlap_the_held_out_suite(tmp_path, stub_bin):
    import json
    held = json.loads((SIMLAB_ROOT / "plan_eval/suites/quick.json").read_text())
    held["seeds"] = [3001, 2]
    for w in held["worlds"]:
        w["file"] = str((SIMLAB_ROOT / "plan_eval/suites" / w["file"]).resolve())
    hp = tmp_path / "held.json"
    hp.write_text(json.dumps(held))
    suite = json.loads((SIMLAB_ROOT / "optimize/suites/quick.json").read_text())
    suite["heldOutSuite"] = str(hp)
    for w in suite["worlds"]:
        w["file"] = str((SIMLAB_ROOT / "optimize/suites" / w["file"]).resolve())
    sp = tmp_path / "s.json"
    sp.write_text(json.dumps(suite))
    rc, _, err = run("--layout", MINI_LAYOUT, "--budget", 5, "--suite", sp, "--replay-bin", stub_bin, "--out", tmp_path / "o")
    assert rc == 2 and "E_SEED_OVERLAP" in err and "3001" in err
    assert not (tmp_path / "o").exists()


def test_missing_replay_binary_exits_2(tmp_path):
    rc, _, err = run("--layout", MINI_LAYOUT, "--budget", 5, "--suite", "quick", "--out", tmp_path / "o")
    assert rc == 2 and not (tmp_path / "o").exists()


def test_inputs_are_not_modified_and_only_new_files_appear(tmp_path):
    base = tmp_path / "base.csv"
    base.write_text("minor,x_m,y_m,mount,notes\n1,3,3,wall,\n2,9,3,wall,\n3,15,3,wall,\n")
    before = (sha(MINI_LAYOUT), sha(base), sorted(p.name for p in tmp_path.iterdir()))
    out = tmp_path / "o"
    rc, _, err = run("--layout", MINI_LAYOUT, "--budget", 5, "--baseline-plan", base, "--no-replay", "--out", out)
    assert rc == 0, err
    assert (sha(MINI_LAYOUT), sha(base)) == before[:2] and sorted(p.name for p in tmp_path.iterdir()) == sorted(before[2] + ["o"])


def test_replay_failure_exits_3_and_names_plan_scenario_world_seed(tmp_path, stub_bin):
    env = {"STUB_CRASH_CALLS": "all", "STUB_COUNT": str(tmp_path / "count")}
    rc, _, err = run("--layout", MINI_LAYOUT, "--budget", 5, "--suite", "quick", "--replay-bin", stub_bin, "--out", tmp_path / "o", env=env)
    assert rc == 3 and "E_SWEEP_FAILED" in err
    for part in ("plan b5-e0001", "scenario coverage-tour", "world pessimistic", "seed 3001"):
        assert part in err


def test_unknown_strategy_exits_2(tmp_path, stub_bin):
    rc, _, err = run("--layout", MINI_LAYOUT, "--budget", 5, "--suite", "quick", "--strategy", "nope", "--replay-bin", stub_bin, "--out", tmp_path / "o")
    assert rc == 2 and "E_STRATEGY_UNKNOWN" in err
