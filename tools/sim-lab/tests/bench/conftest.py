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
        for key in ("file", "plan", "manifest"):
            if key in spec:
                spec[key] = str((BENCH_ROOT / spec[key]).resolve())
    for suite in m["suites"].values():
        if "familyManifest" in suite:
            suite["familyManifest"] = str((BENCH_ROOT / suite["familyManifest"]).resolve())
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


FIXTURES = BENCH_ROOT.parent / "storegen" / "fixtures"
FAMILY_FIXTURE_LAYOUTS = {"fam-convenience-s1": "convenience", "fam-discounter-s1": "discounter", "fam-supermarket-s1": "supermarket"}


def make_family_corpus(dest: Path, scenarios=("straight", "aisle-change", "standing"), seeds=(1001, 1002, 1003),
                       layouts=None, min_distance=0.12) -> Path:
    """`make_corpus` plus a suite `store-families` over the storegen fixtures (no committed family needed)."""
    path = make_corpus(dest)
    m = json.loads(path.read_text(encoding="utf-8"))
    layouts = layouts or FAMILY_FIXTURE_LAYOUTS
    for lid, arch in layouts.items():
        m["layouts"][lid] = {"file": str(FIXTURES / f"{arch}-seed1.layout.json"), "manifest": str(FIXTURES / f"{arch}-seed1.storegen.json"),
                             "archetype": arch, "scoringOnly": True}
    m["suites"]["store-families"] = {"description": "fixture", "layouts": list(layouts), "scenarios": list(scenarios),
                                     "worlds": ["heldout-1", "heldout-2"], "seeds": list(seeds),
                                     "strategies": ["trilateration", "weightedCentroid"], "minDistance": min_distance}
    m["gatedSuites"] = ["smoke", "scoring", "store-families"]
    path.write_text(json.dumps(m, indent=1), encoding="utf-8")
    return path


@pytest.fixture(scope="session")
def family_run(tmp_path_factory, stub_bin):
    """Stub run of the `store-families` fixture suite with two archetypes: convenience (2 stores), discounter (1 store)."""
    base = tmp_path_factory.mktemp("fam")
    corpus = make_family_corpus(base / "c", scenarios=("straight", "aisle-change"), seeds=(1001, 1002, 1003),
                                layouts={"fam-convenience-s1": "convenience", "fam-convenience-s2": "convenience", "fam-discounter-s1": "discounter"},
                                min_distance=0.0)                     # two convenience entries share one fixture file
    out = base / "out"
    rc = run_cli("benchmark", "run", "--suite", "store-families", "--corpus", corpus, "--replay-bin", stub_bin, "--out", out,
                 "--work", base / "work", "--resamples", 100, "--no-verify")
    assert rc == 0
    return corpus, out, json.loads((out / "result.json").read_text(encoding="utf-8"))
