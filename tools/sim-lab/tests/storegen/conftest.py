"""Shared helpers for the storegen tests (no network: see tests/conftest.py)."""
from __future__ import annotations

import json
from pathlib import Path

SIMLAB_ROOT = Path(__file__).resolve().parents[2]
REPO_ROOT = SIMLAB_ROOT.parents[1]
STOREGEN = SIMLAB_ROOT / "storegen"
SAMPLES = STOREGEN / "schema" / "samples"
DEMO_LAYOUT = REPO_ROOT / "backend/indooro_server/src/main/resources/default-layout.json"


def read_json(path: Path):
    return json.loads(path.read_text(encoding="utf-8"))
