"""Shared fixtures. Every test runs without network access (see test_packaging.py)."""
from __future__ import annotations

import socket
from pathlib import Path

import pytest

SIMLAB_ROOT = Path(__file__).resolve().parents[1]
REPO_ROOT = SIMLAB_ROOT.parents[1]


@pytest.fixture(autouse=True)
def _no_network(monkeypatch):
    """Spec: no module opens a network connection. Any attempt fails the test."""
    def refuse(*_a, **_k):
        raise AssertionError("network access attempted")
    monkeypatch.setattr(socket, "socket", refuse)
    monkeypatch.setattr(socket, "create_connection", refuse)


@pytest.fixture(autouse=True)
def _no_provenance_policy(monkeypatch):
    """CI sets INDOORO_REPLAY_PROVENANCE=require on the `simlab` steps only; the tests run stub binaries and decide the policy themselves."""
    monkeypatch.delenv("INDOORO_REPLAY_PROVENANCE", raising=False)


import importlib.util
import json as _json

from indooro_sim import generate as _generate

DEMO = "builtin:demo-supermarket"
ROOM = "builtin:testroom"


def load_module(path: Path, name: str):
    """Load a repository script by path (recording conformance runner, anonymization checker)."""
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    import sys
    sys.modules[name] = mod
    spec.loader.exec_module(mod)
    return mod


@pytest.fixture(scope="session")
def conformance():
    return load_module(REPO_ROOT / "recording/conformance/run_conformance.py", "run_conformance")


@pytest.fixture(scope="session")
def anonymized():
    return load_module(REPO_ROOT / "scripts/field/check_recording_anonymized.py", "check_recording_anonymized")


@pytest.fixture(scope="session")
def recording_schema():
    return _json.loads((REPO_ROOT / "recording/schema/indooro-recording-3.schema.json").read_text(encoding="utf-8"))


_CACHE = {}


def generated(scenario, seed=1, layout=DEMO, world=None):
    """Generate (cached per process; generation is deterministic)."""
    key = (_json.dumps(scenario, sort_keys=True) if isinstance(scenario, dict) else scenario, seed, layout, world)
    if key not in _CACHE:
        _CACHE[key] = _generate.generate(scenario, seed, layout=layout, world=world)
    return _CACHE[key]


def parse(text):
    return [_json.loads(l) for l in text.splitlines() if l.strip()]
