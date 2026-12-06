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
