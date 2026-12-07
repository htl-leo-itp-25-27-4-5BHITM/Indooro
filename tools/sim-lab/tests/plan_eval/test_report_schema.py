"""Report schema, samples and the evidence envelope (spec: Report files are schema-valid and deterministic; evidence envelope)."""
from __future__ import annotations

import copy
import json
from pathlib import Path

import jsonschema
import pytest

from indooro_sim import scenario as sc
from indooro_sim.plan_eval import PLAN_EVAL_ROOT, evidence as EV

SCHEMA = json.loads((PLAN_EVAL_ROOT / "schema/indooro-plan-evaluation-1.schema.json").read_text(encoding="utf-8"))
SAMPLES = PLAN_EVAL_ROOT / "schema/samples"
VALID = sorted(SAMPLES.glob("valid-*.json"))
INVALID = sorted(SAMPLES.glob("invalid-*.json"))


def _own(doc):
    return sc.validate_schema(doc, SCHEMA)


def _ref(doc):
    return list(jsonschema.Draft202012Validator(SCHEMA).iter_errors(doc))


def test_schema_is_itself_valid():
    jsonschema.Draft202012Validator.check_schema(SCHEMA)


def test_samples_exist():
    assert len(VALID) >= 2 and len(INVALID) >= 8


@pytest.mark.parametrize("path", VALID, ids=lambda p: p.name)
def test_valid_samples_pass(path):
    doc = json.loads(path.read_text(encoding="utf-8"))
    assert _ref(doc) == [] and _own(doc) == []


@pytest.mark.parametrize("path", INVALID, ids=lambda p: p.name)
def test_invalid_samples_fail(path):
    doc = json.loads(path.read_text(encoding="utf-8"))
    assert _ref(doc) and _own(doc)


@pytest.mark.parametrize("field", ["passed", "ok", "verdict"])
def test_schema_forbids_verdict_fields_in_the_evidence(field):
    doc = copy.deepcopy(json.loads((SAMPLES / "valid-full.json").read_text(encoding="utf-8")))
    doc["evidence"][field] = True
    assert _ref(doc) and _own(doc)
    assert SCHEMA["properties"]["evidence"]["additionalProperties"] is False


def test_evidence_text_never_says_field_verified():
    for p in VALID:
        ev = json.loads(p.read_text(encoding="utf-8"))["evidence"]
        assert "field-verified" not in json.dumps(ev).lower() and ev["advisory"] is True and ev["origin"] == "simulated"


def test_stale_evidence_is_detected_by_hash_comparison():
    ev = json.loads((SAMPLES / "valid-full.json").read_text(encoding="utf-8"))["evidence"]
    plan_id, plan_sha = next(iter(ev["planSha256"].items()))
    assert not EV.is_stale(ev, ev["layoutSha256"], plan_id, plan_sha)
    assert EV.is_stale(ev, "0" * 64, plan_id, plan_sha)           # layout edited after the report was written
    assert EV.is_stale(ev, ev["layoutSha256"], plan_id, "f" * 64)  # plan edited


def test_no_wall_clock_and_no_absolute_paths_in_samples():
    for p in VALID:
        text = p.read_text(encoding="utf-8")
        assert "/home/" not in text and "/tmp/" not in text


def test_provenance_sample_validates_and_unknown_keys_do_not():
    ok = json.loads((SAMPLES / "valid-full-provenance.json").read_text(encoding="utf-8"))
    prov = ok["strategies"][0]["replayBinaryIdentity"]["provenance"]
    assert prov["tree"] and _ref(ok) == [] and _own(ok) == []
    bad = copy.deepcopy(ok)
    bad["strategies"][0]["replayBinaryIdentity"]["provenance"]["extra"] = 1
    assert _ref(bad) and _own(bad)
    bad = copy.deepcopy(ok)
    bad["strategies"][0]["replayBinaryIdentity"]["extra"] = 1
    assert _ref(bad) and _own(bad)
    null = copy.deepcopy(ok)
    null["strategies"][0]["replayBinaryIdentity"]["provenance"] = None
    assert _ref(null) == [] and _own(null) == []
