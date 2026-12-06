"""Packaging: every dependency has an exact pin, the prototype still imports and runs (baseline)."""
from __future__ import annotations

import re
import socket
import tomllib
from pathlib import Path

import numpy as np
import pytest

SIMLAB_ROOT = Path(__file__).resolve().parents[1]


def _name(requirement: str) -> str:
    return re.split(r"[<>=!~\[ ;]", requirement.strip(), maxsplit=1)[0].lower().replace("_", "-")


def declared_dependencies(pyproject: dict) -> list[str]:
    project = pyproject["project"]
    deps = list(project.get("dependencies", []))
    for extra in project.get("optional-dependencies", {}).values():
        deps.extend(extra)
    return deps


def pinned(constraints_text: str) -> dict[str, str]:
    out = {}
    for line in constraints_text.splitlines():
        line = line.split("#", 1)[0].strip()
        if not line:
            continue
        m = re.fullmatch(r"([A-Za-z0-9_.-]+)==([A-Za-z0-9_.+!-]+)", line)
        assert m, f"constraints.txt: not an exact pin: {line!r}"
        out[m.group(1).lower().replace("_", "-")] = m.group(2)
    return out


def unpinned_dependencies(pyproject: dict, constraints_text: str) -> list[str]:
    pins = pinned(constraints_text)
    return sorted({_name(d) for d in declared_dependencies(pyproject)} - set(pins))


def test_pyproject_contract():
    py = tomllib.loads((SIMLAB_ROOT / "pyproject.toml").read_text(encoding="utf-8"))
    assert py["project"]["name"] == "indooro-sim-lab"
    assert py["project"]["requires-python"] == ">=3.11"
    assert py["project"]["scripts"]["simlab"] == "indooro_sim.cli:main"
    assert {"proto", "experiments", "dev"} <= set(py["project"]["optional-dependencies"])


def test_every_dependency_is_pinned_exactly():
    py = tomllib.loads((SIMLAB_ROOT / "pyproject.toml").read_text(encoding="utf-8"))
    text = (SIMLAB_ROOT / "constraints.txt").read_text(encoding="utf-8")
    assert unpinned_dependencies(py, text) == []


def test_unpinned_dependency_is_named():
    py = {"project": {"dependencies": ["numpy", "left-pad"], "optional-dependencies": {"dev": ["pytest"]}}}
    assert unpinned_dependencies(py, "numpy==2.0.0\npytest==8.0.0\n") == ["left-pad"]


def test_constraints_pin_runs_numpy_version():
    pins = pinned((SIMLAB_ROOT / "constraints.txt").read_text(encoding="utf-8"))
    assert pins["numpy"] == np.__version__, "numpy differs from constraints.txt (install with -c constraints.txt)"


def test_socket_is_blocked_in_tests():
    with pytest.raises(AssertionError, match="network"):
        socket.socket()


def test_prototype_shadow_field_smoke():
    """Baseline before the refactor: the prototype ShadowField is deterministic and has about sigma."""
    from indooro_sim.signal import ShadowField
    a = ShadowField(np.random.default_rng(5), 5.0, 3.0)
    b = ShadowField(np.random.default_rng(5), 5.0, 3.0)
    assert a.at(3.2, 4.1) == b.at(3.2, 4.1)
    vals = [ShadowField(np.random.default_rng(s), 5.0, 3.0).at(1.0, 1.0) for s in range(400)]
    assert 4.0 < float(np.std(vals)) < 6.0
