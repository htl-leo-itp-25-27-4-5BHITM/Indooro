"""Result schema (task 3.5): a stub run validates, the invalid samples do not; the committed samples stay current."""
from __future__ import annotations

import copy
import json
from pathlib import Path

import jsonschema
import pytest

from indooro_sim.sensitivity import cli as SC

SAMPLES = Path(__file__).resolve().parents[2] / "studies" / "schema" / "result-samples"
SCHEMA = json.loads(SC.RESULT_SCHEMA_FILE.read_text(encoding="utf-8"))
VALID = sorted((SAMPLES / "valid").glob("*.json"))
INVALID = sorted((SAMPLES / "invalid").glob("*.json"))


def test_schema_is_valid():
    jsonschema.Draft202012Validator.check_schema(SCHEMA)


def test_stub_run_result_validates(tiny_run):
    _, _, result = tiny_run
    assert SC.validate_result(result) == []
    assert result["origin"] == "simulated" and result["kind"] == "sensitivity-study" and result["layoutCount"] == 1


@pytest.mark.parametrize("path", VALID, ids=lambda p: p.stem)
def test_valid_samples(path):
    assert SC.validate_result(json.loads(path.read_text(encoding="utf-8"))) == []


@pytest.mark.parametrize("path", INVALID, ids=lambda p: p.stem)
def test_invalid_samples(path):
    assert SC.validate_result(json.loads(path.read_text(encoding="utf-8")))


def test_samples_exist():
    assert VALID and {p.stem for p in INVALID} >= {"missing-label", "origin-measured", "missing-layout-count"}


def test_mutations_are_rejected(tiny_run):
    _, _, result = tiny_run
    for key, value in (("origin", "measured"), ("kind", "benchmark"), ("schema", "indooro-benchmark-result/1")):
        bad = copy.deepcopy(result)
        bad[key] = value
        assert SC.validate_result(bad), key
    for key in ("label", "layoutCount", "corpus"):
        bad = copy.deepcopy(result)
        del bad[key]
        assert SC.validate_result(bad), key


def test_benchmark_check_rejects_a_study_result(tiny_run, capsys):
    from indooro_sim import cli
    _, out, _ = tiny_run
    assert cli.main(["benchmark", "check", "--result", str(out / "result.json")]) == 2
    assert "schema" in capsys.readouterr().err


def test_provenance_sample_validates_and_unknown_keys_do_not():
    ok = json.loads((SAMPLES / "valid" / "provenance.json").read_text(encoding="utf-8"))
    assert ok["replay"]["provenance"]["tree"] and SC.validate_result(ok) == []
    bad = copy.deepcopy(ok)
    bad["replay"]["provenance"]["extra"] = 1
    assert SC.validate_result(bad)
    bad = copy.deepcopy(ok)
    bad["replay"]["provenance"]["tree"] = "nope"
    assert SC.validate_result(bad)
    null = copy.deepcopy(ok)
    null["replay"]["provenance"] = None
    assert SC.validate_result(null) == []
