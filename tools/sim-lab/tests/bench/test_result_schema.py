"""`indooro-benchmark-result/1`: valid and invalid samples are accepted and rejected as labelled (task 3.5)."""
from __future__ import annotations

import json

import jsonschema
import pytest

from indooro_sim.bench import BENCH_ROOT, LABEL

SCHEMA = json.loads((BENCH_ROOT / "schema" / "indooro-benchmark-result-1.schema.json").read_text(encoding="utf-8"))
SAMPLES = BENCH_ROOT / "schema" / "samples"
VALID = sorted((SAMPLES / "valid").glob("*.json"))
INVALID = sorted((SAMPLES / "invalid").glob("*.json"))


def errors(doc):
    return list(jsonschema.Draft202012Validator(SCHEMA).iter_errors(doc))


def test_schema_itself_is_valid():
    jsonschema.Draft202012Validator.check_schema(SCHEMA)


@pytest.mark.parametrize("path", VALID, ids=[p.stem for p in VALID])
def test_valid_samples_pass(path):
    assert errors(json.loads(path.read_text(encoding="utf-8"))) == []


@pytest.mark.parametrize("path", INVALID, ids=[p.stem for p in INVALID])
def test_invalid_samples_fail(path):
    assert errors(json.loads(path.read_text(encoding="utf-8"))) != []


def test_sample_set_contains_the_stub_run():
    assert len(VALID) >= 3 and len(INVALID) >= 6
    assert "stub-run" in {p.stem for p in VALID}


def test_stub_run_sample_is_labelled_simulated_and_has_no_timestamp():
    doc = json.loads((SAMPLES / "valid" / "stub-run.json").read_text(encoding="utf-8"))
    assert doc["origin"] == "simulated" and doc["label"] == LABEL
    assert not any("time" in k.lower() or "date" in k.lower() for k in doc)


def test_fresh_stub_result_conforms(mini):
    assert errors(mini[2]) == []


# ---- replay.provenance (record-replay-binary-provenance D5)

def test_provenance_sample_is_valid_and_the_bad_tree_is_not():
    assert errors(json.loads((SAMPLES / "valid" / "provenance.json").read_text(encoding="utf-8"))) == []
    bad = json.loads((SAMPLES / "invalid" / "provenance-bad-tree.json").read_text(encoding="utf-8"))
    assert errors(bad) != [] and bad["replay"]["provenance"]["tree"] == "not-a-tree"


def test_provenance_null_and_unstamped_are_valid():
    doc = json.loads((SAMPLES / "valid" / "provenance.json").read_text(encoding="utf-8"))
    doc["replay"]["provenance"] = None
    assert errors(doc) == []
    doc["replay"]["provenance"] = {"tree": "unstamped", "commit": "unknown", "dirty": "unknown", "swift": "unknown", "platform": "linux",
                                   "checkoutTree": None, "policy": "off", "problems": []}
    assert errors(doc) == []


def test_provenance_rejects_unknown_keys_and_missing_required():
    doc = json.loads((SAMPLES / "valid" / "provenance.json").read_text(encoding="utf-8"))
    extra = json.loads(json.dumps(doc))
    extra["replay"]["provenance"]["timestamp"] = "x"
    assert errors(extra) != []
    for key in ("tree", "checkoutTree", "policy", "problems"):
        missing = json.loads(json.dumps(doc))
        del missing["replay"]["provenance"][key]
        assert errors(missing) != [], key


def test_results_differing_only_in_the_replay_block_give_the_same_check(mini, tmp_path, capsys):
    """Provenance and SHA-256 never reach the gate (spec: Provenance does not influence the gate)."""
    from .conftest import run_cli
    result = mini[2]
    other = json.loads(json.dumps(result))
    other["replay"] = {**other["replay"], "sha256": "f" * 64,
                       "provenance": {"tree": "a" * 40, "commit": "c" * 40, "dirty": "true", "swift": "6.2.0", "platform": "linux",
                                      "checkoutTree": "b" * 40, "policy": "warn", "problems": ["tree mismatch: x"]}}
    outs = []
    for i, doc in enumerate((result, other)):
        f = tmp_path / f"r{i}.json"
        f.write_text(json.dumps(doc), encoding="utf-8")
        rc = run_cli("benchmark", "check", "--result", f)
        cap = capsys.readouterr()
        outs.append((rc, cap.out.replace(str(f), "F"), cap.err.replace(str(f), "F")))
    assert outs[0] == outs[1]
