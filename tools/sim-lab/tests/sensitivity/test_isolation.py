"""Isolation from the benchmark gate and determinism (task 4.4, design D8, D9)."""
from __future__ import annotations

import ast
import json
import os
import stat
from pathlib import Path

from indooro_sim import cli
from indooro_sim.bench import BENCH_ROOT

from .conftest import run_cli, tiny_doc, write_study

PKG = Path(__file__).resolve().parents[2] / "indooro_sim" / "sensitivity"
FORBIDDEN = ("regression", "baseline")


def _imports(path: Path):
    tree = ast.parse(path.read_text(encoding="utf-8"))
    for node in ast.walk(tree):
        if isinstance(node, ast.Import):
            for a in node.names:
                yield a.name
        elif isinstance(node, ast.ImportFrom):
            base = ("." * node.level) + (node.module or "")
            yield base
            for a in node.names:
                yield f"{base}.{a.name}"


def test_no_import_of_the_regression_gate_or_the_baseline():
    seen = 0
    for path in sorted(PKG.glob("*.py")):
        for name in _imports(path):
            seen += 1
            parts = name.replace("indooro_sim.", "").split(".")
            assert not (("bench" in parts or name.startswith("..bench") or name.startswith(".")) and any(p in FORBIDDEN for p in parts)), (path.name, name)
            assert "indooro_sim.bench.regression" not in name and "indooro_sim.bench.baseline" not in name, (path.name, name)
    assert seen > 20


def test_package_never_names_the_baseline_file():
    for path in sorted(PKG.glob("*.py")):
        assert "baseline.json" not in path.read_text(encoding="utf-8"), path.name


def test_package_does_not_import_the_research_prototypes():
    banned = {"..estimators", "..metrics", "...estimators", "...metrics", "indooro_sim.estimators", "indooro_sim.metrics"}
    for path in sorted(PKG.glob("*.py")):
        assert not (set(_imports(path)) & banned), path.name


def test_runs_with_a_read_only_baseline_and_leaves_it_unchanged(tmp_path, stub_bin):
    baseline = BENCH_ROOT / "baseline.json"
    if not baseline.is_file():
        baseline_exists = False
    else:
        baseline_exists = True
        before = baseline.read_bytes()
        mode = baseline.stat().st_mode
        baseline.chmod(stat.S_IRUSR | stat.S_IRGRP | stat.S_IROTH)
    try:
        study = write_study(tmp_path, tiny_doc(seeds=[2001]))
        for i in (1, 2):
            assert run_cli("sensitivity", "run", study, "--replay-bin", stub_bin, "--out", tmp_path / f"o{i}", "--work", tmp_path / "w",
                           "--resamples", 50) == 0
        if baseline_exists:
            assert baseline.read_bytes() == before
    finally:
        if baseline_exists:
            baseline.chmod(mode)


def test_results_identical_across_jobs(tmp_path, stub_bin):
    doc = tiny_doc(factors=[{"id": "sigmaFastDb", "levels": [2.0, 3.5, 5.0], "baseLevel": 3.5},
                            {"id": "beaconSpacingM", "levels": [6, 8, 12], "baseLevel": 8}])
    study = write_study(tmp_path, doc)
    for jobs in (1, 4):
        assert run_cli("sensitivity", "run", study, "--replay-bin", stub_bin, "--out", tmp_path / f"j{jobs}", "--work", tmp_path / "w",
                       "--resamples", 100, "--jobs", jobs) == 0
    for name in ("result.json", "levels.csv"):
        assert (tmp_path / "j1" / name).read_bytes() == (tmp_path / "j4" / name).read_bytes()
    assert (tmp_path / "j1" / "run.json").is_file() and (tmp_path / "j4" / "run.json").is_file()


def test_result_has_no_wall_clock_or_absolute_paths(tiny_run):
    _, out, _ = tiny_run
    text = (out / "result.json").read_text(encoding="utf-8")
    assert str(out) not in text and "/tmp" not in text and "wallSeconds" not in text
    run = json.loads((out / "run.json").read_text(encoding="utf-8"))
    assert "wallSeconds" in run and run["origin"] == "simulated"


def test_benchmark_check_rejects_study_result(tiny_run, capsys):
    _, out, _ = tiny_run
    assert cli.main(["benchmark", "check", "--result", str(out / "result.json")]) == 2
