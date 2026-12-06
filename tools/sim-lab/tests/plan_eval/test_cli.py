"""`simlab plan-eval` end to end with the stub replay binary (spec: Modes and failures are explicit; Report files ...)."""
from __future__ import annotations

import hashlib
import json
import os
import re
import subprocess
import sys
from pathlib import Path

import pytest

from indooro_sim import cli
from indooro_sim.plan_eval import cli as PC, report as RP

from .conftest import DATA, MINI_LAYOUT, PLAN_A, PLAN_B

SIMLAB_ROOT = Path(__file__).resolve().parents[2]


def run(*args, env=None):
    """The command as a subprocess: exit code, stdout, stderr."""
    e = dict(os.environ, **(env or {}))
    e.pop("INDOORO_REPLAY_BIN", None) if "INDOORO_REPLAY_BIN" not in (env or {}) else None
    r = subprocess.run([sys.executable, "-m", "indooro_sim.cli", "plan-eval", *map(str, args)], capture_output=True, text=True, env=e,
                       cwd=SIMLAB_ROOT, timeout=600)
    return r.returncode, r.stdout, r.stderr


def read(out, name):
    return (Path(out) / name).read_text(encoding="utf-8")


@pytest.fixture(scope="module")
def full(tmp_path_factory, stub_bin):
    out = tmp_path_factory.mktemp("full") / "o"
    rc = cli.main(["plan-eval", "--layout", str(MINI_LAYOUT), "--plan", str(PLAN_A), "--plan", str(PLAN_B), "--suite", "quick",
                   "--replay-bin", stub_bin, "--out", str(out), "--jobs", "2"])
    assert rc == 0
    return out


# ---- coverage-only mode

def test_no_replay_mode_needs_no_binary(tmp_path):
    rc, out, err = run("--layout", MINI_LAYOUT, "--plan", PLAN_A, "--no-replay", "--out", tmp_path / "o")
    assert rc == 0, err
    doc = json.loads(read(tmp_path / "o", "plan-report.json"))
    assert doc["mode"] == "coverage-only" and doc["coverageOnlyNote"] == "coverage only; no estimator run"
    assert doc["results"] == [] and doc["hotspots"] == [] and doc["robustness"] == [] and doc["strategies"] == []
    assert "coverage only; no estimator run" in read(tmp_path / "o", "plan-report.md")
    assert doc["coverage"]["perPlan"][0]["ruleCoverage"] > 0 and doc["evidence"]["summary"]["perPlan"]["mini-plan-a"]["aisleCorrectWorstWorld"] is None


def test_two_beacons_are_coverage_only_with_a_warning(tmp_path):
    p = tmp_path / "two.csv"
    p.write_text("minor,x_m,y_m,mount,notes\n1,3,3,,\n2,9,3,,\n")
    rc, out, err = run("--layout", MINI_LAYOUT, "--plan", p, "--plan", PLAN_A, "--suite", "quick", "--replay-bin", DATA.parent.parent / "bench" / "stub_replay.py",
                       "--out", tmp_path / "o", "--jobs", "2")
    assert rc == 0, err
    doc = json.loads(read(tmp_path / "o", "plan-report.json"))
    two = next(pl for pl in doc["plans"] if pl["id"] == "two")
    assert two["warnings"] == ["W_TOO_FEW_BEACONS"] and any("W_TOO_FEW_BEACONS" in w for w in doc["warnings"])
    assert not any(r["plan"] == "two" and r["perWorld"] for r in doc["results"])
    assert any(r["plan"] == "mini-plan-a" and r["perWorld"] for r in doc["results"])


def test_invalid_inputs_exit_2(tmp_path):
    out = tmp_path / "o"
    rc, _, err = run("--layout", MINI_LAYOUT, "--plan", tmp_path / "missing.csv", "--no-replay", "--out", out)
    assert rc == 2 and "E_PLAN_UNREADABLE" in err
    far = tmp_path / "far.csv"
    far.write_text("minor,x_m,y_m,mount,notes\n7,55,5,,\n")
    rc, _, err = run("--layout", MINI_LAYOUT, "--plan", far, "--no-replay", "--out", out)
    assert rc == 2 and "E_PLAN_OUTSIDE_LAYOUT" in err and "minor 7" in err
    dup = tmp_path / "dup.csv"
    dup.write_text("minor,x_m,y_m,mount,notes\n1,1,1,,\n1,2,2,,\n")
    rc, _, err = run("--layout", MINI_LAYOUT, "--plan", dup, "--no-replay", "--out", out)
    assert rc == 2 and "E_PLAN_DUPLICATE_ID" in err
    rc, _, err = run("--layout", MINI_LAYOUT, "--plan", PLAN_A, "--plan", PLAN_A, "--no-replay", "--out", out)
    assert rc == 2 and "E_PLAN_DUPLICATE_PLAN_ID" in err
    rc, _, err = run("--layout", tmp_path / "nope.json", "--plan", PLAN_A, "--no-replay", "--out", out)
    assert rc == 2 and "E_LAYOUT_UNREADABLE" in err
    rc, _, err = run("--layout", MINI_LAYOUT, "--plan", PLAN_A, "--out", out, "--replay-bin", tmp_path / "none")
    assert rc == 2 and "replay binary" in err


def test_input_files_are_unchanged(tmp_path):
    files = (MINI_LAYOUT, PLAN_A, PLAN_B)
    before = {f: hashlib.sha256(f.read_bytes()).hexdigest() for f in files}
    assert run("--layout", MINI_LAYOUT, "--plan", PLAN_A, "--plan", PLAN_B, "--no-replay", "--out", tmp_path / "o")[0] == 0
    assert before == {f: hashlib.sha256(f.read_bytes()).hexdigest() for f in files}
    doc = json.loads(read(tmp_path / "o", "plan-report.json"))
    assert doc["layout"]["sha256"] == before[MINI_LAYOUT] and {p["id"]: p["sha256"] for p in doc["plans"]} == {
        "mini-plan-a": before[PLAN_A], "mini-plan-b": before[PLAN_B]}


def test_plan_layout_and_lab_export_inputs(tmp_path):
    lab = tmp_path / "lab.csv"
    lab.write_text("minor,x_le,y_le,mount,notes\n1,3,2,,\n2,9,2,,\n3,15,2,,\n4,21,2,,\n")
    patched = tmp_path / "patched.json"
    doc = json.loads(MINI_LAYOUT.read_text())
    doc["elements"] += [{"type": "beacon", "beaconMinor": m, "x": x, "y": 14.0} for m, x in ((1, 3.0), (2, 9.0), (3, 15.0))]
    patched.write_text(json.dumps(doc))
    rc, _, err = run("--layout", MINI_LAYOUT, "--plan", lab, "--plan-layout", patched, "--plan-id", "lab", "--plan-id", "editor", "--no-replay", "--out", tmp_path / "o")
    assert rc == 0, err
    rep = json.loads(read(tmp_path / "o", "plan-report.json"))
    assert [(p["id"], p["kind"], p["beaconCount"]) for p in rep["plans"]] == [("lab", "lab-csv", 4), ("editor", "layout", 3)]


# ---- full mode (stub)

def test_report_labels_everywhere(full):
    doc = json.loads(read(full, "plan-report.json"))
    assert doc["origin"] == "simulated" and doc["advisory"] is True and doc["label"] == "Modellprognose, keine Messung"
    assert doc["labelEn"] == "SIMULATED: model prediction, not a measurement"
    md = read(full, "plan-report.md")
    assert "Modellprognose, keine Messung" in "\n".join(md.splitlines()[:3])
    assert read(full, "plan-comparison.csv").splitlines()[0] == "# Modellprognose, keine Messung"
    svgs = sorted(Path(full).glob("*.svg"))
    assert len(svgs) >= 6 and all("Modellprognose, keine Messung" in s.read_text(encoding="utf-8") for s in svgs)
    assert not re.search(r"recommend|\bbest\b|field-verified", md + read(full, "plan-comparison.csv") + read(full, "plan-report.json"), re.I)


def test_field_checks_and_limits_sections(full):
    md = read(full, "plan-report.md")
    assert "## Remaining field checks" in md and "## Limits" in md
    section = md.split("## Remaining field checks")[1].split("## Limits")[0]
    assert len(re.findall(r"^\d+\. ", section, re.M)) >= 6
    limits = md.split("## Limits")[1].lower()
    for needle in ("two-dimensional", "shelf loss is an assumption", "not measured in this store", "scripted", "accuracy"):
        assert needle in limits


def test_full_report_content(full):
    doc = json.loads(read(full, "plan-report.json"))
    assert doc["mode"] == "full" and [s["id"] for s in doc["strategies"]] == ["trilateration"]
    checks = {c["id"]: c for c in doc["audit"]["checks"]}
    assert checks["blind-input"]["passed"] is True and checks["identical-walks"]["passed"] is True and checks["dead-but-declared"]["passed"] is True
    assert {r["plan"] for r in doc["results"]} == {"mini-plan-a", "mini-plan-b"}
    assert doc["comparison"]["referencePlan"] == "mini-plan-a" and doc["robustness"] and doc["hotspots"]
    assert "/home/" not in json.dumps(doc) and not re.search(r"20\d\d-\d\d-\d\dT", json.dumps(doc))
    ev = doc["evidence"]
    assert ev["kind"] == "coverage-planned" and set(ev["summary"]["perPlan"]) == {"mini-plan-a", "mini-plan-b"}
    assert not set(ev) & {"passed", "ok", "verdict"}


def test_rerun_is_byte_identical(full, tmp_path, stub_bin):
    out2 = tmp_path / "again"
    assert cli.main(["plan-eval", "--layout", str(MINI_LAYOUT), "--plan", str(PLAN_A), "--plan", str(PLAN_B), "--suite", "quick",
                     "--replay-bin", stub_bin, "--out", str(out2), "--jobs", "1"]) == 0
    names = sorted(p.name for p in Path(full).iterdir())
    assert names == sorted(p.name for p in out2.iterdir())
    for n in names:
        assert (Path(full) / n).read_bytes() == (out2 / n).read_bytes(), n


def test_replay_failure_names_the_combination(tmp_path, stub_bin):
    # call order with one job: plan a (tour s1 s2, pause s1 s2) = calls 1-4, plan b: tour s1 s2 = 5-6, pause s1 = 7, pause s2 = 8
    rc, out, err = run("--layout", MINI_LAYOUT, "--plan", PLAN_A, "--plan", PLAN_B, "--suite", DATA / "tiny-suite.json", "--replay-bin", stub_bin,
                       "--out", tmp_path / "o", env={"STUB_CRASH_CALLS": "8", "STUB_COUNT": str(tmp_path / "count")})
    assert rc == 3
    assert "plan mini-plan-b, scenario pause, world nominal, seed 2" in err
    assert not (tmp_path / "o" / "plan-report.json").exists()


def test_unknown_strategy_exits_2(tmp_path, stub_bin):
    rc, _, err = run("--layout", MINI_LAYOUT, "--plan", PLAN_A, "--suite", "quick", "--strategy", "nope", "--replay-bin", stub_bin, "--out", tmp_path / "o")
    assert rc == 2 and "E_STRATEGY_UNKNOWN" in err


def test_rule_coverage_equals_the_planner_value(tmp_path):
    """Task 5.1 in miniature: ruleCoverage of a plan equals the planner's readiness check on the same layout and plan."""
    sys.path.insert(0, str(SIMLAB_ROOT.parents[1] / "scripts" / "beacon-planner"))
    try:
        from layout import load_layout as plan_load
        from coverage import readiness_report
        from rule import load_rule
    finally:
        sys.path.pop(0)
        for m in ("layout", "coverage", "rule"):
            sys.modules.pop(m, None)
    layout = plan_load(str(MINI_LAYOUT))
    beacons = [(float(l.split(",")[1]), float(l.split(",")[2])) for l in PLAN_A.read_text().splitlines()[1:]]
    expect = 1.0 - readiness_report(layout, beacons, load_rule())["low_share"]
    assert run("--layout", MINI_LAYOUT, "--plan", PLAN_A, "--no-replay", "--out", tmp_path / "o")[0] == 0
    doc = json.loads(read(tmp_path / "o", "plan-report.json"))
    assert doc["coverage"]["perPlan"][0]["ruleCoverage"] == pytest.approx(expect, abs=1e-6)


def test_planner_output_on_the_demo_layout(tmp_path):
    """Spec scenario `Planner output`: the planner's beacons-plan.csv for the demo layout is evaluated; the rule coverage equals
    the planner's readiness check (the planner prints the share under k)."""
    repo = SIMLAB_ROOT.parents[1]
    layout = repo / "backend/indooro_server/src/main/resources/default-layout.json"
    plan_dir = tmp_path / "plan"
    r = subprocess.run([sys.executable, "-I", str(repo / "scripts/beacon-planner/plan.py"), str(layout), "--out", str(plan_dir)],
                       capture_output=True, text=True, timeout=300)
    assert r.returncode == 0, r.stderr
    m = re.search(r"Readiness-Pruefung .*?\((\d+(?:\.\d+)?) % unter k\)", r.stdout)
    assert m, r.stdout
    rc, out, err = run("--layout", layout, "--plan", plan_dir / "beacons-plan.csv", "--no-replay", "--out", tmp_path / "o")
    assert rc == 0, err
    doc = json.loads(read(tmp_path / "o", "plan-report.json"))
    rows = [l for l in (plan_dir / "beacons-plan.csv").read_text().splitlines()[1:] if l.strip()]
    assert len(doc["plans"][0]["positions"]) == len(rows) and doc["plans"][0]["beaconCount"] == len(rows)
    assert round((1.0 - doc["coverage"]["perPlan"][0]["ruleCoverage"]) * 100, 1) == pytest.approx(float(m.group(1)), abs=0.05)
