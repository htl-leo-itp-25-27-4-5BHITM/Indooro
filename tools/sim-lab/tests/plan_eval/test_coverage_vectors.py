"""Rule coverage reproduces the shared planner vectors (spec: Coverage by the planner rule matches the planner)."""
from __future__ import annotations

import json
from pathlib import Path

import pytest

from indooro_sim.plan_eval import coverage as C

REPO = Path(__file__).resolve().parents[4]
VECTORS = json.loads((REPO / "scripts/beacon-planner/fixtures/vectors.json").read_text(encoding="utf-8"))


def _beacons(doc):
    return [(float(e["x"]), float(e["y"])) for e in doc["elements"] if e.get("type") == "beacon"]


@pytest.mark.parametrize("vector", VECTORS, ids=[v["name"] for v in VECTORS])
def test_vector(vector):
    res = C.rule_coverage(vector["layout"], _beacons(vector["layout"]), vector["radius"], vector["minBeacons"])
    exp = vector["expected"]
    assert res["counts"] == exp["counts"]
    assert res["walkableCells"] == exp["walkableCells"]
    assert res["ruleCoverage"] == pytest.approx(exp["coveredShare"], abs=1e-6)
    assert res["lowCoverageShare"] == pytest.approx(exp["lowCoverageShare"], abs=1e-6)


def test_there_are_vectors():
    assert len(VECTORS) >= 6


def test_rule_file_is_read_and_profile_override(tmp_path):
    rule = C.load_rule()
    assert (rule.radius_m, rule.min_beacons_per_cell, rule.max_low_coverage_share) == (8.0, 3, 0.05) and rule.profile == "market"
    assert C.load_rule(profile="testroom").radius_m == 10.0
    custom = tmp_path / "rule.json"
    custom.write_text(json.dumps({"radiusMeters": 5.0, "minBeaconsPerCell": 2, "maxLowCoverageShare": 0.1}), encoding="utf-8")
    r = C.load_rule(custom)
    assert (r.radius_m, r.min_beacons_per_cell) == (5.0, 2)
    with pytest.raises(ValueError):
        C.load_rule(tmp_path / "missing.json")


def test_density_figure():
    # 1000 walkable cells (25 x 40 with no elements), 12 beacons -> 1.2 per 100 m2
    assert C.beacons_per_100m2(12, 1000) == pytest.approx(1.2)
    assert C.beacons_per_100m2(0, 0) == 0.0
