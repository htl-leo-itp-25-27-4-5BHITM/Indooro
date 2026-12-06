"""Spec scenarios of `benchmark-html-report` against `build_report` (task 4.1)."""
from __future__ import annotations

import re

import pytest

from indooro_sim.bench import corpus as C
from indooro_sim.bench.htmlreport import page, provenance as P
from indooro_sim.bench.htmlreport.load import InputError
from indooro_sim.bench.htmlreport.page import build_report

from .conftest import HOSTILE, audit_failed, bad_schema, hostile, mixed, with_suite


@pytest.fixture(scope="module")
def plain():
    from .conftest import read
    return build_report(read("result-simulated.json"))


@pytest.fixture(scope="module")
def full(kept):
    return build_report(kept[3], replay_dir=kept[2], corpus=kept[0])


def count(html, tag):
    return len(re.findall(rf"<{tag}[ >]", html))


def test_deterministic(sim, kept):
    assert build_report(sim) == build_report(sim)
    assert build_report(kept[3], kept[2], corpus=kept[0]) == build_report(kept[3], kept[2], corpus=kept[0])


def test_self_contained(plain, full):
    for html in (plain, full):
        assert "<script" not in html and "http://" not in html and "https://" not in html and "<img" not in html
        assert html.startswith("<!doctype html>") and "Content-Security-Policy" in html


def test_every_element_has_origin_and_label(plain, full):
    for html in (plain, full):
        assert P.check_provenance(html, "simulated") == []
        assert html.count("data-origin=") > count(html, "figure") + count(html, "table")
        svgs = re.findall(r"<svg .*?</svg>", html, flags=re.S)
        assert svgs and all("SIMULATED | corpus " in s and "| smoke" in s for s in svgs)


def test_at_least_one_table_per_figure_directly_after(plain, full):
    for html in (plain, full):
        figures = re.findall(r"</figure>\s*<details open>\s*<summary>[^<]*</summary>\s*<table", html)
        assert count(html, "table") >= count(html, "figure") and len(figures) == count(html, "figure")


def test_banner(plain):
    assert "SIMULATED: model prediction on synthetic recordings, not a measurement of the real system." in plain
    assert "Modellprognose, keine Messung" in plain
    assert "smoke suite: not a score" in plain and "audit 6/6 checks passed" in plain
    assert "It contains no pass or fail verdict" in plain
    assert "PASS" not in plain and "REGRESSION" not in plain
    assert "indooro-replay" in plain and "corpus" in plain.lower()


def test_four_shares_together_in_every_row(plain, sim):
    table = re.search(r'<table id="t-headline".*?</table>', plain, flags=re.S).group(0)
    rows = re.findall(r"<tr><td>.*?</tr>", table, flags=re.S)
    assert len(rows) == 2 * len({c["family"] for c in sim["cells"]})          # strategies x families present
    for r in rows:
        cells = re.findall(r"<td>(.*?)</td>", r)
        assert len(cells) == 7 and cells[2] == "3"             # strategy, family, seeds, four shares
        assert all(re.match(r"[\d.]+ \[[\d.]+, [\d.]+\] \(n=3\)", c) for c in cells[3:])
    stacked = re.search(r'<figure id="f1-shares".*?</figure>', plain, flags=re.S).group(0)
    for name in ("aisleCorrect", "wrongAisle", "aisleUndecided", "aisleFailed"):
        assert name in stacked


def test_failed_audit_stays_visible(sim):
    html = build_report(audit_failed(sim))
    assert "AUDIT FAILED" in html and "held-out" in html.split("AUDIT FAILED")[1][:60]


def test_smoke_tuning_scoring_wording(sim):
    assert "smoke suite: not a score" in build_report(sim)
    assert "tuning suite" in build_report(with_suite(sim, "tuning")) and "smoke suite: not a score" not in build_report(with_suite(sim, "tuning"))
    scoring = build_report(with_suite(sim, "scoring"))
    assert "scoring suite" in scoring and "not a score" not in scoring.split('<section id="sec-headline"')[0]


def test_no_replay_dir_shows_markers_and_notice(plain):
    assert "--keep-replay" in plain
    for p in ("P50", "P75", "P90", "P95"):
        assert p in plain
    assert 'id="f2b-markers"' in plain and 'id="f2a-cdf"' not in plain and 'id="f3-zones' not in plain


def test_cdf_from_kept_runs(full, kept):
    assert 'id="f2a-cdf"' in full and 'id="f2b-markers"' not in full
    table = re.search(r'<table id="t-cdf".*?</table>', full, flags=re.S).group(0)
    assert re.search(r"<td>trilateration</td><td>\d+</td><td>\d+</td><td>\d+</td>", table)
    assert "not in this curve" in full
    assert full.count("<path ") > 0 and 'id="f3-zones-demo-supermarket"' in full


def test_zone_with_little_data_is_marked(full):
    assert re.search(r"insufficient data \(n=\d+\)", full)


def test_inconsistent_replay_files_exit(kept):
    import copy
    result = copy.deepcopy(kept[3])
    run = result["cells"][0]["runs"][0]
    run["metrics"]["p90"] = (run["metrics"]["p90"] or 0.0) + 1.0
    with pytest.raises(InputError, match=re.escape("smoke__demo-supermarket__")):
        build_report(result, kept[2], corpus=kept[0])


def test_calibration_figure_and_hollow_bins(plain):
    assert 'id="f5-calibration"' in plain and "fewer than 30 epochs" in plain


def test_calibration_notice_when_absent(sim):
    for c in sim["cells"]:
        for r in c["runs"]:
            r["metrics"].pop("calibration", None)
    html = build_report(sim)
    assert 'id="f5-calibration"' not in html and "reported an aisle probability" in html


def test_differences_rule_in_table(plain, sim):
    table = re.search(r'<table id="t-differences".*?</table>', plain, flags=re.S).group(0)
    assert "no clear difference" in table or "interval excludes zero" in table
    zero_row = re.search(r"<tr>(?:(?!</tr>).)*no clear difference.*?</tr>", table, flags=re.S)
    assert zero_row is not None


def test_exploratory_cells_listed(plain):
    section = plain.split('id="exploratory"')[1].split("</section>")[0]
    assert "demo-supermarket" in section and "straight" in section


def test_external_result_has_no_simulated(ext):
    html = build_report(ext)
    assert "EXTERNAL: public dataset fixture-dataset, not recorded by the team." in html
    assert "SIMULATED" not in html and "simulated" not in html.lower().replace("simulator", "")
    assert P.check_provenance(html, "external") == []
    assert "smoke suite" not in html


def test_measured_result_label(sim):
    sim["origin"] = "measured"
    sim["label"] = "MEASURED by the field team, declared"
    for check in sim["audit"]["checks"]:
        if check["id"] == "labels":
            check["details"] = {"origin": "measured", "label": sim["label"]}
    html = build_report(sim)
    assert "MEASURED: as declared in the input file" in html and "SIMULATED" not in html


def test_mixed_origins_and_unknown_schema(sim):
    with pytest.raises(InputError, match="mixed origins"):
        build_report(mixed(sim))
    with pytest.raises(InputError, match="indooro-benchmark-result/2"):
        build_report(bad_schema(sim))


def test_hostile_strategy_id_only_escaped(sim):
    html = build_report(hostile(sim))
    assert "<b>x" not in html and "&lt;b&gt;x&lt;/b&gt;&quot;" in html and "</b>" not in html


def test_hostile_title_escaped(sim):
    html = build_report(sim, title='<script>alert("x")</script>')
    assert "<script" not in html and "&lt;script&gt;" in html


def test_label_differs_from_table_text_warns(sim):
    sim["warnings"] = []
    html = build_report(sim)
    assert "Label in the result" not in html          # identical text: printed once
    doc = {**sim, "origin": "external", "label": "something else", "corpus": {**sim["corpus"], "version": "external-static/d/h1"}}
    html = build_report(doc)
    assert "Label in the result" in html and "does not name its origin" in html


def test_run_identity_with_and_without_run_json(sim):
    assert "not provided" in build_report(sim)
    html = build_report(sim, run_json={"schema": "indooro-benchmark-run/1", "wallSeconds": 12.5, "recordings": 6, "jobs": 2,
                                      "generateSeconds": 3.0, "replaySeconds": 4.0})
    assert "12.5" in html and "not positioning results" in html


def test_self_check_failure_raises(sim, monkeypatch):
    monkeypatch.setattr(page.P, "check_provenance", lambda *a, **k: ["x"])
    with pytest.raises(page.SelfCheckError):
        build_report(sim)


def test_size_of_sample_below_300kb(plain, full):
    assert len(plain.encode()) < 300_000 and len(full.encode()) < 300_000


def test_committed_sample_is_current():
    from pathlib import Path
    from .conftest import FIX, read
    sample = Path(__file__).resolve().parents[2] / "docs" / "samples" / "benchmark-report-fixture.html"
    assert sample.read_text(encoding="utf-8") == build_report(read("result-simulated.json")), (
        "regenerate: simlab benchmark html --result tools/sim-lab/tests/htmlreport/fixtures/result-simulated.json "
        "--out tools/sim-lab/docs/samples/benchmark-report-fixture.html")


def test_every_svg_is_well_formed_xml(plain, full):
    import xml.etree.ElementTree as ET
    for html in (plain, full):
        svgs = re.findall(r"<svg .*?</svg>", html, flags=re.S)
        assert len(svgs) >= 5
        for s in svgs:
            ET.fromstring(s)
