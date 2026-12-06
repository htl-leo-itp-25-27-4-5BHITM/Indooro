"""Conformance of crowd.link_loss with channel/vectors/crowd-shadow.json (EP-59 design D8)."""
from __future__ import annotations

import json

import pytest

from conftest import REPO_ROOT
from indooro_sim import crowd
from indooro_sim.params import CrowdParams

DOC = json.loads((REPO_ROOT / "channel/vectors/crowd-shadow.json").read_text(encoding="utf-8"))
TOL = DOC["toleranceDb"]


def _params(case) -> CrowdParams:
    p = case["params"]
    return CrowdParams(**{k: p[k] for k in ("crowd_loss_db", "crowd_loss_cap_db", "crowd_body_radius_m", "crowd_edge_m",
                                            "crowd_exclude_radius_m")})


def test_file_is_the_expected_one():
    assert DOC["schema"] == "indooro-channel-vectors/1" and TOL == 0.0001
    assert len(DOC["cases"]) == 11
    assert all(c["terms"] == ["crowd_shadow"] and c["provenance"] == "hand-derived" for c in DOC["cases"])


@pytest.mark.parametrize("case", DOC["cases"], ids=lambda c: c["id"])
def test_case_passes(case):
    i = case["input"]
    got = crowd.link_loss(tuple(i["receiver"]), tuple(i["beacon"]), [tuple(a) for a in i["agents"]], _params(case))
    assert got == pytest.approx(case["expected"]["lossDb"], abs=TOL), case["id"]


def test_edge_and_quarter_edge_values():
    by = {c["id"]: c for c in DOC["cases"]}
    for cid, want in (("crowd-edge-middle", 5.0), ("crowd-quarter-edge", 8.535534)):
        i = by[cid]["input"]
        assert crowd.link_loss(tuple(i["receiver"]), tuple(i["beacon"]), [tuple(a) for a in i["agents"]],
                               _params(by[cid])) == pytest.approx(want, abs=TOL)
