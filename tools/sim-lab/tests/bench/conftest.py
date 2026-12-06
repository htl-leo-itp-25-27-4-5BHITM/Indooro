"""Fixtures of the benchmark tests: the stub replay binary and a tiny corpus (no Swift needed)."""
from __future__ import annotations

import json
import os
import shutil
import stat
from pathlib import Path

import pytest

from indooro_sim import cli
from indooro_sim.bench import BENCH_ROOT, corpus as C

HERE = Path(__file__).resolve().parent
STUB = HERE / "stub_replay.py"


@pytest.fixture(scope="session")
def stub_bin() -> str:
    mode = STUB.stat().st_mode
    STUB.chmod(mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)
    return str(STUB)


def make_corpus(dest: Path, scenarios=("straight", "aisle-change"), seeds=(1, 2, 3), strategies=("trilateration", "weightedCentroid")) -> Path:
    """Copy of corpus.json whose paths are absolute and whose `smoke` suite is tiny. Returns the manifest path."""
    m = json.loads((BENCH_ROOT / "corpus.json").read_text(encoding="utf-8"))
    for spec in m["layouts"].values():
        for key in ("file", "plan"):
            if key in spec:
                spec[key] = str((BENCH_ROOT / spec[key]).resolve())
    for spec in m["worlds"].values():
        spec["file"] = str((BENCH_ROOT / spec["file"]).resolve())
    m["suites"]["smoke"].update({"scenarios": list(scenarios), "seeds": list(seeds), "strategies": list(strategies)})
    dest.mkdir(parents=True, exist_ok=True)
    path = dest / "corpus.json"
    path.write_text(json.dumps(m, indent=1), encoding="utf-8")
    return path


def run_cli(*args) -> int:
    return cli.main([str(a) for a in args])


@pytest.fixture(scope="session")
def mini(tmp_path_factory, stub_bin):
    """One stub run of the tiny smoke suite: (corpus path, out dir, result dict)."""
    base = tmp_path_factory.mktemp("mini")
    corpus = make_corpus(base / "c")
    out = base / "out"
    rc = run_cli("benchmark", "run", "--suite", "smoke", "--corpus", corpus, "--replay-bin", stub_bin, "--out", out,
                 "--work", base / "work", "--resamples", 100)
    assert rc == 0
    return corpus, out, json.loads((out / "result.json").read_text(encoding="utf-8"))
