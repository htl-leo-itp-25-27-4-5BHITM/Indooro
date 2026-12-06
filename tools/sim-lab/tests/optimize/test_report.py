"""Labels in every format, forbidden words, field checks, usable proposal file, byte-identical rerun (spec: Every output is labelled ...)."""
from __future__ import annotations

import csv
import hashlib
import json
import re
import subprocess
import sys
from pathlib import Path

import pytest

from indooro_sim import cli
from indooro_sim.optimize import LABEL, LABEL_EN, NOTE_PREFIX, proposal as PR
from indooro_sim.plan_eval import report as PE

from .conftest import MINI_LAYOUT

SIMLAB_ROOT = Path(__file__).resolve().parents[2]
FORBIDDEN = re.compile(r"\b(empfohlen|recommended|best|preis|price|cost)\b", re.IGNORECASE)


def optimize(out, stub, *extra, budgets=("6",)):
    rc = cli.main(["plan-optimize", "--layout", str(MINI_LAYOUT), "--budget", *budgets, "--suite", "quick", "--max-evals", "4",
                   "--replay-bin", stub, "--out", str(out), *extra])
    assert rc == 0
    return out


@pytest.fixture(scope="module")
def single(tmp_path_factory, stub_bin):
    return optimize(tmp_path_factory.mktemp("single") / "o", stub_bin)


@pytest.fixture(scope="module")
def multi(tmp_path_factory, stub_bin):
    return optimize(tmp_path_factory.mktemp("multi") / "o", stub_bin, budgets=("5", "7"))


def files(out):
    return sorted(p for p in Path(out).iterdir() if p.is_file())


def test_label_in_every_format(single):
    doc = json.loads((single / "plan-proposal.json").read_text())
    assert doc["label"] == LABEL == "Modellvorschlag, keine Messung, keine Kaufentscheidung" and doc["labelEn"] == LABEL_EN
    assert (doc["origin"], doc["advisory"], doc["proposal"]) == ("simulated", True, True)
    assert (single / "plan-proposal.md").read_text().splitlines()[0] == LABEL
    assert LABEL in (single / "proposal-map.svg").read_text()
    rows = list(csv.DictReader((single / "beacons-proposal.csv").read_text().splitlines()))
    assert rows and all(r["notes"].startswith(NOTE_PREFIX) for r in rows)
    assert (single / "search-trace.csv").read_text().splitlines()[0] == f"# {LABEL}"


def test_every_csv_and_the_curve_carry_the_label(multi):
    assert (multi / "budget-curve.csv").read_text().splitlines()[0] == f"# {LABEL}"
    for n in (5, 7):
        rows = list(csv.DictReader((multi / f"beacons-proposal-{n}.csv").read_text().splitlines()))
        assert len(rows) == n and all(r["notes"].startswith(NOTE_PREFIX) for r in rows)
        assert LABEL in (multi / f"proposal-map-{n}.svg").read_text()


def test_no_forbidden_words_in_any_output(single, multi):
    for out in (single, multi):
        for p in files(out):
            hits = FORBIDDEN.findall(p.read_text(encoding="utf-8"))
            assert not hits, f"{p.name}: {hits}"


def test_budget_table_is_listed_but_not_interpreted(multi):
    md = (multi / "plan-proposal.md").read_text(encoding="utf-8")
    assert "## Budget table" in md and "Sorted by beacons, ascending" in md
    assert "decision of the team" in md and "Entscheidung des Teams" in md
    assert not re.search(r"\b(knee|elbow|optimal budget|sweet spot|break-even|diminishing)\b", md, re.IGNORECASE)
    curve = (multi / "budget-curve.csv").read_text(encoding="utf-8")
    assert not re.search(r"\b(knee|elbow|optimal|break-even)\b", curve, re.IGNORECASE)


def test_field_checks_and_limits_are_imported_from_plan_evaluation(single):
    doc = json.loads((single / "plan-proposal.json").read_text())
    assert doc["remainingFieldChecks"] == PE.REMAINING_FIELD_CHECKS and doc["remainingFieldChecks"]
    text = " ".join(doc["remainingFieldChecks"])
    assert "commissioning walk" in text and "Mounting height and shelf material" in text
    assert set(PE.LIMITS) <= set(doc["limits"]) and any("local optimum" in t for t in doc["limits"])
    assert "Entscheidung des Teams" in doc["noPurchaseDecision"]
    md = (single / "plan-proposal.md").read_text()
    assert "## Remaining field checks" in md and "decision of the team" in md


def test_no_verdict_or_recommendation_keys(single):
    def keys(o):
        if isinstance(o, dict):
            for k, v in o.items():
                yield k
                yield from keys(v)
        elif isinstance(o, list):
            for v in o:
                yield from keys(v)
    doc = json.loads((single / "plan-proposal.json").read_text())
    assert not {"passed", "recommended", "evidence", "verdict"} & set(keys(doc))


def test_proposal_csv_is_accepted_by_plan_eval_and_the_planner_header(single, tmp_path):
    csv_path = single / "beacons-proposal.csv"
    assert csv_path.read_text().splitlines()[0] == "minor,x_m,y_m,mount,notes"
    r = subprocess.run([sys.executable, "-m", "indooro_sim.cli", "plan-eval", "--layout", str(MINI_LAYOUT), "--plan", str(csv_path),
                        "--no-replay", "--out", str(tmp_path / "pe")], capture_output=True, text=True, cwd=SIMLAB_ROOT)
    assert r.returncode == 0, r.stderr
    rows = list(csv.DictReader(csv_path.read_text().splitlines()))
    assert [int(r["minor"]) for r in rows] == list(range(1, len(rows) + 1))
    ys = [(float(r["y_m"]), float(r["x_m"])) for r in rows]
    assert ys == sorted(ys)


def test_fixed_minors_come_first_and_numbering_continues():
    pos = [{"minor": 7, "x_m": 1.0, "y_m": 1.0, "mount": "wall", "candidateId": None, "fixed": True},
           {"minor": 8, "x_m": 2.0, "y_m": 1.0, "mount": "wall", "candidateId": 3, "fixed": False}]
    rows = list(csv.DictReader(PR.proposal_csv(pos).splitlines()))
    assert [r["minor"] for r in rows] == ["7", "8"] and all(r["notes"].startswith(NOTE_PREFIX) for r in rows)


def test_byte_identical_rerun(single, tmp_path, stub_bin):
    again = optimize(tmp_path / "again", stub_bin)
    a, b = files(single), files(again)
    assert [p.name for p in a] == [p.name for p in b]
    for x, y in zip(a, b):
        assert hashlib.sha256(x.read_bytes()).digest() == hashlib.sha256(y.read_bytes()).digest(), x.name


def test_json_has_no_wall_clock_time_or_absolute_path(single):
    text = (single / "plan-proposal.json").read_text()
    assert str(single) not in text and "/tmp/" not in text and not re.search(r"\d{4}-\d{2}-\d{2}T\d{2}:", text)


def test_svg_has_hollow_baseline_and_filled_proposal_beacons(single):
    svg = (single / "proposal-map.svg").read_text()
    assert 'fill="none" stroke="#7f8c8d"' in svg and 'fill="#1f4e9c"' in svg
