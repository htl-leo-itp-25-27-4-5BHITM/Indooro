"""Store families builder and verifier (EP-83 design D2 to D5): small fixture archetypes, planner stub, no Swift."""
from __future__ import annotations

import json
import stat
import textwrap

import pytest

from indooro_sim.bench import corpus as C, families as F

from .conftest import make_corpus, run_cli

SCENARIOS = ("standing", "straight", "aisle-change", "pause")
ARCH = ("convenience", "discounter")


@pytest.fixture()
def corpus(tmp_path):
    """Corpus copy with absolute paths and an `excludeScenarios` slot for the generated layouts."""
    return make_corpus(tmp_path / "c")


def params(**over):
    p = dict(archetypes=ARCH, count=2, base_seed=8001, min_distance=0.05, max_tries=30, scenarios=SCENARIOS, min_applicable=3)
    p.update(over)
    return p


def build(tmp_path, corpus, **over):
    out = tmp_path / "out"
    return out, F.build_families(out, corpus=corpus, **params(**over))


def files(out):
    return {p.relative_to(out).as_posix(): p.read_bytes() for p in sorted(out.rglob("*")) if p.is_file()}


def declare(corpus, layout, exclusions):
    doc = json.loads(corpus.read_text())
    doc["layouts"].setdefault(layout, {})["excludeScenarios"] = exclusions
    corpus.write_text(json.dumps(doc))


def make_planner(path, code, coverage="71.4"):
    path.write_text(textwrap.dedent(f"""\
        import sys, pathlib
        args = sys.argv[1:]
        out = pathlib.Path(args[args.index("--out") + 1]); out.mkdir(parents=True, exist_ok=True)
        (out / "beacons-plan.csv").write_text("minor,x_m,y_m,mount,notes\\n1,1.00,0.00,wall,stub\\n")
        print("Abdeckung: {coverage} % der begehbaren Zellen (iOS) -- Ziel nicht erreicht")
        sys.exit({code})
        """))
    return path


def test_build_is_deterministic_and_writes_the_documented_files(tmp_path, corpus):
    out1, m1 = build(tmp_path, corpus)
    out2 = tmp_path / "out2"
    F.build_families(out2, corpus=corpus, **params())
    assert files(out1) == files(out2)
    names = set(files(out1))
    kept = m1["kept"]
    assert len(kept) == 2 and m1["origin"] == "synthetic" and m1["complete"] is True
    for k in kept:
        lid = k["layoutId"]
        assert lid == f"fam-{k['archetype']}-s{k['seed']}"
        assert {f"layouts/{lid}.json", f"layouts/{lid}.storegen.json", f"plans/{lid}-default.csv"} <= names
    assert "families/store-families-v1.json" in names
    text = (out1 / "families/store-families-v1.json").read_text()
    assert "/tmp" not in text and str(tmp_path) not in text and text == json.dumps(json.loads(text), sort_keys=True, indent=1) + "\n"
    for rel, data in files(out1).items():
        if rel.startswith("layouts/") and rel.endswith(".storegen.json"):
            assert json.loads(data)["origin"] == "synthetic"


def test_build_refuses_to_overwrite_without_force(tmp_path, corpus):
    out, _ = build(tmp_path, corpus)
    before = files(out)
    with pytest.raises(F.FamilyError) as e:
        F.build_families(out, corpus=corpus, **params())
    assert e.value.code == 2
    assert files(out) == before
    F.build_families(out, corpus=corpus, force=True, **params())
    assert files(out) == before


def test_near_existing_candidate_is_skipped_with_reason(tmp_path, corpus):
    plan = F.plan_family(corpus=corpus, **params(min_distance=0.9, count=1, max_tries=3))
    m = plan.manifest
    assert m["complete"] is False and m["kept"] == []
    s = next(s for s in m["skipped"] if s["reason"] == "NEAR_EXISTING")
    assert s["nearestDistance"] < 0.9 and s["nearestId"]
    with pytest.raises(F.FamilyError) as e:                       # an incomplete family is never written
        F.build_families(tmp_path / "out", corpus=corpus, **params(min_distance=0.9, count=1, max_tries=3))
    assert e.value.code == 3 and not (tmp_path / "out").exists()


def test_too_few_scenarios_is_skipped_and_recorded(tmp_path, corpus, monkeypatch):
    real = F.try_generate

    def fake(manifest, layout_file, plan_file, scenario):
        if "convenience" in str(layout_file) and scenario != "standing":
            raise ValueError("planted failure")
        return real(manifest, layout_file, plan_file, scenario)
    monkeypatch.setattr(F, "try_generate", fake)
    out, m = build(tmp_path, corpus, count=1, min_applicable=3)
    assert all(k["archetype"] != "convenience" for k in m["kept"])
    row = next(s for s in m["skipped"] if s["archetype"] == "convenience")
    assert row["reason"] == "TOO_FEW_SCENARIOS" and row["applicable"] == 1


def test_planner_exit_2_is_accepted_and_recorded(tmp_path, corpus):
    planner = make_planner(tmp_path / "plan_stub.py", 2, "71.4")
    out, m = build(tmp_path, corpus, planner=planner)
    assert all(k["plan"]["planTargetReached"] is False and k["plan"]["coveragePercent"] == 71.4 for k in m["kept"])
    assert (out / f"plans/{m['kept'][0]['layoutId']}-default.csv").read_text().startswith("minor,x_m")


@pytest.mark.parametrize("code", [1, 3])
def test_planner_failure_exits_3(tmp_path, corpus, code):
    planner = make_planner(tmp_path / "plan_stub.py", code)
    with pytest.raises(F.FamilyError) as e:
        F.build_families(tmp_path / "out", corpus=corpus, planner=planner, **params())
    assert e.value.code == 3 and not (tmp_path / "out").exists()


def failing(monkeypatch, layout_part, scenario, exc=ValueError("planted")):
    real = F.try_generate

    def fake(manifest, layout_file, plan_file, sc):
        if layout_part in str(layout_file) and sc == scenario:
            raise exc
        return real(manifest, layout_file, plan_file, sc)
    monkeypatch.setattr(F, "try_generate", fake)


def test_unexplained_generation_error_exits_3_and_names_layout_and_scenario(tmp_path, corpus, monkeypatch):
    failing(monkeypatch, "convenience", "aisle-change")
    with pytest.raises(F.FamilyError) as e:
        F.build_families(tmp_path / "out", corpus=corpus, **params(archetypes=("convenience",)))
    assert e.value.code == 3 and "fam-convenience-s8001" in str(e.value) and "aisle-change" in str(e.value)


def test_contradicting_reason_exits_3(tmp_path, corpus, monkeypatch):
    failing(monkeypatch, "convenience", "aisle-change")
    declare(corpus, "fam-convenience-s8001", [{"id": "aisle-change", "reason": "NO_CROSS_AISLE", "note": "x"}])
    with pytest.raises(F.FamilyError) as e:                 # the generated store has a cross aisle
        F.build_families(tmp_path / "out", corpus=corpus, **params(archetypes=("convenience",)))
    assert e.value.code == 3 and "NO_CROSS_AISLE" in str(e.value) and "contradict" in str(e.value)


def test_declared_exclusion_with_a_matching_failure_is_accepted_and_recorded(tmp_path, corpus, monkeypatch):
    failing(monkeypatch, "convenience", "aisle-change")
    declare(corpus, "fam-convenience-s8001", [{"id": "aisle-change", "reason": "NOT_GENERATABLE", "note": "planted"}])
    out, m = build(tmp_path, corpus, archetypes=("convenience",), count=1)
    row = next(k for k in m["kept"] if k["layoutId"] == "fam-convenience-s8001")
    assert [x["id"] for x in row["excludeScenarios"]] == ["aisle-change"] and "aisle-change" not in row["applicableScenarios"]


def test_exclusion_of_a_scenario_that_generates_is_an_error(tmp_path, corpus):
    declare(corpus, "fam-convenience-s8001", [{"id": "pause", "reason": "NOT_GENERATABLE", "note": "stale"}])
    with pytest.raises(F.FamilyError) as e:
        F.build_families(tmp_path / "out", corpus=corpus, **params(archetypes=("convenience",)))
    assert e.value.code == 3 and "pause" in str(e.value)


def test_verify_passes_and_exits_5_after_one_changed_byte(tmp_path, corpus):
    out, _ = build(tmp_path, corpus)
    F.verify_families(out, corpus=corpus)
    plan = next(out.glob("plans/*.csv"))
    plan.write_bytes(plan.read_bytes() + b" ")
    with pytest.raises(F.FamilyError) as e:
        F.verify_families(out, corpus=corpus)
    assert e.value.code == 5 and plan.name in str(e.value)


def test_verify_exits_5_when_one_archetype_value_is_edited_without_rebuilding(tmp_path, corpus, monkeypatch):
    """Scenario "Archetype file changed": the committed outputs stay as built, one archetype value changes."""
    out, _ = build(tmp_path, corpus)
    F.verify_families(out, corpus=corpus)
    edited = tmp_path / "archetypes"
    edited.mkdir()
    for path in F.AR.ARCHETYPE_DIR.glob("*.json"):
        (edited / path.name).write_bytes(path.read_bytes())
    doc = json.loads((edited / "discounter.json").read_text())
    doc["blockLengthM"] = [8, 14]  # one value of the discounter archetype, the committed files are not rebuilt
    (edited / "discounter.json").write_text(json.dumps(doc, indent=2))
    monkeypatch.setattr(F.AR, "ARCHETYPE_DIR", edited)
    with pytest.raises(F.FamilyError) as e:
        F.verify_families(out, corpus=corpus)
    assert e.value.code == 5
    assert "differs from the regenerated file" in str(e.value) or "not committed" in str(e.value) or "does not produce" in str(e.value)
    assert ".json" in str(e.value) or ".csv" in str(e.value)


def test_verify_detects_an_extra_committed_family_file(tmp_path, corpus):
    out, _ = build(tmp_path, corpus)
    (out / "layouts" / "fam-extra-s1.json").write_text("{}")
    with pytest.raises(F.FamilyError) as e:
        F.verify_families(out, corpus=corpus)
    assert e.value.code == 5 and "fam-extra-s1.json" in str(e.value)


def test_cli_exit_codes(tmp_path, corpus, capsys):
    out = tmp_path / "cli"
    args = ["benchmark", "corpus", "build-families", "--corpus", corpus, "--out", out, "--archetype", "convenience", "--count", "1",
            "--base-seed", "8001", "--min-distance", "0.05", "--max-tries", "10", "--scenario", "standing", "--scenario", "straight",
            "--min-applicable", "2"]
    assert run_cli(*args) == 0
    assert run_cli(*args) == 2
    assert run_cli(*args, "--force") == 0
    assert run_cli("benchmark", "corpus", "verify-families", "--corpus", corpus, "--out", out) == 0
    plan = next(out.glob("plans/*.csv"))
    plan.write_bytes(plan.read_bytes() + b"\n")
    assert run_cli("benchmark", "corpus", "verify-families", "--corpus", corpus, "--out", out) == 5
    assert plan.name in capsys.readouterr().err
