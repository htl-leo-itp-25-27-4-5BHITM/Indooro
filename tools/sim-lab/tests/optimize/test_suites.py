"""Suite files, reserved design seeds and hash stability (spec: Seed overlap is rejected)."""
from __future__ import annotations

import json

import pytest

from indooro_sim.optimize import suite as S
from indooro_sim.optimize.inputs import PlanEvalError


def variant(tmp_path, **changes):
    doc = json.loads((S.OPTIMIZE_ROOT / "suites" / "quick.json").read_text())
    doc.update(changes)
    for w in doc["worlds"]:
        w["file"] = str((S.OPTIMIZE_ROOT / "suites" / w["file"]).resolve())
    p = tmp_path / "s.json"
    p.write_text(json.dumps(doc))
    return p


def test_shipped_suites_load_with_reserved_seeds():
    d, q = S.load_suite("default"), S.load_suite("quick")
    assert d.seeds == (3001, 3002, 3003) and q.seeds == (3001, 3002)
    assert d.scenarios == ("coverage-tour", "aisle-change") and [w.id for w in d.worlds] == ["nominal", "pessimistic"]
    assert (d.min_gain_pp, d.neighbours, d.strategy_regression_pp, d.overfit_fraction) == (0.5, 6, 1.0, 0.5)
    assert (d.max_matrix_cells, d.max_evals, d.time_limit_min) == (2_000_000, 120, 45.0)
    assert all(S.DESIGN_SEED_MIN <= s <= S.DESIGN_SEED_MAX for s in d.seeds + q.seeds)


@pytest.mark.parametrize("seed", [1, 5, 10, 1001, 1010, 2001, 2500, 2999, 3000, 4000])
def test_overlapping_or_out_of_range_seed_is_rejected(tmp_path, seed):
    with pytest.raises(PlanEvalError) as e:
        S.load_suite(str(variant(tmp_path, seeds=[3001, seed])))
    assert e.value.code == "E_SEED_OVERLAP"


def test_design_seeds_are_disjoint_from_every_other_suite():
    other = S.other_suites_seeds()
    assert {1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 1001, 1010, 2001, 2999} <= other
    for ref in ("default", "quick"):
        assert not set(S.load_suite(ref).seeds) & other


def test_suite_hash_is_stable_and_changes_with_content(tmp_path):
    assert S.load_suite("quick").sha256 == S.load_suite("quick").sha256
    assert S.load_suite("quick").sha256 != S.load_suite("default").sha256
    assert S.load_suite(str(variant(tmp_path, minGainPp=0.7))).sha256 != S.load_suite("quick").sha256


def test_invalid_suites(tmp_path):
    for changes in ({"scenarios": ["nope"]}, {"schema": "x"}, {"seeds": []}):
        with pytest.raises(PlanEvalError):
            S.load_suite(str(variant(tmp_path, **changes)))
    with pytest.raises(PlanEvalError):
        S.load_suite(str(tmp_path / "missing.json"))
