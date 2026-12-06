"""Candidate list equals the planner's; conformance pin of the demo layout (spec: Proposed positions ...)."""
from __future__ import annotations

import sys

import pytest

from indooro_sim.optimize import candidates as C
from indooro_sim.optimize.inputs import PlanEvalError

from .conftest import DEMO_LAYOUT, MINI_LAYOUT

PINNED_COUNT = 262
PINNED_FIRST = [(0.0, 1.0, "wall"), (0.0, 3.0, "wall"), (0.0, 5.0, "wall"), (0.0, 7.0, "wall"), (0.0, 9.0, "wall"),
                (0.0, 11.0, "wall"), (0.0, 13.0, "wall"), (0.0, 15.0, "wall"), (0.0, 17.0, "wall"), (0.0, 19.0, "wall")]


def test_demo_layout_conformance_with_the_planner():
    cs = C.planner_candidates(DEMO_LAYOUT)
    assert len(cs) == PINNED_COUNT, f"planner candidate count changed: {len(cs)} instead of {PINNED_COUNT}"
    assert [(c.x, c.y, c.mount) for c in cs.items[:10]] == PINNED_FIRST, "planner candidate rows changed"
    assert cs.source == "planner" and len(cs.sha256) == 64 and not cs.thinned


def test_ids_are_indices_sorted_by_x_y_mount():
    cs = C.planner_candidates(DEMO_LAYOUT)
    assert [c.id for c in cs.items] == list(range(len(cs)))
    keys = [(c.x, c.y, c.mount) for c in cs.items]
    assert keys == sorted(keys)


def test_loading_does_not_leave_planner_modules_behind():
    C.planner_candidates(MINI_LAYOUT)
    assert "layout" not in sys.modules and "candidates" not in sys.modules and str(C.PLANNER_DIR) not in sys.path


def test_no_candidates_without_planner_and_csv(tmp_path):
    with pytest.raises(PlanEvalError) as e:
        C.load_candidates(MINI_LAYOUT, planner_dir=tmp_path)
    assert e.value.code == "E_NO_CANDIDATES"


def test_foreign_layout_module_is_refused(monkeypatch, tmp_path):
    import types
    fake = types.ModuleType("layout")
    fake.__file__ = str(tmp_path / "layout.py")
    monkeypatch.setitem(sys.modules, "layout", fake)
    with pytest.raises(PlanEvalError) as e:
        C.planner_candidates(MINI_LAYOUT)
    assert e.value.code == "E_NO_CANDIDATES"
    assert sys.modules["layout"] is fake


def test_candidates_csv(tmp_path):
    p = tmp_path / "c.csv"
    p.write_text("id,x_m,y_m,mount,notes\n9,5,2,wall,\n3,1,2,shelf-top,a\n")
    cs = C.load_candidates(MINI_LAYOUT, planner_dir=tmp_path / "none", candidates_csv=p)
    assert [(c.id, c.x) for c in cs.items] == [(0, 1.0), (1, 5.0)] and cs.source == "c.csv"
    p.write_text("x,y\n1,2\n")
    with pytest.raises(PlanEvalError):
        C.csv_candidates(p)


def test_snap_prefers_nearest_then_lower_index():
    cs = C.planner_candidates(MINI_LAYOUT)
    c = cs.items[3]
    assert C.snap_to_candidate(cs, c.x + 0.01, c.y).id == c.id
    assert C.snap_to_candidate(cs, c.x, c.y, exclude={c.id}).id != c.id
