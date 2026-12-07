"""The `store-families` suite in the corpus: existing sections unchanged, hash, held-out by structure, exclusions (EP-83 D6, D8)."""
from __future__ import annotations

import json
import shutil

import pytest

from indooro_sim.bench import audit as A, corpus as C, families as F

from .conftest import FIXTURES, HERE, make_family_corpus, run_cli

PINNED = json.loads((HERE / "data" / "corpus-before-families.json").read_text(encoding="utf-8"))


def load(path):
    return C.load_manifest(path)


def test_existing_suites_unchanged():
    m = C.load_manifest()
    for name, section in PINNED["suites"].items():
        assert m["suites"][name] == section, f"section {name!r} of corpus.json differs from the pinned copy"
    for lid, spec in PINNED["layouts"].items():
        assert m["layouts"][lid] == spec, f"layout {lid!r} differs from the pinned copy"
    for key in ("worlds", "families"):
        for k, v in PINNED[key].items():
            assert m[key][k] == v


def test_pinned_copy_detects_an_edited_section(tmp_path):
    m = json.loads((C.BENCH_ROOT / "corpus.json").read_text())
    m["suites"]["scoring"]["seeds"][0] = 77
    assert m["suites"]["scoring"] != PINNED["suites"]["scoring"]


def test_committed_corpus_has_the_store_families_suite():
    m = C.load_manifest()
    s = m["suites"]["store-families"]
    assert s["worlds"] == ["heldout-1", "heldout-2"] and s["seeds"] == list(range(1001, 1011))
    assert s["strategies"] == m["suites"]["scoring"]["strategies"] and len(s["layouts"]) == 8
    assert s["scenarios"] == m["suites"]["scoring"]["scenarios"]
    assert "store-families" in m["gatedSuites"]
    for lid in s["layouts"]:
        assert lid.startswith("fam-") and m["layouts"][lid]["archetype"] and m["layouts"][lid]["plan"].endswith("-default.csv")


def test_committed_corpus_hash_changes_with_one_family_plan_byte(tmp_path):
    root = tmp_path / "bench"
    shutil.copytree(C.BENCH_ROOT, root, ignore=shutil.ignore_patterns("__pycache__"))
    shutil.copytree(C.BENCH_ROOT.parent / "scenarios", tmp_path / "scenarios")
    h1 = C.corpus_hash(C.load_manifest(root / "corpus.json"))
    m = C.load_manifest(root / "corpus.json")
    plan = C.plan_path(m, m["suites"]["store-families"]["layouts"][0])
    plan.write_bytes(plan.read_bytes() + b"\n")
    assert C.corpus_hash(C.load_manifest(root / "corpus.json")) != h1


def test_expand_skips_excluded_scenarios_and_counts_real_cells(tmp_path):
    p = make_family_corpus(tmp_path)
    doc = json.loads(p.read_text())
    doc["layouts"]["fam-discounter-s1"]["excludeScenarios"] = [{"id": "aisle-change", "reason": "NO_CROSS_AISLE", "note": "n"}]
    p.write_text(json.dumps(doc))
    m = load(p)
    specs = C.expand(m, "store-families")
    assert len(specs) == (3 * 3 - 1) * 2 * 3
    assert not [s for s in specs if s.layout == "fam-discounter-s1" and s.scenario == "aisle-change"]


@pytest.mark.parametrize("bad", [{"id": "aisle-change", "reason": "BORING", "note": "n"}, {"id": "nope", "reason": "NO_CROSS_AISLE", "note": "n"},
                                 {"id": "aisle-change", "reason": "NO_CROSS_AISLE"}])
def test_exclusion_reason_codes_are_validated(tmp_path, bad):
    p = make_family_corpus(tmp_path)
    doc = json.loads(p.read_text())
    doc["layouts"]["fam-discounter-s1"]["excludeScenarios"] = [bad]
    p.write_text(json.dumps(doc))
    with pytest.raises(C.CorpusError):
        load(p)


def check_of(m):
    return F.store_family_held_out(m, "store-families", verify=False)


def test_held_out_passes_on_the_fixture_suite(tmp_path):
    c = check_of(load(make_family_corpus(tmp_path)))
    assert c["id"] == "store-family-held-out" and c["passed"] is True, c


def test_shared_layout_id_fails_and_is_named(tmp_path):
    p = make_family_corpus(tmp_path)
    doc = json.loads(p.read_text())
    doc["suites"]["store-families"]["layouts"].append("testroom")
    p.write_text(json.dumps(doc))
    c = check_of(load(p))
    assert c["passed"] is False and "testroom" in json.dumps(c["details"])


def test_shared_seed_fails_and_is_listed(tmp_path):
    p = make_family_corpus(tmp_path, seeds=(5, 1002, 1003))
    c = check_of(load(p))
    assert c["passed"] is False and c["details"]["sharedSeeds"] == [5]


def test_layouts_below_the_minimum_distance_fail(tmp_path):
    twin = tmp_path / "twin.layout.json"
    shutil.copyfile(FIXTURES / "convenience-seed1.layout.json", twin)
    p = make_family_corpus(tmp_path, layouts={"fam-convenience-s1": "convenience"})
    doc = json.loads(p.read_text())
    doc["layouts"]["fam-convenience-s2"] = {**doc["layouts"]["fam-convenience-s1"], "file": str(twin)}
    doc["suites"]["store-families"]["layouts"].append("fam-convenience-s2")
    p.write_text(json.dumps(doc))
    c = check_of(load(p))
    assert c["passed"] is False and "fam-convenience-s2" in json.dumps(c["details"]["problems"])


def test_distance_to_a_tuning_layout_below_the_minimum_fails(tmp_path):
    p = make_family_corpus(tmp_path, layouts={"fam-convenience-s1": "convenience"})
    doc = json.loads(p.read_text())
    doc["suites"]["store-families"]["minDistance"] = 1.0           # everything is closer than 1.0
    p.write_text(json.dumps(doc))
    c = check_of(load(p))
    assert c["passed"] is False and "demo-supermarket" in json.dumps(c["details"]["problems"])


def test_non_synthetic_manifest_fails(tmp_path):
    p = make_family_corpus(tmp_path, layouts={"fam-convenience-s1": "convenience"})
    side = tmp_path / "side.storegen.json"
    d = json.loads((FIXTURES / "convenience-seed1.storegen.json").read_text())
    d["origin"] = "measured"
    side.write_text(json.dumps(d))
    doc = json.loads(p.read_text())
    doc["layouts"]["fam-convenience-s1"]["manifest"] = str(side)
    p.write_text(json.dumps(doc))
    assert check_of(load(p))["passed"] is False


def test_exclusion_contradicting_the_layout_fails_the_check(tmp_path):
    p = make_family_corpus(tmp_path, layouts={"fam-convenience-s1": "convenience"})
    doc = json.loads(p.read_text())
    doc["layouts"]["fam-convenience-s1"]["excludeScenarios"] = [{"id": "aisle-change", "reason": "NO_CROSS_AISLE", "note": "n"}]
    p.write_text(json.dumps(doc))
    c = check_of(load(p))
    assert c["passed"] is False and "NO_CROSS_AISLE" in json.dumps(c["details"]["problems"])


def test_audit_command_lists_the_new_check_for_the_suite(tmp_path, capsys):
    p = make_family_corpus(tmp_path)
    run_cli("benchmark", "audit", "--suite", "store-families", "--corpus", p, "--no-verify")
    out = capsys.readouterr().out
    assert "store-family-held-out: passed" in out


@pytest.mark.corpus
def test_committed_families_audit_and_verify():
    m = C.load_manifest()
    assert F.store_family_held_out(m, "store-families", verify=True)["passed"] is True
    F.verify_families(C.BENCH_ROOT / "corpus", corpus=C.BENCH_ROOT / "corpus.json")
