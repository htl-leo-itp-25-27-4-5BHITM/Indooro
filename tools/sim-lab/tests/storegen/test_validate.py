"""Validation findings: one positive and one negative case per code (task 2.2) and one negative test per backend
rule of design D4 item 4."""
from __future__ import annotations

import copy

import pytest

from indooro_sim.storegen import archetype as A, validate as V
from indooro_sim.storegen.build import Intent


def shelf(i, x, y, w, h, cat=None, meter=None):
    e = {"id": 9100000000 + i, "type": "shelf", "x": x, "y": y, "width": w, "height": h, "label": f"Regal {i}"}
    if cat:
        e["category"] = cat
        e["meter"] = meter if meter is not None else int(cat.split("/")[1])
    return e


def base():
    """12 x 12 m, two shelf rows with a 2 m aisle between them, entrance at the bottom. Valid."""
    return {"shopName": "SYNTHETISCH test seed 0 (keine Messung)", "gridSize": {"width": 12, "height": 12},
            "exportDate": "2026-01-01T00:00:00.000Z",
            "elements": [shelf(1, 2, 2, 3, 6, "501/1"), shelf(2, 7, 2, 3, 6, "502/1"),
                         {"id": 9100000003, "type": "checkout", "x": 1, "y": 10, "width": 2, "height": 2},
                         {"id": 9100000004, "type": "entrance", "x": 8, "y": 10, "width": 3, "height": 2}]}


def codes(findings):
    return sorted({f.code for f in findings})


def test_positive_case_has_no_finding():
    assert V.check(base()) == []


def test_overlap_names_both_ids():
    lay = base()
    lay["elements"].append(shelf(5, 3, 3, 3, 3, "503/1"))
    f = [x for x in V.check(lay) if x.code == "E_OVERLAP"]
    assert f and set(f[0].element_ids) == {9100000001, 9100000005}


def test_entrance_overlap_is_allowed():
    lay = base()
    lay["elements"].append(shelf(5, 8, 10, 1, 1, "503/1"))   # inside the (non-blocking) entrance rectangle
    assert "E_OVERLAP" not in codes(V.check(lay))


def test_outside_grid():
    lay = base()
    lay["elements"][0]["x"] = 10
    assert "E_OUTSIDE_GRID" in codes(V.check(lay))
    lay2 = base()
    lay2["elements"][0]["y"] = -1
    assert "E_OUTSIDE_GRID" in codes(V.check(lay2))


def test_unreachable_shelf_enclosed_by_shelves():
    lay = base()
    ring = [(x, y) for x in (4, 5, 6) for y in (9, 10, 11) if (x, y) != (5, 10)]
    n = 10
    lay["elements"] = [e for e in lay["elements"] if e["type"] != "checkout"]
    for x, y in ring:
        n += 1
        lay["elements"].append(shelf(n, x, y, 1, 1, f"51{n % 10}/{n}"))
    lay["elements"].append(shelf(99, 5, 10, 1, 1, "520/1"))
    f = [x for x in V.check(lay) if x.code == "E_UNREACHABLE_SHELF"]
    assert 9100000099 in {i for x in f for i in x.element_ids}


def test_pocket_when_a_wall_splits_the_store():
    lay = base()
    lay["elements"] = [e for e in lay["elements"] if e["type"] != "shelf"]
    lay["elements"].append(shelf(7, 5, 0, 1, 10, "510/1"))   # wall with a closed top and bottom gap row below
    lay["elements"].append(shelf(8, 5, 10, 1, 2, "510/2"))   # now the wall spans the full height
    f = V.check(lay)
    assert "E_POCKET" in codes(f)


def test_pocket_when_entrance_is_walled_in():
    lay = base()
    lay["elements"].append(shelf(7, 7, 9, 5, 1, "510/1"))
    lay["elements"].append(shelf(8, 7, 10, 1, 2, "510/2"))
    lay["elements"].append(shelf(9, 11, 10, 1, 2, "510/3"))
    f = V.check(lay)
    assert "E_POCKET" in codes(f) and "E_UNREACHABLE_SHELF" in codes(f)   # entrance pocket, shelves outside


def test_aisle_width_positive_and_negative():
    lay = base()
    probe = (5, 5)    # between the shelf rows at x 5..6 -> 2 m vertical aisle
    assert V.check(lay, intents=[Intent("vertical", probe, 2)]) == []
    wrong = V.check(lay, intents=[Intent("vertical", probe, 3)])
    assert codes(wrong) == ["E_AISLE_WIDTH"]
    assert codes(V.check(lay, intents=[Intent("horizontal", probe, 2)])) == ["E_AISLE_WIDTH"]


def test_range_findings():
    arch = A.load("convenience")
    lay = base()
    f = V.check(lay, arch)
    assert "E_RANGE" in codes(f)           # 12 x 12 is outside the convenience height range, 1 checkout is fine
    lay2 = base()
    lay2["elements"][0]["x"] = 2.5
    assert "E_RANGE" in codes(V.check(lay2))
    lay3 = base()
    lay3["elements"].append({"id": 9100000009, "type": "wall", "x": 0, "y": 0, "width": 1, "height": 1})
    assert any("not shelf" in str(x) for x in V.check(lay3, arch))
    lay4 = base()
    lay4["shopName"] = "Real Shop"
    assert any("shopName" in str(x) for x in V.check(lay4, arch))
    lay5 = base()
    lay5["boundary"] = []
    assert any("boundary" in str(x) for x in V.check(lay5, arch))


# ---- backend rules, one negative test each (comments name the Java method)

def rules(lay):
    return V.validate_backend_rules(lay)


def test_backend_positive():
    assert rules(base()) == []


def test_rule_document_size():                        # validate: MAX_DOCUMENT_BYTES
    lay = base()
    lay["padding"] = "x" * 1_100_000
    assert any("1 MiB" in f.message for f in rules(lay))


def test_rule_element_count():                        # validate: MAX_ELEMENTS
    lay = base()
    lay["elements"] = [{"id": 1000 + i, "type": "poi", "x": 0, "y": 0, "width": 1, "height": 1} for i in range(5001)]
    assert any("5000" in f.message for f in rules(lay))


def test_rule_grid_size():                            # validate: MAX_GRID_DIMENSION
    lay = base()
    lay["gridSize"]["width"] = 1001
    assert any("gridSize.width" in f.message for f in rules(lay))


@pytest.mark.parametrize("bad", [0, -4, 9007199254740992, "9100000001", 1.5, None])
def test_rule_mobile_element_id(bad):                 # validateMobileElementIds
    lay = base()
    lay["elements"][0]["id"] = bad
    assert any("safe integer" in f.message for f in rules(lay))


def test_rule_unique_id():                            # validate: validateId
    lay = base()
    lay["elements"][1]["id"] = lay["elements"][0]["id"]
    assert any("duplicates" in f.message for f in rules(lay))


@pytest.mark.parametrize("bad", ["0/1", "501/0", "501", "1/2/3", "abc/1", "10000/1", "501/1000", " /1"])
def test_rule_category_pattern(bad):                  # validatePublishedShelfRouting
    lay = base()
    lay["elements"][0]["category"] = bad
    assert any("shelf section" in f.message for f in rules(lay))


def test_rule_category_unique_names_both_ids():       # validatePublishedShelfRouting
    lay = base()
    lay["elements"][1]["category"] = "501/1"
    f = [x for x in rules(lay) if "two shelves" in x.message]
    assert f and set(f[0].element_ids) == {9100000001, 9100000002}
    assert f[0].code == "E_BACKEND_RULE"


def test_rule_meter_equals_section():                 # validatePublishedShelfRouting
    lay = base()
    lay["elements"][0]["meter"] = 4
    assert any("meter must equal" in f.message for f in rules(lay))


def test_rule_meter_whole_number():                   # validateMeter
    lay = base()
    lay["elements"][0]["meter"] = 1.5
    assert any("meter" in f.message for f in rules(lay))


def test_rule_text_length():                          # validateText
    lay = base()
    lay["elements"][0]["label"] = "x" * 201
    assert any("200" in f.message for f in rules(lay))


def test_rule_layout_code_must_match_category():      # validatePublishedShelfRouting
    lay = base()
    lay["elements"][0]["layoutCode"] = "502/1/1/1"
    assert any("layoutCode" in f.message for f in rules(lay))


def test_check_reports_backend_rule_with_code():
    lay = base()
    lay["elements"][1]["category"] = "501/1"
    assert "E_BACKEND_RULE" in codes(V.check(lay))
    assert "E_BACKEND_RULE" not in codes(V.check(lay, backend_rules=False))


# ---- generate

def test_exhausted_redraws_fail_loudly():
    arch = A.load("convenience")
    arch["size"] = {"widthM": [4, 4], "heightM": [4, 4]}
    with pytest.raises(V.StoreGenError) as e:
        V.generate(arch, 1)
    assert e.value.code == "E_STOREGEN_NO_FIT" and "50 draws" in str(e.value)


def test_generate_does_not_repair_a_candidate(monkeypatch):
    """A candidate with a finding is redrawn, never modified: the returned layout is exactly a drawn candidate."""
    from indooro_sim.storegen import build
    calls = []
    real = build.draw_candidate

    def spy(*a, **k):
        c = real(*a, **k)
        calls.append(copy.deepcopy(c.layout))
        return c
    monkeypatch.setattr(V, "draw_candidate", spy)
    g = V.generate(A.load("supermarket"), 5)
    assert g.layout == calls[g.draws - 1] and len(calls) == g.draws


# ---- EP-94: differences between the copy and the backend, closed (names follow the Java method)

def test_validate_routing_trim_keeps_no_break_space():          # validatePublishedShelfRouting
    assert rules(_set_category(" 1/2"))                  # String.trim keeps U+00A0: pattern fails
    assert not rules(_set_category("\x011/2\x01"))            # String.trim removes control characters


def _set_category(category):
    lay = base()
    lay["elements"][0].update(category=category, meter=2)
    return lay


def test_validate_routing_ascii_digits_only():                  # validatePublishedShelfRouting
    assert rules(_set_category("1/2٣"))
    lay = _set_category("1/2")
    lay["elements"][0]["layoutCode"] = "1/2/3/٤"
    assert rules(lay)


def test_validate_routing_product_targets_need_category():      # validatePublishedShelfRouting
    for extra in ({"layoutCode": "1/2/3/4"}, {"layoutCode": 5}, {"productPositions": [{"x": 1}]}):
        lay = base()
        lay["elements"][0].pop("category")
        lay["elements"][0].pop("meter")
        lay["elements"][0].update(extra)
        assert rules(lay), extra


def test_validate_meter_int_range():                            # validateMeter
    lay = base()
    lay["elements"][2]["meter"] = 2147483648
    assert rules(lay)
    lay["elements"][2]["meter"] = 2147483647
    assert not rules(lay)


def test_validate_type_is_required_and_bounded():               # validate
    for bad in (None, "  ", 7, "t" * 201, "\U0001F600" * 101):
        lay = base()
        lay["elements"][2]["type"] = bad
        assert rules(lay), bad
    lay = base()
    lay["elements"][2]["type"] = " "                       # String.isBlank: not blank
    assert not rules(lay)


def test_validate_text_length_counts_utf16_units():             # validateText
    lay = base()
    lay["elements"][0]["label"] = "\U0001F600" * 100
    assert not rules(lay)
    lay["elements"][0]["label"] = "\U0001F600" * 101
    assert rules(lay)


def test_validate_non_object_layout_is_a_finding():             # validate
    for bad in ([1], "x", None, 42):
        found = rules(bad)
        assert found and {f.code for f in found} == {"E_BACKEND_RULE"}, bad
