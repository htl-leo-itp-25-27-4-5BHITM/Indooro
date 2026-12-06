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
