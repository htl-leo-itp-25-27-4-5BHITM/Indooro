"""AD-6: generator parameters and estimator parameters stay separate (EP-25 capability ble-channel-model).

The prototype estimators must not import the parameter registry, the channel profile loader or the profile file.
"""
from __future__ import annotations

import ast

from conftest import SIMLAB_ROOT

ESTIMATORS = SIMLAB_ROOT / "indooro_sim" / "estimators.py"
FORBIDDEN_MODULES = {"params", "signal", "channel", "export_sim_default", "channel_model"}


def _imports(tree: ast.AST) -> set[str]:
    names: set[str] = set()
    for node in ast.walk(tree):
        if isinstance(node, ast.Import):
            names |= {part for a in node.names for part in a.name.split(".")}
        elif isinstance(node, ast.ImportFrom):
            names |= set((node.module or "").split("."))
            names |= {a.name for a in node.names}
    return names


def test_estimators_import_neither_registry_nor_channel_module():
    tree = ast.parse(ESTIMATORS.read_text(encoding="utf-8"))
    assert _imports(tree) & FORBIDDEN_MODULES == set()


def test_estimators_do_not_read_the_profile_file():
    tree = ast.parse(ESTIMATORS.read_text(encoding="utf-8"))
    strings = {n.value for n in ast.walk(tree) if isinstance(n, ast.Constant) and isinstance(n.value, str)}
    assert not [s for s in strings if "indooro-channel-profiles" in s or s.endswith("channel/profiles")]


def test_the_check_detects_an_offending_import():
    bad = ast.parse("from .params import PARAMS\nimport channel_model")
    assert _imports(bad) & FORBIDDEN_MODULES == {"params", "channel_model"}
