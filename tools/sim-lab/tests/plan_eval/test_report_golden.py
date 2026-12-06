"""Golden files of the report writer (determinism: sorted, fixed formats, no timestamps or absolute paths).

Regenerate after an intended change: `UPDATE_GOLDEN=1 pytest tests/plan_eval/test_report_golden.py`.
"""
from __future__ import annotations

import os
from pathlib import Path

from indooro_sim import cli

from .conftest import MINI_LAYOUT, PLAN_A, PLAN_B

GOLDEN = Path(__file__).resolve().parent / "golden"


def _check(name: str, text: str) -> None:
    path = GOLDEN / name
    if os.environ.get("UPDATE_GOLDEN"):
        path.write_text(text, encoding="utf-8", newline="\n")
    assert path.read_text(encoding="utf-8") == text, f"{name} differs from the golden file (UPDATE_GOLDEN=1 regenerates it)"


def test_coverage_only_report_matches_golden(tmp_path):
    out = tmp_path / "o"
    assert cli.main(["plan-eval", "--layout", str(MINI_LAYOUT), "--plan", str(PLAN_A), "--plan", str(PLAN_B), "--no-replay", "--out", str(out)]) == 0
    for n in ("plan-report.json", "plan-report.md", "plan-comparison.csv"):
        _check(f"coverage-only.{n}", (out / n).read_text(encoding="utf-8"))
    _check("coverage-only.model-coverage.mini-plan-a.nominal.svg", (out / "model-coverage.mini-plan-a.nominal.svg").read_text(encoding="utf-8"))


def test_stub_run_comparison_matches_golden(tmp_path, stub_bin):
    out = tmp_path / "o"
    assert cli.main(["plan-eval", "--layout", str(MINI_LAYOUT), "--plan", str(PLAN_A), "--plan", str(PLAN_B), "--suite", "quick", "--replay-bin", stub_bin,
                     "--out", str(out), "--jobs", "2"]) == 0
    _check("stub-quick.plan-comparison.csv", (out / "plan-comparison.csv").read_text(encoding="utf-8"))
    _check("stub-quick.hotspots.mini-plan-a.trilateration.svg", (out / "hotspots.mini-plan-a.trilateration.svg").read_text(encoding="utf-8"))
