"""Runs the channel conformance vectors against the reference implementation and validates the data files.

``python3 -I channel/reference/run_vectors.py --check``      schemas, profiles, statistics file, all cases; exit 1 on failure
``python3 -I channel/reference/run_vectors.py --case <id>``  one case, prints the mismatch

Contains a small JSON Schema validator (draft 2020-12 subset used by the three schemas; no dependency). The reference
implements every term of the vectors, so no case is skipped here; implementations that model fewer terms print their
skipped ids (tools/beacon-lab, tools/sim-lab tests).
"""
from __future__ import annotations

import argparse
import json
import math
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
CHANNEL_DIR = os.path.dirname(HERE)
VECTORS_PATH = os.path.join(CHANNEL_DIR, "vectors", "mean-model.json")
CROWD_PATH = os.path.join(CHANNEL_DIR, "vectors", "crowd-shadow.json")
VECTORS_SCHEMA = os.path.join(CHANNEL_DIR, "vectors", "indooro-channel-vectors.schema.json")
STATISTICS_PATH = os.path.join(CHANNEL_DIR, "vectors", "statistics.json")
STATISTICS_SCHEMA = os.path.join(CHANNEL_DIR, "vectors", "indooro-channel-statistics.schema.json")
PROFILES_PATH = os.path.join(CHANNEL_DIR, "profiles", "indooro-channel-profiles.json")
PROFILES_SCHEMA = os.path.join(CHANNEL_DIR, "profiles", "indooro-channel-profiles.schema.json")
sys.path.insert(0, HERE)

import channel_model as cm  # noqa: E402


# ------------------------------------------------------------ schema validator

def _is_type(value, name):
    if name == "object":
        return isinstance(value, dict)
    if name == "array":
        return isinstance(value, list)
    if name == "string":
        return isinstance(value, str)
    if name == "boolean":
        return isinstance(value, bool)
    if name == "integer":
        return isinstance(value, int) and not isinstance(value, bool)
    if name == "number":
        return isinstance(value, (int, float)) and not isinstance(value, bool)
    raise ValueError(f"unsupported type {name}")


def validate(instance, schema, path="$"):
    """Returns a list of error strings (empty when valid)."""
    errors = []
    if "const" in schema and instance != schema["const"]:
        errors.append(f"{path}: expected constant {schema['const']!r}, got {instance!r}")
    if "enum" in schema and instance not in schema["enum"]:
        errors.append(f"{path}: {instance!r} not in {schema['enum']!r}")
    if "type" in schema and not _is_type(instance, schema["type"]):
        errors.append(f"{path}: expected type {schema['type']}, got {type(instance).__name__}")
        return errors
    if isinstance(instance, str):
        if "minLength" in schema and len(instance) < schema["minLength"]:
            errors.append(f"{path}: shorter than {schema['minLength']}")
        if "pattern" in schema and not re.search(schema["pattern"], instance):
            errors.append(f"{path}: {instance!r} does not match {schema['pattern']}")
    if isinstance(instance, (int, float)) and not isinstance(instance, bool):
        if "minimum" in schema and instance < schema["minimum"]:
            errors.append(f"{path}: below minimum {schema['minimum']}")
        if "exclusiveMinimum" in schema and instance <= schema["exclusiveMinimum"]:
            errors.append(f"{path}: not above {schema['exclusiveMinimum']}")
    if isinstance(instance, list):
        if "minItems" in schema and len(instance) < schema["minItems"]:
            errors.append(f"{path}: fewer than {schema['minItems']} items")
        if "items" in schema:
            for k, item in enumerate(instance):
                errors += validate(item, schema["items"], f"{path}[{k}]")
    if isinstance(instance, dict):
        props = schema.get("properties", {})
        for key in schema.get("required", []):
            if key not in instance:
                errors.append(f"{path}: missing required property {key!r}")
        if schema.get("additionalProperties") is False:
            for key in instance:
                if key not in props:
                    errors.append(f"{path}: unexpected property {key!r}")
        for key, sub in props.items():
            if key in instance:
                errors += validate(instance[key], sub, f"{path}.{key}")
    return errors


def load(path):
    with open(path, encoding="utf-8") as handle:
        return json.load(handle)


def _has_nan(value):
    if isinstance(value, float):
        return math.isnan(value)
    if isinstance(value, dict):
        return any(_has_nan(v) for v in value.values())
    if isinstance(value, list):
        return any(_has_nan(v) for v in value)
    return False


def _label(errors_path, document, name):
    """Prefix an error with the case id when it lies inside `cases[i]`."""
    m = re.match(r"\$\.cases\[(\d+)\]", errors_path)
    if m and isinstance(document, dict):
        cases = document.get("cases")
        i = int(m.group(1))
        if isinstance(cases, list) and i < len(cases) and isinstance(cases[i], dict):
            return f"{name} case {cases[i].get('id', i)}"
    return name


def schema_errors(document, schema, name):
    return [f"{_label(e, document, name)}: {e}" for e in validate(document, schema)]


# ------------------------------------------------------------ semantic checks

def vector_errors(document):
    """Checks beyond the schema: unique ids, params complete for the terms, no NaN, kind and expected agree."""
    errors = []
    seen = set()
    for case in document.get("cases", []):
        cid = case.get("id", "?")
        if cid in seen:
            errors.append(f"case {cid}: duplicate id")
        seen.add(cid)
        if _has_nan(case):
            errors.append(f"case {cid}: NaN in the case")
        kind = case.get("input", {}).get("kind")
        for term in case.get("terms", []):
            for name in cm.REQUIRED_PARAMS.get(term, ()):
                if name not in case.get("params", {}):
                    errors.append(f"case {cid}: params missing {name!r} needed by term {term!r}")
        if kind == "crowdLoss":
            for key in ("receiver", "beacon", "agents"):
                if key not in case["input"]:
                    errors.append(f"case {cid}: crowdLoss needs input.{key}")
            if "lossDb" not in case.get("expected", {}):
                errors.append(f"case {cid}: crowdLoss needs expected.lossDb")
        need = {"meanRssi": ("distanceM", "rssiDbm"), "received": ("rssiDbm", "received"), "quantize": ("value", "int")}
        if kind in need:
            inp, exp = need[kind]
            if kind == "meanRssi":
                if "distanceM" not in case["input"]:
                    errors.append(f"case {cid}: meanRssi needs input.distanceM")
                if "rssiDbm" not in case.get("expected", {}):
                    errors.append(f"case {cid}: meanRssi needs expected.rssiDbm")
            else:
                if inp not in case["input"]:
                    errors.append(f"case {cid}: {kind} needs input.{inp}")
                if exp not in case.get("expected", {}):
                    errors.append(f"case {cid}: {kind} needs expected.{exp}")
    return errors


def profile_errors(document):
    errors = []
    ids = set()
    for p in document.get("profiles", []):
        pid = p.get("id", "?")
        if pid in ids:
            errors.append(f"profile {pid}: duplicate id")
        ids.add(pid)
        if p.get("origin") != "simulated":
            errors.append(f"profile {pid}: origin must be 'simulated'")
    return errors


# ------------------------------------------------------------ running

def run_case(case, tolerance):
    """Returns a list of mismatch strings (empty = pass)."""
    inp, exp, p = case["input"], case["expected"], case["params"]
    kind = inp["kind"]
    if kind == "meanRssi":
        got = cm.mean_rssi(inp["distanceM"], p, inp.get("shelfLengthM", 0.0), inp.get("crossings", 0),
                           inp.get("bodyDeltaDeg", 0.0), inp.get("offsetsDb", ()))
        if abs(got - exp["rssiDbm"]) > tolerance:
            return [f"expected {exp['rssiDbm']}, got {got:.6f} (tolerance {tolerance})"]
    elif kind == "received":
        got = cm.is_received(inp["rssiDbm"], p)
        if got != exp["received"]:
            return [f"expected {exp['received']}, got {got}"]
    elif kind == "quantize":
        got = cm.quantize(inp["value"])
        if got != exp["int"]:
            return [f"expected {exp['int']}, got {got}"]
    elif kind == "crowdLoss":
        got = cm.crowd_link_loss(inp["receiver"], inp["beacon"], inp["agents"], p)
        if abs(got - exp["lossDb"]) > tolerance:
            return [f"expected {exp['lossDb']}, got {got:.6f} (tolerance {tolerance})"]
    else:
        return [f"unknown input kind {kind!r}"]
    return []


def check_vector_file(path, name):
    """Schema, semantic checks and all cases of one vector file. Returns (problems, case count)."""
    document = load(path)
    problems = schema_errors(document, load(VECTORS_SCHEMA), name)
    if not problems:
        problems += vector_errors(document)
    if problems:
        return problems, 0
    for case in document["cases"]:
        problems += [f"case {case['id']}: {m}" for m in run_case(case, document["toleranceDb"])]
    return problems, len(document["cases"])


def statistics_errors(document):
    """The crowd entry states an analytic expectation: it must equal the reference computation."""
    errors = []
    for entry in document.get("terms", []):
        if entry.get("term") == "crowd_shadow":
            want = cm.snapshot_blocking_probability(entry["setup"], entry["params"])
            got = entry["checks"][0]["expected"]
            if abs(got - want) > 1e-9:
                errors.append(f"statistics.json crowd_shadow: expected {got}, reference gives {want:.12f}")
    return errors


def check_all():
    problems, count = [], 0
    for path, name in ((VECTORS_PATH, "mean-model.json"), (CROWD_PATH, "crowd-shadow.json")):
        found, n = check_vector_file(path, name)
        problems += found
        count += n
    statistics = load(STATISTICS_PATH)
    problems += schema_errors(statistics, load(STATISTICS_SCHEMA), "statistics.json")
    problems += statistics_errors(statistics)
    profiles = load(PROFILES_PATH)
    problems += schema_errors(profiles, load(PROFILES_SCHEMA), "indooro-channel-profiles.json")
    problems += profile_errors(profiles)
    return problems, count


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.split("\n", 1)[0])
    parser.add_argument("--check", action="store_true", help="validate all files and run all cases")
    parser.add_argument("--case", metavar="ID", help="run one case")
    parser.add_argument("--file", metavar="PATH", help="validate and run one vector file (exit 1 names the case)")
    args = parser.parse_args(argv)
    if args.file:
        problems, count = check_vector_file(args.file, os.path.basename(args.file))
        for line in problems:
            print(line)
        print(f"FAILED: {len(problems)} problem(s)" if problems else f"ok: {count} cases")
        return 1 if problems else 0
    if args.case:
        for path in (VECTORS_PATH, CROWD_PATH):
            vectors = load(path)
            match = [c for c in vectors["cases"] if c["id"] == args.case]
            if match:
                problems = [f"case {args.case}: {m}" for m in run_case(match[0], vectors["toleranceDb"])]
                print("\n".join(problems) if problems else f"case {args.case}: ok")
                return 1 if problems else 0
        print(f"unknown case {args.case}")
        return 1
    if not args.check:
        parser.print_help()
        return 2
    problems, count = check_all()
    for line in problems:
        print(line)
    if problems:
        print(f"FAILED: {len(problems)} problem(s)")
        return 1
    print(f"ok: {count} cases, 0 skipped")
    return 0


if __name__ == "__main__":
    sys.exit(main())
