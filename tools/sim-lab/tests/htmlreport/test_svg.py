"""SVG builders: determinism, fixed decimals, no URL, escaping, label strip in every builder (task 1.3)."""
from __future__ import annotations

import re

from indooro_sim.bench.htmlreport import provenance as P
from indooro_sim.bench.htmlreport import svg as S

PROV = P.make("simulated", "smoke", "ab" * 32, "label")


def all_svgs():
    return {
        "stacked": S.stacked_bar([("trilateration / matched", (0.5, 0.25, 0.125, 0.125), "n=3"), ("empty", None, "")], PROV, "Aisle shares", "f1"),
        "dots": S.dot_plot([("p90", [S.Item(0, 2.5, 2.0, 3.0), S.Item(1, 3.0, 2.5, 3.5, True), S.Item(2, None, note="insufficient data (n=12)")])],
                           PROV, "Errors", "f2", "metres", legend=[(0, "a"), (1, "b")], zero_line=True),
        "curve": S.step_curve([("a", 0, [(0.0, 0.0), (1.0, 0.5), (2.0, 1.0)]), ("b", 1, [])], PROV, "CDF", "f3", "error in metres", 2.0),
        "reliability": S.reliability([("a", 0, [(0.3, 0.35, 40), (0.6, 0.5, 12)])], PROV, "Calibration", "f4"),
    }


def test_every_builder_carries_origin_title_and_label_strip():
    for name, svg in all_svgs().items():
        assert svg.startswith("<svg ") and svg.endswith("</svg>"), name
        assert 'data-origin="simulated"' in svg, name
        assert "<title>" in svg and 'aria-label="' in svg, name
        assert re.search(r"<text [^>]*>SIMULATED \| corpus abababab \| smoke</text>", svg), name


def test_deterministic_and_no_url():
    a, b = all_svgs(), all_svgs()
    assert a == b
    for name, svg in a.items():
        assert "http" not in svg and "xmlns" not in svg and "<script" not in svg and "<image" not in svg, name


def test_golden_three_point_curve():
    svg = S.step_curve([("a", 0, [(0.0, 0.0), (1.0, 0.5), (2.0, 1.0)])], PROV, "CDF", "g", "m", 2.0)
    assert '<path d="M56.00,270.00 H356.00 V155.00 H656.00 V40.00" fill="none" stroke="#1f6fb4" stroke-width="2"><title>a</title></path>' in svg


def test_golden_stacked_bar_segments_in_fixed_order():
    svg = S.stacked_bar([("s", (0.5, 0.25, 0.125, 0.125), "n=3")], PROV, "t", "g")
    widths = [float(w) for w in re.findall(r'<rect x="[\d.]+" y="56" width="([\d.]+)" height="18"', svg)]
    assert widths == [198.0, 99.0, 49.5, 49.5]
    assert svg.count("url(#g-h") == 3 + 3          # three patterns used by the legend and by the bar


def test_fixed_decimals():
    assert S.num(1 / 3) == "0.33" and S.num(-0.001) == "0.00" and S.num(2) == "2.00"
    assert S.tick_label(0.25) == "0.25" and S.tick_label(2.0) == "2" and S.tick_label(-0.0) == "0"
    assert S.nice_ticks(0, 1) == [0.0, 0.2, 0.4, 0.6, 0.8, 1.0]


def test_hostile_label_is_escaped():
    svg = S.dot_plot([('<b>x</b>"', [S.Item(0, 1.0)])], PROV, '<i>"t"</i>', "u", "x", legend=[(0, '<b>x</b>"')])
    assert "<b>" not in svg and "<i>" not in svg
    assert "&lt;b&gt;x&lt;/b&gt;&quot;" in svg


def test_long_label_truncated_with_full_text_in_title():
    long = "s" * 80
    svg = S.dot_plot([(long, [S.Item(0, 1.0)])], PROV, "t", "u", "x")
    assert long in svg and ("s" * 29 + "…") in svg


def test_markers_and_hatches_differ_per_strategy():
    shapes = {S.style_of(i)[1] for i in range(5)}
    assert len(shapes) == 5
    assert len({S.style_of(i)[0] for i in range(5)}) == 5
