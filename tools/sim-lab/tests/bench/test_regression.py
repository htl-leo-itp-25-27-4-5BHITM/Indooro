"""Regression rule, baseline update protocol and `benchmark check` exit codes (design D7)."""
from __future__ import annotations

import copy
import json
import subprocess
import sys

import pytest

from indooro_sim.bench import regression as G

from .conftest import make_corpus, run_cli

CHECK_SCRIPT = G.BENCH_ROOT / "check_baseline_revision.py"


def write(path, doc):
    path.write_text(json.dumps(doc, sort_keys=True), encoding="utf-8")
    return path


def make_baseline(tmp_path, result, reason="initial baseline, stub"):
    base = tmp_path / "baseline.json"
    rc = run_cli("benchmark", "baseline", "--from", write(tmp_path / "r.json", result), "--reason", reason,
                 "--baseline", base, "--history", tmp_path / "BASELINE.md")
    assert rc == 0
    return base


def tweak(result, strategy, scenario, metric, value):
    doc = copy.deepcopy(result)
    for a in doc["aggregates"]:
        if a["strategy"] == strategy and a["scenario"] == scenario:
            a["metrics"][metric]["value"] = value
    return doc


def test_baseline_command_increments_revision_and_appends_history(tmp_path, mini):
    result = mini[2]
    base = make_baseline(tmp_path, result)
    doc = json.loads(base.read_text())
    assert doc["revision"] == 1 and doc["changeReason"] == "initial baseline, stub" and doc["origin"] == "simulated"
    assert doc["suites"]["smoke"]["corpusSha256"] == result["corpus"]["sha256"]
    assert {e["strategy"] for e in doc["suites"]["smoke"]["entries"]} == {"trilateration", "weightedCentroid"}
    assert run_cli("benchmark", "baseline", "--from", tmp_path / "r.json", "--reason", "gridBayes added", "--baseline", base,
                   "--history", tmp_path / "BASELINE.md") == 0
    doc = json.loads(base.read_text())
    assert doc["revision"] == 2 and doc["changeReason"] == "gridBayes added"
    md = (tmp_path / "BASELINE.md").read_text()
    assert "| 1 | initial baseline, stub |" in md and "| 2 | gridBayes added |" in md and "SIMULATED" in md.splitlines()[2]


def test_baseline_requires_a_reason_and_refuses_other_origins(tmp_path, mini):
    r = write(tmp_path / "r.json", mini[2])
    assert run_cli("benchmark", "baseline", "--from", r, "--reason", "  ", "--baseline", tmp_path / "b.json") == 2
    ext = copy.deepcopy(mini[2])
    ext["origin"] = "external"
    assert run_cli("benchmark", "baseline", "--from", write(tmp_path / "e.json", ext), "--reason", "x", "--baseline", tmp_path / "b.json") == 2


def test_result_equal_to_baseline_passes(tmp_path, mini, capsys):
    base = make_baseline(tmp_path, mini[2])
    assert run_cli("benchmark", "check", "--result", tmp_path / "r.json", "--baseline", base) == 0
    assert "check passed" in capsys.readouterr().out


def test_regression_detected_lists_every_violated_metric(tmp_path, mini, capsys):
    base = make_baseline(tmp_path, mini[2])
    scen = next(a["scenario"] for a in mini[2]["aggregates"] if a["scenario"])
    doc = tweak(mini[2], "trilateration", scen, "wrongAisle", 0.13)
    doc = tweak(doc, "trilateration", scen, "p90", 99.0)
    base_doc = json.loads(base.read_text())
    for e in base_doc["suites"]["smoke"]["entries"]:
        if e["strategy"] == "trilateration":
            for a in e["aggregates"]:
                if a["scenario"] == scen:
                    a["metrics"]["wrongAisle"]["value"] = 0.10
                    a["metrics"]["p90"]["value"] = 5.0
    write(base, base_doc)
    rc = run_cli("benchmark", "check", "--result", write(tmp_path / "x.json", doc), "--baseline", base)
    err = capsys.readouterr().err
    assert rc == 4
    assert f"strategy=trilateration scenario={scen} metric=wrongAisle baseline=0.1 result=0.13 tolerance=0.01" in err
    assert "metric=p90" in err


def test_gated_metric_that_lost_its_value_is_a_regression_not_a_silent_pass(tmp_path, mini, capsys):
    base = make_baseline(tmp_path, mini[2])
    scen = next(a["scenario"] for a in mini[2]["aggregates"] if a["scenario"])
    doc = tweak(mini[2], "trilateration", scen, "p90", None)
    assert run_cli("benchmark", "check", "--result", write(tmp_path / "x.json", doc), "--baseline", base) == 4
    err = capsys.readouterr().err
    assert "metric=p90" in err and "result=missing" in err


def test_within_tolerance_passes(tmp_path, mini):
    base = make_baseline(tmp_path, mini[2])
    scen = next(a["scenario"] for a in mini[2]["aggregates"] if a["scenario"])
    b = json.loads(base.read_text())
    b0 = next(a for e in b["suites"]["smoke"]["entries"] if e["strategy"] == "trilateration" for a in e["aggregates"] if a["scenario"] == scen)
    cur = b0["metrics"]["failureRate"]["value"] or 0.0
    doc = tweak(mini[2], "trilateration", scen, "failureRate", cur + 0.005)
    assert run_cli("benchmark", "check", "--result", write(tmp_path / "x.json", doc), "--baseline", base) == 0


def test_improvement_beyond_tolerance_exits_0_and_recommends_rebaseline(tmp_path, mini, capsys):
    base = make_baseline(tmp_path, mini[2])
    scen = next(a["scenario"] for a in mini[2]["aggregates"] if a["scenario"])
    b = json.loads(base.read_text())
    b0 = next(a for e in b["suites"]["smoke"]["entries"] if e["strategy"] == "trilateration" for a in e["aggregates"] if a["scenario"] == scen)
    doc = tweak(mini[2], "trilateration", scen, "p90", (b0["metrics"]["p90"]["value"] or 5.0) - 1.0)
    assert run_cli("benchmark", "check", "--result", write(tmp_path / "x.json", doc), "--baseline", base) == 0
    assert "re-baseline recommended" in capsys.readouterr().out


def test_stale_corpus_hash_exits_5_and_names_both_hashes(tmp_path, mini, capsys):
    base = make_baseline(tmp_path, mini[2])
    doc = copy.deepcopy(mini[2])
    doc["corpus"]["sha256"] = "f" * 64
    assert run_cli("benchmark", "check", "--result", write(tmp_path / "x.json", doc), "--baseline", base) == 5
    err = capsys.readouterr().err
    assert "f" * 64 in err and mini[2]["corpus"]["sha256"] in err


def test_pipeline_revision_mismatch_exits_5(tmp_path, mini, capsys):
    base = make_baseline(tmp_path, mini[2])
    doc = copy.deepcopy(mini[2])
    for s in doc["strategies"]:
        if s["id"] == "trilateration":
            s["pipelineRevision"] = "trilateration-r-other"
    assert run_cli("benchmark", "check", "--result", write(tmp_path / "x.json", doc), "--baseline", base) == 5
    assert "revision mismatch" in capsys.readouterr().err


def test_gated_strategy_missing_in_the_result_exits_5(tmp_path, mini, capsys):
    base = make_baseline(tmp_path, mini[2])
    doc = copy.deepcopy(mini[2])
    doc["strategies"] = [s for s in doc["strategies"] if s["id"] != "weightedCentroid"]
    doc["aggregates"] = [a for a in doc["aggregates"] if a["strategy"] != "weightedCentroid"]
    assert run_cli("benchmark", "check", "--result", write(tmp_path / "x.json", doc), "--baseline", base) == 5
    assert "weightedCentroid is missing" in capsys.readouterr().err


def test_new_strategy_is_reported_and_not_gated(tmp_path, mini, capsys):
    base = make_baseline(tmp_path, mini[2])
    doc = copy.deepcopy(mini[2])
    doc["strategies"].append({"id": "gridBayes", "pipelineRevision": "gridBayes-r1", "configSha256": "a" * 64})
    extra = [copy.deepcopy(a) for a in doc["aggregates"] if a["strategy"] == "trilateration"]
    for a in extra:
        a["strategy"] = "gridBayes"
        a["metrics"]["wrongAisle"]["value"] = 0.99          # terrible, but ungated
    doc["aggregates"] += extra
    assert run_cli("benchmark", "check", "--result", write(tmp_path / "x.json", doc), "--baseline", base) == 0
    assert "new: strategy gridBayes" in capsys.readouterr().out


def test_deliberately_worsened_stub_strategy_makes_check_exit_4(tmp_path, stub_bin, monkeypatch, capsys):
    corpus = make_corpus(tmp_path / "c", scenarios=("straight", "aisle-change"), seeds=(1, 2, 3), strategies=("trilateration",))
    def run(out):
        return run_cli("benchmark", "run", "--suite", "smoke", "--corpus", corpus, "--replay-bin", stub_bin, "--out", out,
                       "--work", tmp_path / "w", "--resamples", 50)
    assert run(tmp_path / "good") == 0
    base = tmp_path / "baseline.json"
    assert run_cli("benchmark", "baseline", "--from", tmp_path / "good" / "result.json", "--reason", "stub", "--baseline", base,
                   "--history", tmp_path / "B.md") == 0
    assert run_cli("benchmark", "check", "--result", tmp_path / "good" / "result.json", "--baseline", base) == 0
    monkeypatch.setenv("STUB_BIAS", "trilateration:6.0")
    assert run(tmp_path / "bad") == 0
    rc = run_cli("benchmark", "check", "--result", tmp_path / "bad" / "result.json", "--baseline", base)
    assert rc == 4
    assert "REGRESSION strategy=trilateration" in capsys.readouterr().err


def test_changed_plan_file_changes_the_corpus_hash_and_check_exits_5(tmp_path, stub_bin, capsys):
    c1 = make_corpus(tmp_path / "c1", scenarios=("straight",), seeds=(1,), strategies=("trilateration",))
    c2 = make_corpus(tmp_path / "c2", scenarios=("straight",), seeds=(1,), strategies=("trilateration",))
    m = json.loads(c2.read_text())
    plan = tmp_path / "plan.csv"
    src = G.BENCH_ROOT / "corpus" / "plans" / "gen-a-planner.csv"
    lines = src.read_text().splitlines()
    plan.write_text("\n".join(lines) + "\n")
    changed = tmp_path / "plan-changed.csv"
    head, first, *rest = lines
    parts = first.split(",")
    parts[1] = f"{float(parts[1]) + 1:.2f}"
    changed.write_text("\n".join([head, ",".join(parts), *rest]) + "\n")
    for plan_path, corpus in ((plan, c1), (changed, c2)):
        m = json.loads(corpus.read_text())
        m["layouts"]["gen-a"]["plan"] = str(plan_path)
        corpus.write_text(json.dumps(m))
    from indooro_sim.bench import corpus as C
    assert C.corpus_hash(C.load_manifest(c1)) != C.corpus_hash(C.load_manifest(c2))
    assert run_cli("benchmark", "run", "--suite", "smoke", "--corpus", c1, "--replay-bin", stub_bin, "--out", tmp_path / "o1",
                   "--work", tmp_path / "w", "--resamples", 50) == 0
    base = tmp_path / "b.json"
    assert run_cli("benchmark", "baseline", "--from", tmp_path / "o1" / "result.json", "--reason", "x", "--baseline", base,
                   "--history", tmp_path / "B.md") == 0
    assert run_cli("benchmark", "run", "--suite", "smoke", "--corpus", c2, "--replay-bin", stub_bin, "--out", tmp_path / "o2",
                   "--work", tmp_path / "w", "--resamples", 50) == 0
    assert run_cli("benchmark", "check", "--result", tmp_path / "o2" / "result.json", "--baseline", base) == 5


# ---- baseline-revision-check (CI step) ---------------------------------------------------------------------

def git(repo, *args):
    subprocess.run(["git", "-C", str(repo), *args], check=True, capture_output=True,
                   env={"GIT_AUTHOR_NAME": "t", "GIT_AUTHOR_EMAIL": "t@e", "GIT_COMMITTER_NAME": "t", "GIT_COMMITTER_EMAIL": "t@e", "PATH": "/usr/bin:/bin"})


@pytest.fixture
def repo(tmp_path):
    r = tmp_path / "repo"
    (r / "tools/sim-lab/benchmark").mkdir(parents=True)
    f = r / "tools/sim-lab/benchmark/baseline.json"
    f.write_text(json.dumps({"revision": 1, "changeReason": "initial", "suites": {"smoke": {"v": 1}}}))
    git(r, "init", "-q", "-b", "main")
    git(r, "add", "-A")
    git(r, "commit", "-q", "-m", "base")
    git(r, "update-ref", "refs/remotes/origin/main", "HEAD")
    return r, f


def revision_check(repo_dir):
    return subprocess.run([sys.executable, str(CHECK_SCRIPT), "--repo", str(repo_dir)], capture_output=True, text=True)


def test_revision_check_unchanged_passes(repo):
    assert revision_check(repo[0]).returncode == 0


def test_silent_baseline_edit_fails(repo):
    r, f = repo
    doc = json.loads(f.read_text())
    doc["suites"]["smoke"]["v"] = 2
    f.write_text(json.dumps(doc))
    res = revision_check(r)
    assert res.returncode == 1 and "revision" in res.stderr


def test_edit_with_higher_revision_and_reason_passes(repo):
    r, f = repo
    f.write_text(json.dumps({"revision": 2, "changeReason": "gridBayes added", "suites": {"smoke": {"v": 2}}}))
    assert revision_check(r).returncode == 0


def test_edit_with_higher_revision_but_empty_reason_fails(repo):
    r, f = repo
    f.write_text(json.dumps({"revision": 2, "changeReason": " ", "suites": {"smoke": {"v": 2}}}))
    res = revision_check(r)
    assert res.returncode == 1 and "changeReason" in res.stderr


def test_new_baseline_file_passes(tmp_path):
    r = tmp_path / "r2"
    (r / "tools/sim-lab/benchmark").mkdir(parents=True)
    (r / "x").write_text("x")
    git(r, "init", "-q", "-b", "main")
    git(r, "add", "-A")
    git(r, "commit", "-q", "-m", "base")
    git(r, "update-ref", "refs/remotes/origin/main", "HEAD")
    (r / "tools/sim-lab/benchmark/baseline.json").write_text(json.dumps({"revision": 1, "changeReason": "initial"}))
    assert revision_check(r).returncode == 0


# --- EP-83: archetype strata of the store-families suite ---

def _archetype_agg(doc, archetype, strategy="trilateration"):
    return next(a for a in doc["aggregates"] if a["strategy"] == strategy and a.get("archetype") == archetype)


def _family_baseline(tmp_path, family_run, archetype):
    """Baseline in which the archetype's aisleCorrect was high; the stub result then shows a drop."""
    result = family_run[2]
    better = copy.deepcopy(result)
    for a in better["aggregates"]:
        if a.get("archetype") == archetype:
            a["metrics"]["aisleCorrect"]["value"] = 0.9
    return result, make_baseline(tmp_path, better)


def test_regression_in_a_multi_store_stratum_exits_4(tmp_path, family_run, capsys):
    result, base = _family_baseline(tmp_path, family_run, "convenience")
    assert _archetype_agg(result, "convenience")["stores"] == 2
    rc = run_cli("benchmark", "check", "--result", write(tmp_path / "r2.json", result), "--baseline", base)
    err = capsys.readouterr().err
    assert rc == 4 and "archetype=convenience" in err and "aisleCorrect" in err and "strategy=trilateration" in err


def test_single_store_stratum_is_reported_but_not_gated(tmp_path, family_run, capsys):
    result, base = _family_baseline(tmp_path, family_run, "discounter")
    assert _archetype_agg(result, "discounter")["stores"] == 1
    rc = run_cli("benchmark", "check", "--result", write(tmp_path / "r2.json", result), "--baseline", base)
    out = capsys.readouterr().out
    assert rc == 0 and "exploratory" in out and "archetype=discounter" in out


def test_suite_without_archetypes_is_unchanged(tmp_path, mini):
    base = make_baseline(tmp_path, mini[2])
    assert not [a for a in mini[2]["aggregates"] if "archetype" in a]
    assert run_cli("benchmark", "check", "--result", write(tmp_path / "r.json", mini[2]), "--baseline", base) == 0
