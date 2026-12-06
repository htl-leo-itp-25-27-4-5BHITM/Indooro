"""Drift guards: the Python copies of the EP-12 reachability rules and of LayoutDocumentValidator are pinned to
their originals (shared conformance vectors, rule file, Java constants). A change in an original that is not
mirrored here fails these tests."""
from __future__ import annotations

import json
import re
from pathlib import Path

import pytest

from indooro_sim.storegen import validate as V

REPO = Path(__file__).resolve().parents[4]
VECTORS = REPO / "spatial" / "vectors" / "reachability.json"
RULE = REPO / "backend/indooro_server/src/main/resources/readiness/reachability-rule.json"
JAVA = REPO / "backend/indooro_server/src/main/java/at/htl/service/LayoutDocumentValidator.java"

COMPARABLE = {"SHELF_UNREACHABLE", "CHECKOUT_NOT_CONNECTED", "WALKABLE_DISCONNECTED", "ENTRANCE_NOT_CONNECTED"}


def _is_int(v):
    return isinstance(v, int) and not isinstance(v, bool)


def _cases():
    out = []
    for c in json.loads(VECTORS.read_text("utf-8"))["cases"]:
        els = c["layout"]["elements"]
        integer = all(_is_int(e.get(k)) for e in els for k in ("x", "y", "width", "height")) \
            and not any(e.get("rotation") for e in els)
        codes = {f["code"] for f in c["expected"]}
        if integer and codes <= COMPARABLE and _is_int(c["layout"]["gridSize"]["width"]):
            out.append(c)
    return out


def test_enough_vector_cases_are_comparable():
    assert len(_cases()) >= 10


def test_isolated_region_threshold_matches_rule_file():
    assert json.loads(RULE.read_text("utf-8"))["minIsolatedRegionCells"] == V.MIN_ISOLATED_REGION_CELLS
    assert json.loads(VECTORS.read_text("utf-8"))["rule"]["minIsolatedRegionCells"] == V.MIN_ISOLATED_REGION_CELLS


@pytest.mark.parametrize("case", _cases(), ids=lambda c: c["id"])
def test_ep12_copy_agrees_with_shared_vectors(case):
    layout = json.loads(json.dumps(case["layout"]))
    names = {}
    for n, e in enumerate(layout["elements"], start=1):
        names[n] = e["id"]
        e["id"] = n
    size, rects, bad = V._rects(layout)
    assert not bad
    got = V.ep12_findings(layout, size, rects)
    unreachable = {names[i] for f in got if f.code == "E_UNREACHABLE_SHELF" for i in f.element_ids}
    pocket = any(f.code == "E_POCKET" and "WALKABLE_DISCONNECTED" in f.message for f in got)
    entrance = any(f.code == "E_POCKET" and "ENTRANCE_NOT_CONNECTED" in f.message for f in got)
    exp = case["expected"]
    exp_unreachable = {f["elementId"] for f in exp if f["code"] in ("SHELF_UNREACHABLE", "CHECKOUT_NOT_CONNECTED")}
    assert unreachable == exp_unreachable
    assert pocket == any(f["code"] == "WALKABLE_DISCONNECTED" for f in exp)
    assert entrance == any(f["code"] == "ENTRANCE_NOT_CONNECTED" for f in exp)


def test_backend_constants_match_java_source():
    src = JAVA.read_text("utf-8")

    def const(name):
        m = re.search(rf"{name}\s*=\s*([0-9_]+)", src)
        assert m, f"{name} not found in LayoutDocumentValidator.java (renamed? update storegen/validate.py)"
        return int(m.group(1).replace("_", ""))

    assert const("MAX_DOCUMENT_BYTES") == V.MAX_DOCUMENT_BYTES
    assert const("MAX_ELEMENTS") == V.MAX_ELEMENTS
    assert const("MAX_TEXT_LENGTH") == V.MAX_TEXT_LENGTH
    assert const("MAX_GRID_DIMENSION") == V.MAX_GRID_DIMENSION
    assert const("MAX_MOBILE_ELEMENT_ID") == V.MAX_MOBILE_ELEMENT_ID
