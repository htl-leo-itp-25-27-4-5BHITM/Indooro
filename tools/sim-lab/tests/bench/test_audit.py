"""Anti-circularity checks (design D9): every check passing and failing."""
from __future__ import annotations

import copy
import json

import pytest

from indooro_sim.bench import audit as A, corpus as C

from .conftest import make_corpus, run_cli


@pytest.fixture()
def m():
    return C.load_manifest()


@pytest.fixture()
def defaults():
    return A.load_defaults()


def check(checks, cid):
    return next(c for c in checks if c["id"] == cid)


def test_real_corpus_passes_all_static_checks(m):
    checks = A.static_checks(m, "scoring", ["trilateration", "weightedCentroid"])
    assert all(c["passed"] for c in checks), checks


def test_shared_seed_fails_held_out_and_audit_exits_2(tmp_path, capsys):
    corpus = make_corpus(tmp_path)
    doc = json.loads(corpus.read_text())
    doc["suites"]["scoring"]["seeds"][0] = 5
    doc["suites"]["tuning"]["seeds"] = [1, 2, 3, 4, 5]
    corpus.write_text(json.dumps(doc))
    assert run_cli("benchmark", "audit", "--suite", "scoring", "--corpus", corpus) == 2
    cap = capsys.readouterr()
    assert "held-out: FAILED" in cap.out and "[5]" in cap.err
    held = A.held_out(C.load_manifest(corpus))
    assert held["passed"] is False and held["details"]["sharedSeeds"] == [5]


def test_shared_layout_and_parameter_value_fail_held_out(m):
    m["suites"]["scoring"]["layouts"].append("demo-supermarket")
    m["suites"]["scoring"]["worlds"].append("pessimistic")      # p1m -72, n 2.6, shelf 4 are tuning values
    d = A.held_out(m)["details"]
    assert d["sharedLayouts"] == ["demo-supermarket"] and "p1m_dbm" in d["sharedParameterValues"]


def test_scoring_needs_ten_seeds_three_layouts_and_a_scoring_only_layout(m):
    m["suites"]["scoring"]["seeds"] = list(range(1001, 1010))
    assert not A.held_out(m)["passed"]
    m2 = C.load_manifest()
    m2["suites"]["scoring"]["layouts"] = ["gen-a", "gen-b"]
    assert not A.held_out(m2)["passed"]
    m3 = C.load_manifest()
    for l in ("gen-a", "gen-b", "gen-c"):
        m3["layouts"][l]["scoringOnly"] = False
    assert "reserved exclusively" in json.dumps(A.held_out(m3)["details"])


def test_missing_estimator_defaults_fail_no_shared_parameters(m, defaults, capsys):
    c = A.no_shared_parameters(m, "scoring", ["kalman2"], defaults)
    assert not c["passed"] and "no declared defaults for kalman2" in c["details"]["problems"]
    assert run_cli("benchmark", "audit", "--suite", "scoring", "--strategy", "kalman2") == 2
    assert "no declared defaults for kalman2" in capsys.readouterr().err


def test_world_value_equal_to_an_estimator_default_fails(m, defaults, tmp_path):
    p = C.world_file(m, "heldout-1")
    doc = json.loads(p.read_text())
    doc["params"]["p1m_dbm"] = -72.0
    alt = tmp_path / "heldout.json"
    alt.write_text(json.dumps(doc))
    if True:
        m["worlds"]["heldout-1"]["file"] = str(alt)
        c = A.no_shared_parameters(m, "scoring", ["trilateration"], defaults)
        assert not c["passed"] and any("p1m_dbm = -72.0" in x for x in c["details"]["problems"])


def test_package_importing_estimator_code_fails(defaults, m, monkeypatch):
    monkeypatch.setattr(A, "_package_imports_defaults", lambda: ["x.py: from indooro_sim.estimators import y"])
    assert not A.no_shared_parameters(m, "scoring", ["trilateration"], defaults)["passed"]


def test_real_package_does_not_import_the_prototypes():
    assert A._package_imports_defaults() == []


def test_mismatch_margin_fails_when_a_scenario_sits_at_the_default(m, defaults, tmp_path):
    doc = json.loads(C.world_file(m, "heldout-1").read_text())
    doc["params"]["path_loss_n"] = 2.8                       # exactly the default: no margin
    doc["params"]["p1m_dbm"] = -71.0
    doc["deviceOffsetDb"] = 0.0
    alt = tmp_path / "margin.json"
    alt.write_text(json.dumps(doc))
    if True:
        m["worlds"]["heldout-1"]["file"] = str(alt)
        c = A.mismatch_margin(m, "scoring", ["trilateration"], defaults)
        assert not c["passed"] and any("crowd-body" in p for p in c["details"]["problems"])
        assert not any("misplaced-beacon" in p for p in c["details"]["problems"])      # a declared 3 m offset is a mismatch by itself


def test_families_needs_one_matched_and_three_mismatched(m):
    assert A.families(m)["passed"]
    for s in ("beacons-dead", "misplaced-beacon", "crowd-body", "device-offset", "slow-interval"):
        m["families"][s] = "matched"
    assert not A.families(m)["passed"]
    m2 = C.load_manifest()
    for s in m2["families"]:
        m2["families"][s] = "mismatched"
    assert not A.families(m2)["passed"]


def test_external_cross_check_status():
    assert A.external_cross_check(None) == {"id": "external-cross-check", "status": "missing", "details": "No external real-data cross-check attached"}
    assert A.external_cross_check({"origin": "external", "suite": "ds"})["status"] == "present"
    assert A.external_cross_check({"origin": "simulated"})["status"] == "missing"


def test_blind_input_check_and_hard_failures():
    ok = A.blind_input({"runs": 3, "truthLinesPassed": 0, "truthLinesRemoved": 30})
    bad = A.blind_input({"runs": 3, "truthLinesPassed": 2, "truthLinesRemoved": 30})
    assert ok["passed"] and not bad["passed"] and not A.blind_input(None)["passed"]
    assert A.failed_hard([bad, {"id": "families", "passed": False}]) == ["blind-input"]
    assert A.labels()["passed"]


def test_scoring_run_fails_with_exit_2_when_held_out_fails(tmp_path, stub_bin, capsys):
    corpus = make_corpus(tmp_path)
    doc = json.loads(corpus.read_text())
    doc["suites"]["tuning"]["seeds"] = doc["suites"]["scoring"]["seeds"][:3]
    corpus.write_text(json.dumps(doc))
    assert run_cli("benchmark", "run", "--suite", "scoring", "--strategy", "trilateration", "--corpus", corpus, "--replay-bin", stub_bin, "--out", tmp_path / "o",
                   "--work", tmp_path / "w") == 2
    assert "held-out" in capsys.readouterr().err and not (tmp_path / "w").exists()
