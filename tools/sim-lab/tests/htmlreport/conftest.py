"""Fixtures of the HTML report tests: committed stub results and variants made by mutation (no big files committed)."""
from __future__ import annotations

import copy
import json
import sys
from pathlib import Path

import pytest

HERE = Path(__file__).resolve().parent
FIX = HERE / "fixtures"
sys.path.insert(0, str(FIX))

import make_fixtures as MF   # noqa: E402  (stub run parameters shared with the committed fixtures)


def read(name: str) -> dict:
    return json.loads((FIX / name).read_text(encoding="utf-8"))


def write(path: Path, doc: dict) -> Path:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(doc, sort_keys=True), encoding="utf-8")
    return path


def audit_failed(doc: dict) -> dict:
    out = copy.deepcopy(doc)
    out["audit"]["checks"].append({"id": "held-out", "passed": False, "details": {"overlap": ["fixture"]}})
    return out


def mixed(doc: dict) -> dict:
    out = copy.deepcopy(doc)
    out["cells"][0]["origin"] = "external"
    return out


def bad_schema(doc: dict) -> dict:
    out = copy.deepcopy(doc)
    out["schema"] = "indooro-benchmark-result/2"
    return out


HOSTILE = '<b>x</b>"'


def hostile(doc: dict) -> dict:
    out = copy.deepcopy(doc)
    for s in out["strategies"]:
        if s["id"] == "weightedCentroid":
            s["id"] = HOSTILE
    for coll in ("cells", "aggregates"):
        for row in out[coll]:
            if row.get("strategy") == "weightedCentroid":
                row["strategy"] = HOSTILE
    for row in out["comparisons"]:
        for key in ("a", "b"):
            if row[key] == "weightedCentroid":
                row[key] = HOSTILE
    return out


def with_suite(doc: dict, suite: str) -> dict:
    out = copy.deepcopy(doc)
    out["suite"] = suite
    for c in out["cells"]:
        c["suite"] = suite
    return out


@pytest.fixture
def sim() -> dict:
    return read("result-simulated.json")


@pytest.fixture
def ext() -> dict:
    return read("result-external.json")


@pytest.fixture(scope="session")
def kept(tmp_path_factory):
    """Stub run of the same suite as the committed fixture, with kept replay files: (corpus path, result path, replay dir)."""
    base = tmp_path_factory.mktemp("kept")
    keep = base / "keep"
    corpus, result = MF.stub_run(base, keep)
    return corpus, base / "out" / "result.json", keep, result
