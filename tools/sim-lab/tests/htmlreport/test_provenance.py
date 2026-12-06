"""Provenance: the one label table, the only figure and table emitters, the self-check (tasks 1.2, 2.1)."""
from __future__ import annotations

import pytest

from indooro_sim.bench.htmlreport import provenance as P
from indooro_sim.bench.htmlreport import svg as S

SHA = "abcdef0123456789" * 4


def prov(origin="simulated", dataset=None):
    return P.make(origin, "smoke", SHA, "label", dataset)


def test_label_text_table():
    assert prov("simulated").label_text == "SIMULATED: model prediction on synthetic recordings, not a measurement of the real system."
    assert P.SIMULATED_DE == "Modellprognose, keine Messung"
    assert prov("external", "fixture-dataset").label_text == "EXTERNAL: public dataset fixture-dataset, not recorded by the team."
    assert prov("measured").label_text == "MEASURED: as declared in the input file; this tool does not verify how the data was recorded."
    assert prov("simulated").short_text == "SIMULATED | corpus abcdef01 | smoke"
    with pytest.raises(ValueError):
        P.make("guessed", "smoke", SHA)


def test_builders_refuse_without_provenance():
    with pytest.raises(P.MissingProvenance):
        P.figure("<svg></svg>", "c", None, "f1")
    with pytest.raises(P.MissingProvenance):
        P.table("c", ["a"], [["1"]], None)
    with pytest.raises(P.MissingProvenance):
        S.stacked_bar([], None, "t", "u")
    with pytest.raises(P.MissingProvenance):
        S.dot_plot([], None, "t", "u", "x")
    with pytest.raises(P.MissingProvenance):
        S.step_curve([], None, "t", "u", "x", 1.0)
    with pytest.raises(P.MissingProvenance):
        S.reliability([], None, "t", "u")


def test_figure_refuses_svg_of_another_origin():
    other = S.dot_plot([("a", [S.Item(0, 1.0)])], prov("external", "d"), "t", "u", "x")
    with pytest.raises(P.MissingProvenance):
        P.figure(other, "caption", prov("simulated"), "f1")


def good_html(p=None):
    p = p or prov()
    svg = S.dot_plot([("a", [S.Item(0, 1.0, 0.5, 1.5)])], p, "title", "u", "metres")
    return "<body>" + P.figure(svg, "caption", p, "f1") + P.table("caption", ["a"], [["1"]], p) + "</body>"


def test_check_passes_on_good_html():
    assert P.check_provenance(good_html(), "simulated") == []


def test_check_finds_removed_data_origin():
    broken = good_html().replace('<table data-origin="simulated">', "<table>", 1)
    problems = P.check_provenance(broken, "simulated")
    assert any("<table> without data-origin" in x for x in problems)
    broken = good_html().replace('<figure id="f1" data-origin="simulated">', '<figure id="f1">')
    assert any("<figure> without data-origin (f1)" in x for x in P.check_provenance(broken, "simulated"))
    broken = good_html().replace(' data-origin="simulated" aria-label', " aria-label")
    assert any("<svg> without data-origin" in x for x in P.check_provenance(broken, "simulated"))


def test_check_finds_svg_without_bottom_text():
    broken = good_html().replace("SIMULATED | corpus", "| corpus")
    assert any("lacks the visible origin text" in x for x in P.check_provenance(broken, "simulated"))


def test_check_finds_foreign_origin():
    problems = P.check_provenance(good_html(), "external")
    assert any("expected 'external'" in x for x in problems)
    html = good_html().replace("</body>", '<p data-origin="external">x</p></body>')
    assert any("foreign data-origin" in x for x in P.check_provenance(html, "simulated"))


def test_label_is_escaped():
    p = P.make("external", "smoke", SHA, "", '<script>alert(1)</script>')
    html = P.table("c", ["h"], [['<img src=x onerror=1>']], p)
    assert "<script>" not in html and "<img" not in html
