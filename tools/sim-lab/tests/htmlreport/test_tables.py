"""Table rules: interval containing zero, escaping, number formatting (task 2.3)."""
from __future__ import annotations

from indooro_sim.bench.htmlreport import provenance as P
from indooro_sim.bench.htmlreport import tables as T

PROV = P.make("simulated", "smoke", "ab" * 32)


def test_no_clear_difference_rule():
    assert T.difference_rule({"value": 0.01, "ci95": [-0.02, 0.04], "n": 3}) == "no clear difference"
    assert T.difference_rule({"value": 0.05, "ci95": [0.01, 0.09], "n": 3}) == "interval excludes zero"
    assert T.difference_rule({"value": -0.05, "ci95": [-0.09, -0.01], "n": 3}) == "interval excludes zero"
    assert T.difference_rule({"value": None, "ci95": [None, None], "n": 0}) == "no clear difference"
    assert T.difference_rule({"value": 0.0, "ci95": [0.0, 0.0], "n": 3}) == "no clear difference"


def test_formatting():
    assert T.share(0.5) == "0.5000" and T.share(None) == "n/a" and T.metres(2.345) == "2.35" and T.metres(None) == "n/a"
    assert T.stat_text({"value": 0.5, "ci95": [0.25, 0.75], "n": 4}) == "0.5000 [0.2500, 0.7500] (n=4)"
    assert T.stat_text({"value": 2.0, "ci95": [1.0, 3.0], "n": 4}, T.metres) == "2.00 [1.00, 3.00] (n=4)"
    assert T.stat_text(None) == "n/a"
    assert T.insufficient(12) == "insufficient data (n=12)"


def test_table_escapes_and_carries_origin():
    html = T.data_table("cap <i>", ["h<1>"], [["<b>x</b>\"", T.insufficient(12)]], PROV, "t1")
    assert 'data-origin="simulated"' in html and 'id="t1"' in html
    assert "<b>" not in html and "&lt;b&gt;x&lt;/b&gt;&quot;" in html and "insufficient data (n=12)" in html
