"""Report (design D10): banner, worst-family headline, four aisle shares together, golden file on the stub result."""
from __future__ import annotations

import copy
import json
import os

from indooro_sim.bench import BENCH_ROOT, report as RP

from .conftest import run_cli

SAMPLE = BENCH_ROOT / "schema" / "samples" / "valid" / "stub-run.json"
GOLDEN = BENCH_ROOT.parent / "tests" / "bench" / "golden" / "stub-report.md"


def sample():
    return json.loads(SAMPLE.read_text(encoding="utf-8"))


def test_golden_report_of_the_stub_result():
    text = RP.render(sample())
    if os.environ.get("UPDATE_GOLDEN"):
        GOLDEN.write_text(text, encoding="utf-8")
    assert text == GOLDEN.read_text(encoding="utf-8")


def test_banner_starts_with_the_label_and_the_audit_status():
    lines = RP.render(sample()).splitlines()
    head = "\n".join(lines[:8])
    assert "SIMULATED" in lines[2] and "audit 6/6 checks passed" in head and "No external real-data cross-check attached" in head


def test_every_table_row_shows_the_number_of_seeds():
    text = RP.render(sample())
    section = text.split("## Headline")[1].split("## Per scenario")[0]
    rows = [l for l in section.splitlines() if l.startswith("| trilateration") or l.startswith("| weightedCentroid")]
    assert rows and all(l.split("|")[2].strip().isdigit() for l in rows)
    scen = text.split("## Per scenario: trilateration")[1].split("##")[0]
    assert all(l.split("|")[3].strip().isdigit() for l in scen.splitlines() if l.startswith("| straight"))


def test_headline_is_the_worse_family_and_labelled():
    doc = sample()
    matched = next(a for a in doc["aggregates"] if a["strategy"] == "trilateration" and a["family"] == "matched")
    matched["metrics"]["wrongAisle"]["value"] = 0.01
    worse = copy.deepcopy(matched)
    worse["family"] = "mismatched"
    worse["metrics"]["wrongAisle"]["value"] = 0.30
    doc["aggregates"].append(worse)
    text = RP.render(doc)
    assert "worst family" in text.lower()
    row = next(l for l in text.splitlines() if l.startswith("| trilateration | "))
    assert "0.300" in row and "(mismatched)" in row


def test_aisle_shares_are_shown_together_and_calibration_counts_appear():
    text = RP.render(sample())
    assert "aisle c / w / u / f" in text and "ECE (n)" in text and "spread coverage (n)" in text
    row = next(l for l in text.splitlines() if l.startswith("| straight |"))
    assert row.count(" / ") == 3


def test_exploratory_cells_are_listed():
    text = RP.render(sample())
    assert "## Exploratory cells" in text and "| demo-supermarket | straight | nominal | trilateration | 2 |" in text


def test_paired_differences_section():
    text = RP.render(sample())
    assert "## Paired strategy differences" in text and "| trilateration | weightedCentroid |" in text


def test_report_command_writes_the_file(tmp_path):
    assert run_cli("benchmark", "report", "--result", SAMPLE, "--out", tmp_path / "r.md") == 0
    assert (tmp_path / "r.md").read_text().startswith("# Positioning benchmark report")


def test_mixed_origins_exit_2(tmp_path, capsys):
    ext = sample()
    ext["origin"] = "external"
    ext["label"] = "EXTERNAL: public dataset"
    p = tmp_path / "ext.json"
    p.write_text(json.dumps(ext))
    assert run_cli("benchmark", "report", "--result", SAMPLE, "--result", p, "--out", tmp_path / "r.md") == 2
    assert "origins must not be merged" in capsys.readouterr().err
    assert not (tmp_path / "r.md").exists()


def test_external_cross_check_present_removes_the_missing_banner():
    doc = sample()
    for c in doc["audit"]["checks"]:
        if c["id"] == "external-cross-check":
            c["status"] = "present"
            c["details"] = {"suite": "external-dataset"}
    assert "No external real-data cross-check attached" not in RP.render(doc)


# --- EP-83: per-archetype table and "worst archetype" headline (store-families suite) ---

def test_report_has_one_row_group_per_archetype_with_worst_store(family_run):
    text = RP.render(family_run[2])
    sec = text.split("## Per archetype")[1].split("\n## ")[0]
    rows = [l for l in sec.splitlines() if l.startswith("| trilateration |")]
    conv = next(l for l in rows if "| convenience |" in l)
    disc = next(l for l in rows if "| discounter |" in l)
    cells = [c.strip() for c in conv.split("|")]
    assert cells[3] == "2" and cells[4] == "3"                       # stores, seeds per cell
    assert "worst store" in sec.lower() and ("fam-convenience-s1" in conv or "fam-convenience-s2" in conv)
    assert "exploratory" in disc and "exploratory" not in conv
    assert conv.count(" / ") >= 3                                    # four aisle shares together


def test_report_names_the_worst_archetype_next_to_the_worst_family(family_run):
    doc = copy.deepcopy(family_run[2])
    for a in doc["aggregates"]:
        if a["strategy"] == "trilateration" and a.get("archetype") == "convenience":
            a["metrics"]["wrongAisle"]["value"] = 0.01
        if a["strategy"] == "trilateration" and a.get("archetype") == "discounter":
            a["metrics"]["wrongAisle"]["value"] = 0.42
    text = RP.render(doc)
    assert "worst family" in text.lower() and "worst archetype" in text.lower()
    sec = text.split("worst archetype", 1)[1].split("\n## ")[0]
    row = next(l for l in sec.splitlines() if l.startswith("| trilateration | "))
    assert "0.420" in row and "(discounter" in row


def test_reports_of_other_suites_have_no_archetype_section():
    assert "Per archetype" not in RP.render(sample())
