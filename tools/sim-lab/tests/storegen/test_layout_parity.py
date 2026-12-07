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

def divergence_rule_violation(c: dict) -> None:
    """Fails (pytest.fail) when a case's divergence entry is missing or stale."""
    java, py = c["expect"]["java"], c["expect"]["python"]
    if (java != py) != ("divergence" in c):
        pytest.fail(f"case {c['id']}: a divergence is required exactly when expect.java != expect.python"
                    + (f" (stale divergence {c['divergence']}: the copy now agrees; remove it)"
                       if "divergence" in c else ""))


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
        divergence_rule_violation(c)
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


def inventory_problems(source: str):
    """(new, gone) messages of the extracted Java literals against the inventory; exact set comparison."""
    sites = extract_literals(source)
    found = {text: line for line, text in sites}
    listed = {m["text"] for m in DOC["javaMessages"]}
    new = [f"line {found[t]}: {t!r}" for t in found if t not in listed]
    gone = [repr(t) for t in listed if t not in found]
    return new, gone


def test_inventory_equals_java_source():
    assert JAVA.is_file(), f"Java validator not found at {JAVA}"
    new, gone = inventory_problems(JAVA.read_text("utf-8"))
    assert not new, "new Java rejection not in parity inventory: " + "; ".join(new)
    assert not gone, "listed Java rejection no longer in the source: " + "; ".join(gone)


def test_a_new_java_rejection_is_reported_with_literal_and_line():
    source = JAVA.read_text("utf-8")
    lines = source.splitlines()
    lines.insert(9, '        throw badRequest("neue Regel muss gelten.");')
    new, gone = inventory_problems("\n".join(lines))
    assert new == ["line 10: 'neue Regel muss gelten.'"]
    assert gone == []


def test_a_reworded_literal_with_overlapping_tail_is_new_and_gone():
    source = JAVA.read_text("utf-8")
    assert '" ist erforderlich."' in source
    reworded = source.replace('" ist erforderlich."', '" ist hier erforderlich."', 1)
    new, gone = inventory_problems(reworded)
    assert len(new) == 1 and "' ist hier erforderlich.'" in new[0]
    assert gone == [repr(" ist erforderlich.")]
    # a literal that merely contains a listed one is not accepted by containment
    extra = source + '\n    throw badRequest("Achtung: " + x + " ist erforderlich. Bitte.");\n'
    new, gone = inventory_problems(extra)
    assert new and "' ist erforderlich. Bitte.'" in new[0] and gone == []


def _case(java, python, **extra):
    return {"id": "crafted", "expect": {"java": java, "python": python}, **extra}


def test_divergent_case_without_register_entry_fails_naming_the_case():
    with pytest.raises(pytest.fail.Exception, match=r"case crafted: a divergence is required"):
        divergence_rule_violation(_case("reject", "accept"))


def test_cited_divergence_whose_verdicts_agree_fails_as_stale():
    with pytest.raises(pytest.fail.Exception, match=r"stale divergence D-01"):
        divergence_rule_violation(_case("reject", "reject", divergence="D-01"))
    divergence_rule_violation(_case("reject", "accept", divergence="D-01"))
    divergence_rule_violation(_case("accept", "accept"))


def test_storegen_md_lists_the_divergence_ids():
    text = STOREGEN_MD.read_text("utf-8")
    assert set(re.findall(r"\bD-\d\d\b", text)) == set(DIVERGENCES)


def test_storegen_md_lists_what_is_not_mirrored_and_how_it_closes():
    rows = {}
    for line in STOREGEN_MD.read_text("utf-8").splitlines():
        cells = [c.strip() for c in line.strip().strip("|").split("|")]
        if len(cells) == 4 and re.fullmatch(r"D-\d\d", cells[0]):
            rows[cells[0]] = cells
    assert set(rows) == set(DIVERGENCES)
    for did, (_, reason, impact, closes) in rows.items():
        assert reason and impact and closes, f"{did}: reason, generator impact and closing step must be filled"
        assert len(closes) > 5, f"{did}: closing step too short"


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


# ------------------------------------------------------------------ negative controls (EP-140)
# Each test feeds one deliberate drift to a guard above and asserts the failure text. Mutation per test:
#   wrong expect.python          -> test_case fails with `parity mismatch: case <id>`
#   missing expect.python flip   -> same guard, the other direction (accept expected, copy rejects)
#   minCases above the count     -> test_case_count_and_summary fails

def _case_by_id(case_id: str) -> dict:
    return copy.deepcopy(next(c for c in DOC["cases"] if c["id"] == case_id))


def test_case_fails_naming_the_case_when_expect_python_is_wrong_accept():
    drifted = _case_by_id("id-duplicate")  # the copy rejects a duplicate id
    drifted["expect"]["python"] = "accept"
    with pytest.raises(pytest.fail.Exception) as info:
        test_case(drifted)
    text = str(info.value)
    assert "parity mismatch: case id-duplicate" in text
    assert "(rule id-duplicate)" in text and "expects python=accept, copy gave reject" in text
    assert "validate.py" in text  # the message tells where to fix it


def test_case_fails_naming_the_case_when_expect_python_is_wrong_reject():
    drifted = _case_by_id("elements-5000")  # the copy accepts 5000 elements
    drifted["expect"]["python"] = "reject"
    with pytest.raises(pytest.fail.Exception) as info:
        test_case(drifted)
    text = str(info.value)
    assert "parity mismatch: case elements-5000" in text
    assert "expects python=reject, copy gave accept" in text


def test_case_passes_for_the_unmutated_control_cases():
    test_case(_case_by_id("id-duplicate"))
    test_case(_case_by_id("elements-5000"))


def test_case_count_below_min_cases_fails_with_both_numbers(monkeypatch):
    monkeypatch.setitem(DOC, "minCases", len(DOC["cases"]) + 1)
    with pytest.raises(AssertionError) as info:
        test_case_count_and_summary(None)
    text = str(info.value)
    assert f"layout parity: {len(DOC['cases'])} cases, minCases is {len(DOC['cases']) + 1}" in text
    assert "deleting cases needs a visible change of minCases" in text


def test_deleting_a_case_below_min_cases_fails(monkeypatch):
    count = len(DOC["cases"])
    monkeypatch.setitem(DOC, "cases", DOC["cases"][:-1])
    with pytest.raises(AssertionError, match=rf"layout parity: {count - 1} cases, minCases is {DOC['minCases']}"):
        test_case_count_and_summary(None)


def test_generator_fixtures_contain_no_beacon_element():
    for path in sorted((STOREGEN / "fixtures").glob("*.layout.json")):
        doc = json.loads(path.read_text(encoding="utf-8"))
        for element in doc.get("elements", []):
            assert element.get("type") != "beacon", f"{path.name} contains a beacon element"
            for key in ("beaconId", "beaconCode", "identityKey"):
                assert key not in element, f"{path.name} element has key {key}"
