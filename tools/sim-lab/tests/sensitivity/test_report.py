"""Report and CSV (task 4.2): banner, labels, evidence classes, ranking with ranges, no advice words."""
from __future__ import annotations

import csv
import io
import json
import re

from indooro_sim import cli
from indooro_sim.sensitivity import LABEL, LOCAL_RESPONSE, SINGLE_LAYOUT, report as RP

from .conftest import run_cli, tiny_doc, write_study


def _report(tiny_run):
    _, out, result = tiny_run
    return RP.render(result), result, out


def test_banner_label_and_local_response_come_first(tiny_run):
    text, _, _ = _report(tiny_run)
    head = "\n".join(text.splitlines()[:8])
    assert LABEL in head and LOCAL_RESPONSE in head


def test_single_layout_sentence(tiny_run):
    text, result, _ = _report(tiny_run)
    assert result["layoutCount"] == 1 and SINGLE_LAYOUT in text
    assert "sensitivity study only" in text and "several layouts" in text


def test_two_layouts_have_no_single_layout_sentence(tmp_path, stub_bin):
    doc = tiny_doc(base={"layouts": ["builtin:demo-supermarket", "builtin:testroom"], "scenarios": ["standing"], "world": "nominal"},
                   seeds=[2001])
    study = write_study(tmp_path, doc)
    assert run_cli("sensitivity", "run", study, "--replay-bin", stub_bin, "--out", tmp_path / "o", "--work", tmp_path / "w", "--resamples", 50) == 0
    result = json.loads((tmp_path / "o" / "result.json").read_text())
    assert SINGLE_LAYOUT not in RP.render(result)


def test_evidence_class_of_every_varied_parameter(tiny_run):
    text, result, _ = _report(tiny_run)
    from indooro_sim import params
    assert params.PARAMS["sigma_fast_db"].source_class in text
    assert "`sigma_fast_db`" in text and result["factors"][0]["evidenceClass"] == params.PARAMS["sigma_fast_db"].source_class


def test_ranking_prints_the_range_next_to_the_effect(tiny_run):
    text, _, _ = _report(tiny_run)
    assert "## Ranking of factors by range effect" in text
    assert "2 to 5 dB" in text and "depends on the swept range" in text


def test_four_aisle_shares_appear_together(tiny_run):
    text, _, _ = _report(tiny_run)
    for line in text.splitlines():
        if line.startswith("| level"):
            for col in ("aisle correct", "wrong aisle", "undecided", "failed"):
                assert col in line


def test_no_advice_words_outside_the_exclusion_sentence(tiny_run):
    text, _, _ = _report(tiny_run)
    stripped = text.replace(RP.EXCLUSION, "")
    for word in ("recommend", "verdict"):
        assert word not in stripped.lower()
    assert RP.EXCLUSION in text


def test_report_text_mentions_no_target_or_pass_fail(tiny_run):
    text, _, _ = _report(tiny_run)
    assert not re.search(r"\b(pass(es|ed)?|fail(s|ed)? the)\b target", text.lower())


def test_csv_first_line_is_the_label_and_rows_have_the_key_columns(tiny_run):
    _, out, result = tiny_run
    lines = (out / "levels.csv").read_text(encoding="utf-8").splitlines()
    assert lines[0].startswith("# ") and LABEL in lines[0]
    rows = list(csv.DictReader(io.StringIO("\n".join(lines[1:]))))
    assert rows and all(set(("factor", "level", "variant", "strategy")) <= set(r) for r in rows)
    assert len(rows) == 3 * 2                                         # 3 levels x 2 strategies
    assert {r["strategy"] for r in rows} == {"trilateration", "weightedCentroid"}


def test_report_command_writes_markdown(tiny_run, tmp_path, capsys):
    _, out, _ = tiny_run
    target = tmp_path / "report.md"
    assert cli.main(["sensitivity", "report", str(out), "--out", str(target)]) == 0
    assert target.read_text(encoding="utf-8").startswith("# Sensitivity study: tiny")
    assert cli.main(["sensitivity", "report", str(out)]) == 0 and (out / "report.md").is_file()


def test_report_refuses_a_foreign_result(tmp_path, capsys):
    (tmp_path / "result.json").write_text(json.dumps({"schema": "indooro-benchmark-result/1", "origin": "simulated"}))
    assert cli.main(["sensitivity", "report", str(tmp_path)]) == 2
    (tmp_path / "result.json").write_text(json.dumps({"schema": "indooro-sensitivity-result/1", "origin": "external"}))
    assert cli.main(["sensitivity", "report", str(tmp_path)]) == 2
    assert "origins" in capsys.readouterr().err


def test_no_replay_report_says_radio_only(tmp_path):
    study = write_study(tmp_path, tiny_doc())
    assert run_cli("sensitivity", "run", study, "--no-replay", "--out", tmp_path / "o", "--work", tmp_path / "w", "--resamples", 50) == 0
    text = RP.render(json.loads((tmp_path / "o" / "result.json").read_text()))
    assert "no estimator was run" in text and LABEL in text
    assert (tmp_path / "o" / "levels.csv").read_text().splitlines()[0].startswith("# ")


def test_grid_report_and_csv(tmp_path, stub_bin):
    doc = tiny_doc(seeds=[2001], factors=[{"id": "beaconSpacingM", "levels": [6, 8, 12], "baseLevel": 8},
                                          {"id": "txPowerShiftDb", "levels": [-6, 0, 6], "baseLevel": 0}],
                   design={"kind": "grid", "factors": ["beaconSpacingM", "txPowerShiftDb"]}, strategies=["trilateration"])
    study = write_study(tmp_path, doc)
    assert run_cli("sensitivity", "run", study, "--replay-bin", stub_bin, "--out", tmp_path / "o", "--work", tmp_path / "w",
                   "--resamples", 50, "--jobs", "2") == 0
    result = json.loads((tmp_path / "o" / "result.json").read_text())
    assert len(result["grid"]) == 9
    text = RP.render(result)
    assert "## Pair grid `beaconSpacingM` x `txPowerShiftDb`" in text
    assert "beacons per 100 m2" in text
    assert (tmp_path / "o" / "grid.csv").read_text().splitlines()[0].startswith("# ")
