"""Schema, samples and rejected fields (spec: Not usable as readiness evidence)."""
from __future__ import annotations

import copy
import json

import jsonschema
import pytest

from indooro_sim import scenario as sc
from indooro_sim.optimize import OPTIMIZE_ROOT

SCHEMA = json.loads((OPTIMIZE_ROOT / "schema/indooro-plan-proposal-1.schema.json").read_text(encoding="utf-8"))
SAMPLES = OPTIMIZE_ROOT / "schema/samples"
VALID = sorted(SAMPLES.glob("valid-*.json"))
INVALID = sorted(SAMPLES.glob("invalid-*.json"))


def _own(doc):
    return sc.validate_schema(doc, SCHEMA)


def _ref(doc):
    return list(jsonschema.Draft202012Validator(SCHEMA).iter_errors(doc))


def load(name):
    return json.loads((SAMPLES / name).read_text(encoding="utf-8"))


def test_schema_is_itself_valid():
    jsonschema.Draft202012Validator.check_schema(SCHEMA)


def test_samples_exist():
    assert len(VALID) >= 2 and len(INVALID) >= 10


@pytest.mark.parametrize("path", VALID, ids=lambda p: p.name)
def test_valid_samples_pass(path):
    doc = json.loads(path.read_text(encoding="utf-8"))
    assert _ref(doc) == [] and _own(doc) == []


@pytest.mark.parametrize("path", INVALID, ids=lambda p: p.name)
def test_invalid_samples_fail(path):
    doc = json.loads(path.read_text(encoding="utf-8"))
    assert _ref(doc) and _own(doc)


@pytest.mark.parametrize("field", ["passed", "recommended", "evidence", "verdict", "ok"])
def test_top_level_verdict_and_evidence_fields_are_rejected(field):
    doc = copy.deepcopy(load("valid-full.json"))
    doc[field] = True
    assert _ref(doc) and _own(doc)


@pytest.mark.parametrize("field", ["label", "labelEn", "origin", "advisory", "proposal", "remainingFieldChecks", "noPurchaseDecision"])
def test_required_labelling_fields(field):
    doc = copy.deepcopy(load("valid-full.json"))
    del doc[field]
    assert _ref(doc) and _own(doc)


def test_valid_samples_are_labelled_and_have_no_forbidden_keys():
    def keys(o):
        if isinstance(o, dict):
            for k, v in o.items():
                yield k
                yield from keys(v)
        elif isinstance(o, list):
            for v in o:
                yield from keys(v)
    for p in VALID:
        doc = json.loads(p.read_text(encoding="utf-8"))
        assert not {"passed", "recommended", "evidence", "verdict", "cost", "price"} & set(keys(doc))
        assert doc["origin"] == "simulated" and doc["advisory"] is True and doc["proposal"] is True
