"""Study schema and samples (task 1.2): jsonschema and the tool's own validator agree on every sample."""
from __future__ import annotations

import json
from pathlib import Path

import jsonschema
import pytest

from indooro_sim.sensitivity import study as ST

SCHEMAS = Path(__file__).resolve().parents[2] / "studies" / "schema"
SCHEMA = json.loads((SCHEMAS / "indooro-sensitivity-study-1.schema.json").read_text(encoding="utf-8"))
VALID = sorted((SCHEMAS / "samples" / "valid").glob("*.json"))
INVALID = sorted((SCHEMAS / "samples" / "invalid").glob("*.json"))

# violations that JSON Schema cannot express (order, membership, ranges per factor, grid factors named in `factors`)
NOT_IN_JSON_SCHEMA = {"unsorted-levels", "base-level-missing", "level-out-of-range", "several-violations"}


def test_schema_is_a_valid_json_schema():
    jsonschema.Draft202012Validator.check_schema(SCHEMA)


def test_samples_exist():
    assert len(VALID) >= 2 and len(INVALID) >= 10


@pytest.mark.parametrize("path", VALID, ids=lambda p: p.stem)
def test_valid_samples_pass_both(path):
    doc = json.loads(path.read_text(encoding="utf-8"))
    assert list(jsonschema.Draft202012Validator(SCHEMA).iter_errors(doc)) == []
    assert ST.validate_doc(doc) == []


@pytest.mark.parametrize("path", INVALID, ids=lambda p: p.stem)
def test_invalid_samples_fail(path):
    doc = json.loads(path.read_text(encoding="utf-8"))
    assert ST.validate_doc(doc), "the tool's validator must reject it"
    errors = list(jsonschema.Draft202012Validator(SCHEMA).iter_errors(doc))
    if path.stem in NOT_IN_JSON_SCHEMA:
        return
    assert errors, "JSON Schema must reject it too"


def test_the_tool_validator_never_accepts_what_the_schema_rejects():
    validator = jsonschema.Draft202012Validator(SCHEMA)
    for path in VALID + INVALID:
        doc = json.loads(path.read_text(encoding="utf-8"))
        if list(validator.iter_errors(doc)):
            assert ST.validate_doc(doc), path.name
