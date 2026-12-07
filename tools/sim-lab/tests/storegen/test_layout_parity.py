"""Parity of the generator's copy of the backend document rules with LayoutDocumentValidator (EP-94).

The shared cases live in storegen/parity/layout-document-parity.json; the Java side runs them in
backend/indooro_server/src/test/java/at/htl/service/LayoutDocumentParityTest.java. This file runs the Python copy
(`validate_backend_rules`) on the same cases and checks the inventory of Java rejection messages against the Java
source. There is no skip and no expected-failure mechanism.
"""
from __future__ import annotations

import copy
import json
import re
from pathlib import Path
from typing import List, Tuple

import pytest

from indooro_sim.storegen import validate as V

from .conftest import REPO_ROOT, STOREGEN

PARITY = STOREGEN / "parity" / "layout-document-parity.json"
JAVA = REPO_ROOT / "backend/indooro_server/src/main/java/at/htl/service/LayoutDocumentValidator.java"
STOREGEN_MD = STOREGEN.parent / "docs" / "STOREGEN.md"
CASE_ID = re.compile(r"^[a-z0-9-]+$")
FIX = ("Fix tools/sim-lab/indooro_sim/storegen/validate.py or register a divergence in "
       "layout-document-parity.json.")

DOC = json.loads(PARITY.read_text("utf-8"))
MESSAGES = {m["id"]: m for m in DOC["javaMessages"]}
DIVERGENCES = {d["id"]: d for d in DOC["divergences"]}


def expand(case: dict):
    """Same expansion as the Java runner: base plus `count` copies of the template with consecutive ids."""
    if "expand" not in case:
        return case["layout"]
    spec = case["expand"]
    layout = copy.deepcopy(spec["base"])
    for i in range(spec["count"]):
        element = copy.deepcopy(spec["elementTemplate"])
        element["id"] = spec["idFrom"] + i
        layout["elements"].append(element)
    return layout


# ------------------------------------------------------------------ Java source extractor

class ExtractError(Exception):
    pass


_THROW = re.compile(r"\bthrow\b")
_CALL = re.compile(r"^\s*throw badRequest\((.*)\);\s*$")
_LAST_LITERAL = re.compile(r'(?:^|\+)\s*"((?:[^"\\]|\\.)*)"\s*$')


def extract_literals(source: str) -> List[Tuple[int, str]]:
    """Final string literal of every `throw badRequest(...)` site; fails with the line number otherwise."""
    out: List[Tuple[int, str]] = []
    for n, line in enumerate(source.splitlines(), start=1):
        if not _THROW.search(line):
            continue
        call = _CALL.match(line)
        literal = _LAST_LITERAL.search(call.group(1)) if call else None
        if not literal:
            raise ExtractError(f"cannot parse rejection at line {n}: {line.strip()}; "
                               "update the extractor or the inventory")
        out.append((n, json.loads('"' + literal.group(1) + '"')))
    return out


def test_extractor_reads_plain_and_concatenated_calls():
    src = 'x\n  throw badRequest("a muss b.");\n    throw badRequest("elements[" + i + "].id ist \\"x\\".");\n'
    assert extract_literals(src) == [(2, "a muss b."), (3, '].id ist "x".')]


def test_extractor_fails_on_multi_line_call():
    with pytest.raises(ExtractError, match=r"cannot parse rejection at line 2"):
        extract_literals('x\n throw badRequest(\n  "a");\n')


def test_extractor_fails_on_non_literal_argument():
    with pytest.raises(ExtractError, match=r"cannot parse rejection at line 1"):
        extract_literals("throw badRequest(message);\n")


def test_extractor_fails_on_foreign_throw():
    with pytest.raises(ExtractError, match=r"cannot parse rejection at line 1"):
        extract_literals('throw new IllegalStateException("x");\n')


# ------------------------------------------------------------------ structure of the file

def test_file_structure():
    assert DOC["schema"] == "indooro-layout-parity/1"
    ids = [c["id"] for c in DOC["cases"]]
    assert len(ids) == len(set(ids)), "duplicate case ids"
    assert len(MESSAGES) == len(DOC["javaMessages"]) and len(DIVERGENCES) == len(DOC["divergences"])
    cited_div, cited_msg = set(), set()
    for c in DOC["cases"]:
        assert CASE_ID.fullmatch(c["id"]), c["id"]
        assert ("layout" in c) != ("expand" in c), f"case {c['id']}: exactly one of layout and expand"
        java, py = c["expect"]["java"], c["expect"]["python"]
        assert {java, py} <= {"accept", "reject"}, c["id"]
        assert (java == "reject") == ("message" in c), f"case {c['id']}: message exactly when java rejects"
        if "message" in c:
            assert c["message"] in MESSAGES, f"case {c['id']}: unknown message {c['message']}"
            cited_msg.add(c["message"])
        if (java != py) != ("divergence" in c):
            pytest.fail(f"case {c['id']}: a divergence is required exactly when expect.java != expect.python"
                        + (f" (stale divergence {c['divergence']}: the copy now agrees; remove it)"
                           if "divergence" in c else ""))
        if "divergence" in c:
            assert c["divergence"] in DIVERGENCES, f"case {c['id']}: unknown divergence"
            cited_div.add(c["divergence"])
    assert cited_div == set(DIVERGENCES), f"divergences not cited by any case: {set(DIVERGENCES) - cited_div}"
    for m in DOC["javaMessages"]:
        assert m["mirror"] in ("mirrored", "divergent", "constant")
        if m["mirror"] == "divergent":
            assert m["divergence"] in DIVERGENCES and m["id"] in DIVERGENCES[m["divergence"]]["messages"], m["id"]
        if m["mirror"] != "constant":
            assert m["id"] in cited_msg, f"message {m['id']} has no case"


def test_inventory_equals_java_source():
    assert JAVA.is_file(), f"Java validator not found at {JAVA}"
    sites = extract_literals(JAVA.read_text("utf-8"))
    found = {text: line for line, text in sites}
    listed = {m["text"] for m in DOC["javaMessages"]}
    new = [f"line {found[t]}: {t!r}" for t in found if t not in listed]
    gone = [repr(t) for t in listed if t not in found]
    assert not new, "new Java rejection not in parity inventory: " + "; ".join(new)
    assert not gone, "listed Java rejection no longer in the source: " + "; ".join(gone)


def test_storegen_md_lists_the_divergence_ids():
    text = STOREGEN_MD.read_text("utf-8")
    assert set(re.findall(r"\bD-\d\d\b", text)) == set(DIVERGENCES)


# ------------------------------------------------------------------ the cases

def _verdict(layout) -> Tuple[str, list]:
    findings = V.validate_backend_rules(layout)
    return ("reject" if findings else "accept"), findings


@pytest.mark.parametrize("case", [pytest.param(c, id=c["id"]) for c in DOC["cases"]])
def test_case(case):
    got, findings = _verdict(expand(case))
    expected = case["expect"]["python"]
    if got != expected:
        pytest.fail(f"parity mismatch: case {case['id']} (rule {case.get('message', '-')}): fixture expects "
                    f"python={expected}, copy gave {got} [{'; '.join(str(f) for f in findings)}]. {FIX}")


def test_case_count_and_summary(capsys):
    total, minimum = len(DOC["cases"]), DOC["minCases"]
    assert total >= minimum, (f"layout parity: {total} cases, minCases is {minimum}; deleting cases needs a "
                              "visible change of minCases in the same file")
    divergent = sorted({c["divergence"] for c in DOC["cases"] if "divergence" in c})
    with capsys.disabled():
        print(f"\nlayout parity: {total} cases, {sum('divergence' in c for c in DOC['cases'])} divergent "
              f"({', '.join(divergent)})")
