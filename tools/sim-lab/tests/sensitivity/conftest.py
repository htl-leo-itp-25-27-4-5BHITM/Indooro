"""Fixtures of the sensitivity tests: the EP-09 stub replay binary and a tiny study (no Swift needed)."""
from __future__ import annotations

import json
import stat
from pathlib import Path

import pytest

from indooro_sim import cli

HERE = Path(__file__).resolve().parent
STUB = HERE.parent / "bench" / "stub_replay.py"          # reused, not copied (design: EP-09 stub replay)


@pytest.fixture(scope="session")
def stub_bin() -> str:
    STUB.chmod(STUB.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)
    return str(STUB)


def tiny_doc(**over) -> dict:
    """3 levels, 2 seeds, one layout, scenario `standing`, one factor (sigmaFastDb)."""
    doc = {"schema": "indooro-sensitivity-study/1", "id": "tiny", "description": "tiny test study",
           "base": {"layouts": ["builtin:demo-supermarket"], "scenarios": ["standing"], "world": "nominal"},
           "seeds": [2001, 2002], "strategies": ["trilateration", "weightedCentroid"], "bootstrapSeed": 11,
           "factors": [{"id": "sigmaFastDb", "levels": [2.0, 3.5, 5.0], "baseLevel": 3.5}], "design": {"kind": "oat"}}
    doc.update(over)
    return doc


def write_study(tmp_path: Path, doc: dict, name: str = "study.json") -> str:
    p = tmp_path / name
    p.write_text(json.dumps(doc), encoding="utf-8")
    return str(p)


def run_cli(*args) -> int:
    return cli.main([str(a) for a in args])


@pytest.fixture(scope="session")
def tiny_run(tmp_path_factory, stub_bin):
    """One stub run of the tiny study: (study path, out dir, result dict)."""
    base = tmp_path_factory.mktemp("tiny")
    study = write_study(base, tiny_doc())
    out = base / "out"
    rc = run_cli("sensitivity", "run", study, "--replay-bin", stub_bin, "--out", out, "--work", base / "work", "--resamples", 200)
    assert rc == 0
    return study, out, json.loads((out / "result.json").read_text(encoding="utf-8"))
