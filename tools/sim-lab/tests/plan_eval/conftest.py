"""Fixtures of the plan-evaluation tests: the benchmark stub replay binary and a small layout with two plans."""
from __future__ import annotations

import stat
from pathlib import Path

import pytest

DATA = Path(__file__).resolve().parent / "data"
STUB = Path(__file__).resolve().parents[1] / "bench" / "stub_replay.py"
MINI_LAYOUT = DATA / "mini-layout.json"
PLAN_A = DATA / "mini-plan-a.csv"
PLAN_B = DATA / "mini-plan-b.csv"


@pytest.fixture(scope="session")
def stub_bin() -> str:
    STUB.chmod(STUB.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)
    return str(STUB)
