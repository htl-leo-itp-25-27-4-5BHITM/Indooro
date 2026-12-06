"""The provenance rule through every command that runs `indooro-replay` (delta spec: sim-lab compares ...)."""
from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path

import pytest

from indooro_sim import cli
from indooro_sim.bench import replay_adapter as R
from indooro_sim.datasets import static_points as SP      # imported at collection time: the no-network fixture breaks a late `import ssl`

from .conftest import make_corpus, run_cli
from .test_provenance import COMMIT, TREE_A, TREE_B, version_line

SIMLAB_ROOT = Path(__file__).resolve().parents[2]
CHECKOUT = R.checkout_tree(R.REPO_ROOT)
MINI_LAYOUT = SIMLAB_ROOT / "tests" / "plan_eval" / "data" / "mini-layout.json"
PLAN_A = SIMLAB_ROOT / "tests" / "plan_eval" / "data" / "mini-plan-a.csv"
pytestmark = pytest.mark.skipif(CHECKOUT is None, reason="needs a git checkout of the repository")


def smoke(tmp_path, stub_bin, *extra, name="o"):
    corpus = make_corpus(tmp_path / "c")
    rc = run_cli("benchmark", "run", "--suite", "smoke", "--corpus", corpus, "--replay-bin", stub_bin, "--out", tmp_path / name,
                 "--work", tmp_path / "w", "--resamples", 50, *extra)
    return rc, tmp_path / name / "result.json"


def test_stale_binary_is_refused_with_require_and_nothing_is_generated(tmp_path, stub_bin, monkeypatch, capsys):
    monkeypatch.setenv("STUB_VERSION_LINE", version_line(tree=TREE_A))
    monkeypatch.setenv("STUB_LOG", str(tmp_path / "calls.jsonl"))
    rc, result = smoke(tmp_path, stub_bin, "--replay-provenance", "require")
    err = capsys.readouterr().err
    assert rc == 2 and TREE_A in err and CHECKOUT in err
    assert not (tmp_path / "calls.jsonl").exists() and not result.exists() and not (tmp_path / "w").exists()


def test_stale_binary_only_warns_locally(tmp_path, stub_bin, monkeypatch, capsys):
    monkeypatch.setenv("STUB_VERSION_LINE", version_line(tree=TREE_A))
    rc, result = smoke(tmp_path, stub_bin)
    assert rc == 0
    assert "warning: replay binary provenance: tree mismatch" in capsys.readouterr().err
    prov = json.loads(result.read_text(encoding="utf-8"))["replay"]["provenance"]
    assert prov["tree"] == TREE_A and prov["checkoutTree"] == CHECKOUT and prov["policy"] == "warn"
    assert len(prov["problems"]) == 1 and prov["problems"][0].startswith("tree mismatch")


def test_matching_binary_runs_under_require(tmp_path, stub_bin, monkeypatch):
    monkeypatch.setenv("STUB_VERSION_LINE", version_line(tree=CHECKOUT))
    rc, result = smoke(tmp_path, stub_bin, "--replay-provenance", "require")
    assert rc == 0
    prov = json.loads(result.read_text(encoding="utf-8"))["replay"]["provenance"]
    assert prov == {"tree": CHECKOUT, "commit": COMMIT, "dirty": "false", "swift": "6.2.0", "platform": "linux",
                    "checkoutTree": CHECKOUT, "policy": "require", "problems": []}


def test_env_variable_sets_the_policy(tmp_path, stub_bin, monkeypatch):
    monkeypatch.setenv("STUB_VERSION_LINE", version_line(tree=TREE_A))
    monkeypatch.setenv("INDOORO_REPLAY_PROVENANCE", "require")
    assert smoke(tmp_path, stub_bin)[0] == 2
    assert smoke(tmp_path, stub_bin, "--replay-provenance", "off", name="o2")[0] == 0


def test_old_binary_without_version(tmp_path, stub_bin, monkeypatch, capsys):
    monkeypatch.delenv("STUB_VERSION_LINE", raising=False)
    rc, _ = smoke(tmp_path, stub_bin, "--replay-provenance", "require")
    assert rc == 2 and "unstamped" in capsys.readouterr().err
    rc, result = smoke(tmp_path, stub_bin, name="o2")
    doc = json.loads(result.read_text(encoding="utf-8"))
    assert rc == 0 and doc["replay"]["provenance"] is None and doc["replay"]["version"] is None


def test_invalid_policy_is_exit_2(tmp_path, stub_bin, monkeypatch, capsys):
    monkeypatch.setenv("INDOORO_REPLAY_PROVENANCE", "strict")
    rc, _ = smoke(tmp_path, stub_bin)
    err = capsys.readouterr().err
    assert rc == 2 and all(w in err for w in ("warn", "require", "off"))


def test_help_lists_the_option(capsys):
    with pytest.raises(SystemExit):
        cli.build_parser().parse_args(["benchmark", "run", "--help"])
    assert "--replay-provenance" in capsys.readouterr().out


def test_external_static_path_is_checked_too(tmp_path, stub_bin, monkeypatch, capsys):
    """`--suite external-static` takes the other code path; the check runs before the dataset is read."""
    monkeypatch.setenv("STUB_VERSION_LINE", version_line(tree=TREE_A))
    monkeypatch.setattr(SP, "refuse_unless_positioning", lambda dataset: None)
    rc = run_cli("benchmark", "run", "--suite", "external-static", "--dataset", "x", "--replay-bin", stub_bin,
                 "--replay-provenance", "require", "--out", tmp_path / "o", "--converted", tmp_path / "none")
    assert rc == 2 and TREE_A in capsys.readouterr().err


# ---- the other three commands: same exit 2 under require

def test_sensitivity_run_require(tmp_path, stub_bin, monkeypatch, capsys):
    monkeypatch.setenv("STUB_VERSION_LINE", version_line(tree=TREE_A))
    study = str(tmp_path / "study.json")
    Path(study).write_text(json.dumps({
        "schema": "indooro-sensitivity-study/1", "id": "tiny", "description": "tiny test study",
        "base": {"layouts": ["builtin:demo-supermarket"], "scenarios": ["standing"], "world": "nominal"}, "seeds": [2001],
        "strategies": ["trilateration", "weightedCentroid"], "bootstrapSeed": 11,
        "factors": [{"id": "sigmaFastDb", "levels": [2.0, 3.5, 5.0], "baseLevel": 3.5}], "design": {"kind": "oat"}}), encoding="utf-8")
    args = ["sensitivity", "run", study, "--replay-bin", stub_bin, "--out", tmp_path / "o", "--work", tmp_path / "w", "--resamples", 50]
    assert run_cli(*args, "--replay-provenance", "require") == 2
    assert TREE_A in capsys.readouterr().err and not (tmp_path / "o" / "result.json").exists()
    assert run_cli(*args) == 0
    assert json.loads((tmp_path / "o" / "result.json").read_text(encoding="utf-8"))["replay"]["provenance"]["problems"]


def _sub(command, *args, env):
    import os
    r = subprocess.run([sys.executable, "-m", "indooro_sim.cli", command, *map(str, args)], capture_output=True, text=True, cwd=SIMLAB_ROOT,
                       env=dict(os.environ, **env), timeout=600)
    return r.returncode, r.stderr


def test_plan_eval_require(tmp_path, stub_bin):
    env = {"STUB_VERSION_LINE": version_line(tree=TREE_A)}
    rc, err = _sub("plan-eval", "--layout", MINI_LAYOUT, "--plan", PLAN_A, "--suite", "quick", "--replay-bin", stub_bin, "--out", tmp_path / "o",
                   "--replay-provenance", "require", env=env)
    assert rc == 2 and TREE_A in err and not (tmp_path / "o" / "plan-report.json").exists()
    rc, err = _sub("plan-eval", "--layout", MINI_LAYOUT, "--plan", PLAN_A, "--suite", "quick", "--replay-bin", stub_bin, "--out", tmp_path / "o2",
                   env={**env, "INDOORO_REPLAY_PROVENANCE": "require"})
    assert rc == 2, err


def test_plan_eval_no_replay_needs_no_binary(tmp_path):
    rc, err = _sub("plan-eval", "--layout", MINI_LAYOUT, "--plan", PLAN_A, "--no-replay", "--out", tmp_path / "o",
                   env={"INDOORO_REPLAY_PROVENANCE": "require"})
    assert rc == 0, err


def test_plan_optimize_require(tmp_path, stub_bin):
    env = {"STUB_VERSION_LINE": version_line(tree=TREE_A)}
    rc, err = _sub("plan-optimize", "--layout", MINI_LAYOUT, "--budget", 5, "--suite", "quick", "--replay-bin", stub_bin, "--out", tmp_path / "o",
                   "--replay-provenance", "require", env=env)
    assert rc == 2 and TREE_A in err and not (tmp_path / "o").exists()


def test_plan_eval_records_the_provenance(tmp_path, stub_bin, monkeypatch):
    monkeypatch.setenv("STUB_VERSION_LINE", version_line(tree=CHECKOUT))
    out = tmp_path / "pe"
    assert run_cli("plan-eval", "--layout", MINI_LAYOUT, "--plan", PLAN_A, "--suite", "quick", "--replay-bin", stub_bin, "--out", out,
                   "--replay-provenance", "require") == 0
    doc = json.loads((out / "plan-report.json").read_text(encoding="utf-8"))
    ident = doc["strategies"][0]["replayBinaryIdentity"]
    assert ident["provenance"]["tree"] == CHECKOUT and ident["provenance"]["problems"] == [] and set(ident) == {"binary", "version", "sha256", "provenance"}
    assert "replay provenance: tree" in (out / "plan-report.md").read_text(encoding="utf-8") and "matches checkout" in (out / "plan-report.md").read_text(encoding="utf-8")
