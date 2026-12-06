"""Corpus manifest: hash, disjoint suites, scoring requirements (design D2)."""
from __future__ import annotations

import json
import shutil

import pytest

from indooro_sim import scenario as sc
from indooro_sim.bench import audit as A, corpus as C

from .conftest import make_corpus


@pytest.fixture(scope="module")
def manifest():
    return C.load_manifest()


def test_manifest_has_the_suites_and_a_version(manifest):
    assert set(manifest["suites"]) == {"smoke", "tuning", "scoring", "store-families"} and manifest["corpusVersion"]
    assert manifest["suites"]["smoke"]["scenarios"] == ["standing", "straight", "aisle-change", "pause", "beacons-dead", "misplaced-beacon"]
    assert len(manifest["suites"]["tuning"]["scenarios"]) == 13 and len(manifest["suites"]["scoring"]["scenarios"]) == 13


def test_hash_is_stable_and_changes_with_the_manifest(manifest, tmp_path):
    assert C.corpus_hash(manifest) == C.corpus_hash(C.load_manifest())
    m2 = json.loads(json.dumps(manifest))
    m2["bootstrapSeed"] += 1
    assert C.corpus_hash(m2) != C.corpus_hash(manifest)


def test_hash_changes_with_a_plan_file(tmp_path):
    a = make_corpus(tmp_path / "a")
    b = make_corpus(tmp_path / "b")
    plan = tmp_path / "plan.csv"
    src = C.BENCH_ROOT / "corpus" / "plans" / "gen-b-planner.csv"
    plan.write_bytes(src.read_bytes())
    for p in (a, b):
        m = json.loads(p.read_text())
        m["layouts"]["gen-b"]["plan"] = str(plan)
        p.write_text(json.dumps(m))
    h1 = C.corpus_hash(C.load_manifest(a))
    lines = plan.read_text().splitlines()
    lines[1] = lines[1].replace(lines[1].split(",")[1], "99.00", 1)       # one beacon position changes
    plan.write_text("\n".join(lines) + "\n")
    assert C.corpus_hash(C.load_manifest(b)) != h1


def test_scoring_and_tuning_are_disjoint(manifest):
    t, s = manifest["suites"]["tuning"], manifest["suites"]["scoring"]
    assert not set(t["layouts"]) & set(s["layouts"]) and not set(t["seeds"]) & set(s["seeds"])
    assert A.held_out(manifest)["passed"]


def test_scoring_requirements(manifest):
    s = manifest["suites"]["scoring"]
    assert len(s["seeds"]) >= 10 and len(s["layouts"]) >= 3
    sigs = {l: A.layout_signature(manifest, l) for l in s["layouts"]}
    assert A._signatures_distinct(sigs) == []
    assert any(manifest["layouts"][l].get("scoringOnly") for l in s["layouts"])
    assert not set(s["worlds"]) & set(manifest["suites"]["tuning"]["worlds"])


def test_expand_counts_and_order(manifest):
    runs = C.expand(manifest, "scoring")
    assert len(runs) == 3 * 13 * 2 * 10
    assert runs == C.expand(manifest, "scoring") and len({r.base for r in runs}) == len(runs)
    assert len(C.expand(manifest, "smoke")) == 18 and len(C.expand(manifest, "smoke", 2)) == 12


def test_world_is_applied_below_the_scenario_and_offset_is_added(manifest):
    spec = C.RunSpec("scoring", "gen-a", "crowd-body", "heldout-1", 1001, "mismatched")
    doc = C.resolved_scenario(manifest, spec)
    assert doc["world"]["p1m_dbm"] == -63.0 and doc["world"]["body_loss_db"] == 15      # the scenario's own value wins
    assert doc["device"]["offsetDb"] == 1.5
    off = C.RunSpec("scoring", "gen-a", "device-offset", "heldout-2", 1001, "mismatched")
    assert C.resolved_scenario(manifest, off)["device"]["offsetDb"] == -8 - 2.0


def test_every_scoring_cell_generates_a_recording(manifest):
    from indooro_sim import generate as g
    for layout in ("gen-a", "gen-b", "gen-c"):
        for scenario in manifest["suites"]["scoring"]["scenarios"]:
            spec = C.RunSpec("scoring", layout, scenario, "heldout-1", 1001, manifest["families"][scenario])
            out = g.generate(C.resolved_scenario(manifest, spec), 1001, layout=C.layout_ref(manifest, layout), plan=str(C.plan_path(manifest, layout)))
            assert '"type":"measurement"' in out.recording


@pytest.mark.parametrize("breakage", ["suite-layout", "family", "scenario"])
def test_invalid_manifest_is_rejected(manifest, tmp_path, breakage):
    m = json.loads(json.dumps({k: v for k, v in manifest.items() if not k.startswith("_")}))
    if breakage == "suite-layout":
        m["suites"]["smoke"]["layouts"] = ["nowhere"]
    elif breakage == "family":
        m["families"]["standing"] = "easy"
    else:
        m["suites"]["smoke"]["scenarios"] = ["nope"]
    with pytest.raises(C.CorpusError):
        C.validate(m)
