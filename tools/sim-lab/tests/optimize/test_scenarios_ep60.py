"""Full THEN of four EP-60 scenarios that the older tests only asserted in part (SCENARIO-MATRIX rows marked partial).

Seeded, small and simulated: the mini layout, the stub replay binary, the quick suite. Where a scenario fixes the numbers in its GIVEN,
the held-out result of the stub run is overwritten with exactly those numbers (the report and the flags are then computed from them
by the real pipeline and the real report writer). Nothing here is a measurement.
"""
from __future__ import annotations

import json
import re
from pathlib import Path

import pytest

from indooro_sim import cli
from indooro_sim.optimize import heldout as H, pipeline as PL
from indooro_sim.optimize.candidates import planner_baseline

from .conftest import DEMO_LAYOUT, MINI_LAYOUT

REAL_EVALUATE = H.evaluate
INTERPRETATION = re.compile(r"\b(knee|elbow|optimal|best|recommend\w*|empfohlen|sweet spot|break-even|diminishing|plateau|saturat\w*|"
                            r"worth|sufficient|enough|good enough|ideal)\b", re.IGNORECASE)


def run(tmp_path, *args, stub=None, layout=MINI_LAYOUT, out="o"):
    argv = ["plan-optimize", "--layout", str(layout), "--out", str(tmp_path / out)]
    argv += ["--replay-bin", stub] if stub else ["--no-replay"]
    assert cli.main(argv + [str(a) for a in args]) == 0
    d = tmp_path / out
    return d, json.loads((d / "plan-proposal.json").read_text(encoding="utf-8")), (d / "plan-proposal.md").read_text(encoding="utf-8")


def override_differences(monkeypatch, gain, ci):
    """Held-out paired differences of the proposal to every reference are set to `gain` with interval `ci` (mean and per strategy)."""
    def fake(*a, **kw):
        out = REAL_EVALUATE(*a, **kw)
        for table in out["tables"].values():
            for d in table["differences"]:
                d["gain"], d["ci95"], d["note"] = gain, list(ci), H.difference_note(ci)
        return out
    monkeypatch.setattr(H, "evaluate", fake)


def override_headline_by_budget(monkeypatch, value_of):
    """Held-out headline of every plan = value_of(budget): values that rise with the budget (budget n is read from the bootstrap key)."""
    def fake(*a, **kw):
        out = REAL_EVALUATE(*a, **kw)
        n = int(re.search(r"optimize\|b(\d+)", a[10] if len(a) > 10 else kw["key"]).group(1))
        v = value_of(n)
        for table in out["tables"].values():
            for p in table["plans"].values():
                p["aisleCorrect"], p["ci95"], p["worstWorld"] = v, [round(v - 0.02, 6), round(v + 0.02, 6)], "nominal"
        return out
    monkeypatch.setattr(H, "evaluate", fake)


def test_default_baseline_is_the_planner_and_its_count_is_reported_next_to_the_budget(tmp_path):
    """Default baseline from the planner: demo layout, no --baseline-plan -> planner result with rule defaults; the report shows its count with the budget."""
    out, doc, md = run(tmp_path, "--budget", 20, layout=DEMO_LAYOUT)
    plan, info = planner_baseline(DEMO_LAYOUT)                                       # the planner called directly with its defaults
    count = len(plan.beacons)
    assert count > 20                                                                # a result of the planner, not the budget
    assert doc["baseline"]["source"] == "planner" and doc["baseline"]["beaconCount"] == count == info["beaconCount"]
    assert doc["budgets"][0]["n"] == 20 and doc["budgets"][0]["baselineBeaconCount"] == count
    assert f"- baseline plan: {count} beacons (planner)" in md and "## Budget 20" in md
    assert md.index("- baseline plan:") < md.index("## Budget 20")
    assert "SIMULATED" in md and md.splitlines()[0] == "Modellvorschlag, keine Messung, keine Kaufentscheidung"


def test_default_baseline_count_stands_beside_every_budget_in_the_table(tmp_path):
    """Several budgets: the table row of the baseline names the budget and the planner's beacon count in the same row."""
    out, doc, md = run(tmp_path, "--budget", 5, 7)
    count = doc["baseline"]["beaconCount"]
    assert doc["baseline"]["source"] == "planner" and count not in (5, 7)
    for n in (5, 7):
        row = next(r for r in md.splitlines() if r.startswith(f"| {n} | baseline |"))
        assert row.split("|")[3].strip() == str(count)
        csv_row = next(r for r in (out / "budget-curve.csv").read_text(encoding="utf-8").splitlines() if r.startswith(f"{n},baseline,"))
        assert csv_row.split(",")[2] == str(count)


def test_design_gain_does_not_carry_over_is_flagged_and_stated_beside_both_figures(tmp_path, stub_bin, monkeypatch):
    """Gain on design runs does not carry over: design gain 4.0 pp, held-out gain 1.0 pp, overfitFraction 0.5."""
    override_differences(monkeypatch, 0.01, [-0.02, 0.04])
    out, doc, md = run(tmp_path, "--budget", 6, "--suite", "quick", "--max-evals", 3, stub=stub_bin)
    b = doc["budgets"][0]
    assert b["heldOut"]["overfitFraction"] == 0.5
    assert round(b["heldOut"]["designGainToUniformGrid"] * 100, 1) == 4.0           # GIVEN 4.0 pp on the design runs (stub run, seeded)
    assert b["heldOut"]["differences"]["uniform-grid"]["meanOverStrategies"]["gain"] == 0.01     # GIVEN 1.0 pp held out
    assert b["flags"]["overfitSuspected"] is True
    line = next(l for l in md.splitlines() if l.startswith("- uniform-grid:"))
    assert "design gain +4.0 pp" in line and "held-out gain +1.0 pp" in line         # both figures on one line ...
    assert "overfitSuspected: the held-out gain is below 0.5 times the positive design gain" in line     # ... with the statement
    assert "- overfitSuspected: the gain on the design runs does not carry over to the held-out runs" in md
    assert "SIMULATED" in md and "not a measurement" in md


def test_gain_that_carries_over_sets_no_overfit_flag(tmp_path, stub_bin, monkeypatch):
    """Control of the scenario above: held-out gain 3.0 pp (not below 0.5 x 4.0 pp) -> flag false and no overfit sentence."""
    override_differences(monkeypatch, 0.03, [0.01, 0.05])
    out, doc, md = run(tmp_path, "--budget", 6, "--suite", "quick", "--max-evals", 3, stub=stub_bin)
    assert doc["budgets"][0]["flags"]["overfitSuspected"] is False
    assert "overfitSuspected:" not in md.replace("- overfitSuspected: ", "") and "does not carry over" not in md


def test_interval_containing_zero_sets_flag_and_states_not_distinguishable_from_uniform_grid(tmp_path, stub_bin, monkeypatch):
    """Not distinguishable from the even grid: held-out paired difference to the uniform grid with an interval that contains 0."""
    override_differences(monkeypatch, 0.01, [-0.02, 0.04])
    out, doc, md = run(tmp_path, "--budget", 6, "--suite", "quick", "--max-evals", 3, stub=stub_bin)
    b = doc["budgets"][0]
    d = b["heldOut"]["differences"]["uniform-grid"]["meanOverStrategies"]
    assert d["ci95"][0] <= 0 <= d["ci95"][1] and d["note"] == "not distinguishable"
    assert b["flags"]["notDistinguishableFromUniformGrid"] is True
    assert ("- The proposal is not distinguishable from a uniform grid with the same number of beacons on the held-out runs." in md.splitlines())
    assert any(l.startswith("- uniform-grid:") and "(not distinguishable)" in l for l in md.splitlines())
    assert "SIMULATED" in md


def test_interval_excluding_zero_does_not_say_not_distinguishable(tmp_path, stub_bin, monkeypatch):
    """Control: interval above zero -> flag false, no such sentence, the line says 'above reference'."""
    override_differences(monkeypatch, 0.03, [0.01, 0.05])
    out, doc, md = run(tmp_path, "--budget", 6, "--suite", "quick", "--max-evals", 3, stub=stub_bin)
    assert doc["budgets"][0]["flags"]["notDistinguishableFromUniformGrid"] is False
    assert "not distinguishable from a uniform grid" not in md
    assert any(l.startswith("- uniform-grid:") and "(above reference)" in l for l in md.splitlines())


def test_budget_table_with_values_rising_with_the_budget_lists_values_and_sort_key_without_interpretation(tmp_path, stub_bin, monkeypatch):
    """Monotonic table is not interpreted: held-out headline values rise with the budget (0.30, 0.40, 0.50); no knee, no optimal budget."""
    override_headline_by_budget(monkeypatch, {5: 0.30, 6: 0.40, 7: 0.50}.__getitem__)
    out, doc, md = run(tmp_path, "--budget", 5, 6, 7, "--suite", "quick", "--max-evals", 3, stub=stub_bin)
    heads = [b["heldOut"]["plans"]["proposal"]["meanOverStrategies"]["aisleCorrect"] for b in doc["budgets"]]
    assert heads == [0.30, 0.40, 0.50]                                               # GIVEN: values rise with the budget
    table = md.split("## Budget table")[1].split("\n## ")[0]
    assert "Sorted by beacons, ascending." in table                                  # the sort key is listed
    rows = [l for l in table.splitlines() if re.match(r"\| \d+ \| proposal \|", l)]
    assert [r.split("|")[1].strip() for r in rows] == ["5", "6", "7"]
    assert [re.search(r"(\d+\.\d) % \[", r).group(1) for r in rows] == ["30.0", "40.0", "50.0"]          # the values are listed
    assert "No budget is singled out; the number of beacons to buy is a decision of the team." in md
    curve = (out / "budget-curve.csv").read_text(encoding="utf-8")
    assert "sorted by beacons, ascending" in curve.splitlines()[1]
    assert [l.split(",")[6] for l in curve.splitlines() if re.match(r"\d,proposal,", l)] == ["0.3000", "0.4000", "0.5000"]
    for name, text in (("plan-proposal.md", md), ("budget-curve.csv", curve), ("plan-proposal.json", json.dumps(doc))):
        hits = INTERPRETATION.findall(text)
        assert not hits, f"{name}: {hits}"
    assert "SIMULATED" in md
