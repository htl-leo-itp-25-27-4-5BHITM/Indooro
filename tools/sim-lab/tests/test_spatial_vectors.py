"""Conformance: indooro_sim.spatial.derive reproduces every case of spatial/vectors/*.json (capability spatial-store-model)."""
from __future__ import annotations

import json
from pathlib import Path

import pytest

from indooro_sim import spatial

REPO_ROOT = Path(__file__).resolve().parents[3]
VECTOR_DIR = REPO_ROOT / "spatial" / "vectors"
COMPARED = ("grid", "blockedRows", "components", "entrances", "targets", "aisles")


def _cases():
    out = []
    for path in sorted(VECTOR_DIR.glob("*.json")):
        data = json.loads(path.read_text(encoding="utf-8"))
        if data.get("schema") != "indooro-spatial-vectors/1":
            continue  # reachability.json has its own schema and consumers; vectors.schema.json is not a vector file
        for case in data["cases"]:
            out.append(pytest.param(data.get("params", {}), case, id=f"{path.stem}:{case['id']}"))
    return out


def test_vector_files_exist():
    assert len(_cases()) >= 40


@pytest.mark.parametrize("params,case", _cases())
def test_derive_matches_vector(params, case):
    got = spatial.derive(case["layout"], params)
    for key in COMPARED:
        assert got[key] == case["expected"][key], f"{case['id']}: {key} differs"
    for probe in case["expected"].get("aisleAt", []):
        x, y = probe["point"]
        assert spatial.aisle_at(got, x + 0.5, y + 0.5) == probe["aisleId"]


def test_build_arrays_consistent_with_model():
    case = json.loads((VECTOR_DIR / "aisles.json").read_text(encoding="utf-8"))["cases"][0]
    m = spatial.build(case["layout"])
    assert m.walkable.shape == (5, 6)
    assert int(m.walkable.sum()) == 10
    assert m.aisle_id(2.5, 0.5) == "V2_0"
    assert m.aisle_id(0.5, 0.5) is None
    assert m.obstacle_id[0, 0] == 0 and m.obstacle_id[0, 4] == 1 and m.obstacle_id[0, 2] == -1
