"""Fixtures of the optimizer tests: the benchmark stub replay binary and a small layout."""
from __future__ import annotations

import stat
from pathlib import Path

import pytest

DATA = Path(__file__).resolve().parent / "data"
STUB = Path(__file__).resolve().parents[1] / "bench" / "stub_replay.py"
MINI_LAYOUT = DATA / "mini-layout.json"
DEMO_LAYOUT = Path(__file__).resolve().parents[4] / "backend/indooro_server/src/main/resources/default-layout.json"


@pytest.fixture(scope="session")
def stub_bin() -> str:
    STUB.chmod(STUB.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)
    return str(STUB)
