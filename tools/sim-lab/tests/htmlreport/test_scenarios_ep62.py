"""Full THEN of two EP-62 scenarios that the older tests only asserted in part (SCENARIO-MATRIX rows marked partial).

All inputs are the seeded stub run of the committed fixtures (simulated; no replay binary needed). Nothing here is a measurement.
"""
from __future__ import annotations

import json
import re

from indooro_sim import cli
from indooro_sim.bench import corpus as C
from indooro_sim.bench.htmlreport import epochs as E

from .conftest import FIX, write

RESULT = FIX / "result-simulated.json"


def _html(*args) -> int:
    return cli.main(["benchmark", "html", *[str(a) for a in args]])


def test_cdf_has_one_curve_per_strategy_and_pooled_counts_in_the_table(tmp_path, kept):
    """CDF from kept runs: one CDF curve per strategy, pooled epoch count per strategy in the table below it (CLI, --replay-dir)."""
    corpus, result_path, keep, result = kept
    out = tmp_path / "r.html"
    assert _html("--result", result_path, "--replay-dir", keep, "--corpus", corpus, "--out", out) == 0
    html = out.read_text(encoding="utf-8")
    strategies = [s["id"] for s in result["strategies"]]
    assert strategies == ["trilateration", "weightedCentroid"]

    fig = re.search(r'<figure[^>]*id="f2a-cdf".*?</figure>', html, flags=re.S).group(0)
    svg = re.search(r"<svg.*?</svg>", fig, flags=re.S).group(0)
    curves = re.findall(r'<path d="M[^"]*" fill="none"[^>]*><title>([^<]*)</title></path>', svg)   # step curves carry the strategy as title
    assert sorted(curves) == sorted(strategies)                                    # exactly one curve per strategy, none more
    assert "SIMULATED" in svg                                                       # the figure keeps its origin label

    # the table below the curve: one row per strategy, "with estimate" equals the pooled epoch count of the kept files
    data, warnings = E.collect(result, keep, C.load_manifest(corpus))
    assert warnings == []
    table = re.search(r'<table id="t-cdf".*?</table>', html, flags=re.S).group(0)
    assert html.index('id="f2a-cdf"') < html.index('id="t-cdf"')
    rows = {m.group(1): [int(x) for x in (m.group(2), m.group(3), m.group(4))]
            for m in re.finditer(r"<tr><td>(\w+)</td><td>(\d+)</td><td>(\d+)</td><td>(\d+)</td>", table)}
    assert set(rows) == set(strategies)
    for sid in strategies:
        total, pooled, failed = rows[sid]
        assert pooled == len(data.errors[sid]) > 0 and total == data.total[sid] and failed == data.failed[sid]
        assert total == pooled + failed


def test_interval_containing_zero_row_says_no_clear_difference_and_marker_is_hollow(tmp_path):
    """Interval contains zero: difference 0.01 with [-0.02, 0.04] -> row text and a hollow (white-filled) marker; others stay filled."""
    doc = json.loads(RESULT.read_text(encoding="utf-8"))
    comp = doc["comparisons"][0]
    for m in ("aisleCorrect", "wrongAisle"):
        comp["metrics"][m] = {"value": 0.01, "ci95": [-0.02, 0.04], "n": 3}
    other = doc["comparisons"][1]
    for m in ("aisleCorrect", "wrongAisle"):                                         # control: an interval that excludes zero
        other["metrics"][m] = {"value": 0.05, "ci95": [0.01, 0.09], "n": 3}
    out = tmp_path / "r.html"
    assert _html("--result", write(tmp_path / "x.json", doc), "--out", out) == 0
    html = out.read_text(encoding="utf-8")

    table = re.search(r'<table id="t-differences".*?</table>', html, flags=re.S).group(0)
    zero_rows = [r for r in re.findall(r"<tr>.*?</tr>", table, flags=re.S) if "0.0100 [-0.0200, 0.0400] (n=3)" in r]
    assert zero_rows and all("no clear difference" in r and "interval excludes zero" not in r for r in zero_rows)
    ok_rows = [r for r in re.findall(r"<tr>.*?</tr>", table, flags=re.S) if "0.0500 [0.0100, 0.0900] (n=3)" in r]
    assert ok_rows and all("interval excludes zero" in r for r in ok_rows)

    fig = re.search(r'<figure[^>]*id="f4a-differences-shares".*?</figure>', html, flags=re.S).group(0)
    markers = re.findall(r"<(?:circle|rect|polygon)\b[^>]*stroke-width=\"1.5\"[^>]*/>", fig)    # every svg.marker() with fill and stroke
    hollow = [m for m in markers if 'fill="#ffffff" stroke="' in m]
    expected = sum(1 for c in doc["comparisons"] for k in ("aisleCorrect", "wrongAisle")
                   if c["metrics"][k]["ci95"][0] <= 0.0 <= c["metrics"][k]["ci95"][1])
    assert expected >= 2 and len(hollow) == expected                                  # exactly the zero-containing intervals are hollow
    assert len(markers) - len(hollow) > 0                                             # the interval that excludes zero stays filled
