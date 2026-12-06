#!/usr/bin/env python3
"""Conformance runner for the recording format `indooro-recording/3` (stdlib only).

Validates JSON Lines files against `recording/schema/indooro-recording-3.schema.json` (one line per validation,
JSON Schema draft 2020-12 subset, see KEYWORDS) plus the file rules of `recording/README.md`, resolves the
origin of a recording, and checks every sample against `recording/schema/samples/expectations.json`.

Usage (repository root):
    python3 -I recording/conformance/run_conformance.py [--check] [--sample NAME]

Without arguments it prints one line per sample (`ok NAME` or `FAIL NAME rule line`). Exit 1 on any failure.
"""

from __future__ import annotations

import argparse
import json
import math
import re
import sys
from pathlib import Path
from typing import Any, Dict, Iterable, List, NamedTuple, Optional, Sequence, Tuple

ROOT = Path(__file__).resolve().parents[1]
SCHEMA_PATH = ROOT / "schema" / "indooro-recording-3.schema.json"
SAMPLES_DIR = ROOT / "schema" / "samples"
EXPECTATIONS_PATH = SAMPLES_DIR / "expectations.json"
ORIGIN_TABLE_PATH = ROOT / "schema" / "origin-resolution.json"

SCHEMA_V2 = "indooro-recording/2"
SCHEMA_V3 = "indooro-recording/3"
DECLARABLE_ORIGINS = ("measured", "external", "simulated")

# Schema keywords this runner implements. Every other keyword (title, description, x-rule, ...) is an annotation.
KEYWORDS = (
    "$ref", "type", "enum", "const", "pattern", "required", "properties", "additionalProperties", "items",
    "minItems", "maxItems", "minimum", "maximum", "exclusiveMinimum", "minLength", "maxLength", "if", "then",
    "allOf", "not",
)


class Violation(NamedTuple):
    rule: str
    message: str


class FileViolation(NamedTuple):
    line: int
    rule: str
    message: str


class UnrecognizedOrigin(ValueError):
    """The session declares an origin value that no reader may guess."""


# ---------------------------------------------------------------------------------------------------------------
# JSON Schema subset
# ---------------------------------------------------------------------------------------------------------------

def _is_number(value: object) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool) and math.isfinite(value)


def _is_integer(value: object) -> bool:
    return isinstance(value, int) and not isinstance(value, bool)


def _type_ok(name: str, value: object) -> bool:
    if name == "object":
        return isinstance(value, dict)
    if name == "array":
        return isinstance(value, list)
    if name == "string":
        return isinstance(value, str)
    if name == "number":
        return _is_number(value)
    if name == "integer":
        return _is_integer(value)
    if name == "boolean":
        return isinstance(value, bool)
    if name == "null":
        return value is None
    raise ValueError(f"unsupported type {name!r}")


def _same(a: object, b: object) -> bool:
    """JSON equality: True != 1."""
    if isinstance(a, bool) or isinstance(b, bool):
        return isinstance(a, bool) and isinstance(b, bool) and a == b
    return a == b


def _pattern_matches(pattern: str, value: str) -> bool:
    if re.search(pattern, value) is None:
        return False
    # Python's `$` also matches before a trailing newline; JSON Schema (ECMA 262) does not.
    if pattern.endswith("$") and not pattern.endswith("\\$") and value.endswith("\n"):
        return re.search(pattern[:-1] + r"\Z", value) is not None
    return True


def _resolve_ref(root: Dict[str, Any], ref: str) -> Dict[str, Any]:
    if not ref.startswith("#/"):
        raise ValueError(f"only local $ref supported: {ref}")
    node: Any = root
    for part in ref[2:].split("/"):
        node = node[part.replace("~1", "/").replace("~0", "~")]
    return node


def validate(root: Dict[str, Any], schema: Any, value: Any, path: str = "") -> List[Violation]:
    """Violations of `value` against `schema`. The rule of a violation is the `x-rule` of the schema object
    that holds the failing keyword, or `<path-in-schema>` when that object has none."""
    if schema is True or schema == {}:
        return []
    if schema is False:
        return [Violation(path or "#", "no value is allowed here")]
    out: List[Violation] = []
    rule = schema.get("x-rule")

    def fail(keyword: str, message: str) -> None:
        out.append(Violation(rule or f"{path}/{keyword}", message))

    if "$ref" in schema:
        out.extend(validate(root, _resolve_ref(root, schema["$ref"]), value, schema["$ref"]))
    if "type" in schema:
        names = schema["type"] if isinstance(schema["type"], list) else [schema["type"]]
        if not any(_type_ok(n, value) for n in names):
            fail("type", f"expected {'/'.join(names)}")
            return out  # the remaining keywords assume the type
    if "const" in schema and not _same(value, schema["const"]):
        fail("const", f"must be {schema['const']!r}")
    if "enum" in schema and not any(_same(value, option) for option in schema["enum"]):
        fail("enum", "value not allowed (allowed: " + ", ".join(repr(o) for o in schema["enum"]) + ")")
    if "not" in schema and not validate(root, schema["not"], value, f"{path}/not"):
        fail("not", "not allowed here")
    if isinstance(value, str):
        if "pattern" in schema and not _pattern_matches(schema["pattern"], value):
            fail("pattern", f"does not match pattern {schema['pattern']}")
        if "minLength" in schema and len(value) < schema["minLength"]:
            fail("minLength", f"shorter than {schema['minLength']}")
        if "maxLength" in schema and len(value) > schema["maxLength"]:
            fail("maxLength", f"longer than {schema['maxLength']}")
    if _is_number(value):
        if "minimum" in schema and value < schema["minimum"]:
            fail("minimum", f"below {schema['minimum']}")
        if "maximum" in schema and value > schema["maximum"]:
            fail("maximum", f"above {schema['maximum']}")
        if "exclusiveMinimum" in schema and value <= schema["exclusiveMinimum"]:
            fail("exclusiveMinimum", f"not above {schema['exclusiveMinimum']}")
    if isinstance(value, list):
        if "minItems" in schema and len(value) < schema["minItems"]:
            fail("minItems", f"fewer than {schema['minItems']} items")
        if "maxItems" in schema and len(value) > schema["maxItems"]:
            fail("maxItems", f"more than {schema['maxItems']} items")
        if "items" in schema:
            for index, item in enumerate(value):
                for v in validate(root, schema["items"], item, f"{path}/items"):
                    out.append(Violation(v.rule, f"[{index}] {v.message}"))
    if isinstance(value, dict):
        for key in schema.get("required", []):
            if key not in value:
                fail("required", f"required key '{key}' missing")
        properties = schema.get("properties", {})
        for key, sub in properties.items():
            if key in value:
                for v in validate(root, sub, value[key], f"{path}/properties/{key}"):
                    out.append(Violation(v.rule, f"{key}: {v.message}"))
        if "additionalProperties" in schema:
            extra = schema["additionalProperties"]
            for key in value:
                if key in properties:
                    continue
                if extra is False:
                    fail("additionalProperties", f"unknown key '{key}'")
                else:
                    for v in validate(root, extra, value[key], f"{path}/additionalProperties"):
                        out.append(Violation(v.rule, f"{key}: {v.message}"))
    if "allOf" in schema:
        for index, sub in enumerate(schema["allOf"]):
            out.extend(validate(root, sub, value, f"{path}/allOf/{index}"))
    if "if" in schema and "then" in schema and not validate(root, schema["if"], value, f"{path}/if"):
        out.extend(validate(root, schema["then"], value, f"{path}/then"))
    return out


def rule_ids(schema: Any) -> List[str]:
    """All `x-rule` ids used in a schema document (sorted, unique)."""
    found = set()

    def walk(node: Any) -> None:
        if isinstance(node, dict):
            if isinstance(node.get("x-rule"), str):
                found.add(node["x-rule"])
            for child in node.values():
                walk(child)
        elif isinstance(node, list):
            for child in node:
                walk(child)

    walk(schema)
    return sorted(found)


def load_schema(path: Path = SCHEMA_PATH) -> Dict[str, Any]:
    return json.loads(path.read_text(encoding="utf-8"))


def validate_line(schema: Dict[str, Any], obj: Any) -> List[Violation]:
    """Violations of one decoded line against the line schema."""
    return validate(schema, schema, obj)


# ---------------------------------------------------------------------------------------------------------------
# File rules
# ---------------------------------------------------------------------------------------------------------------

def _reject_constant(name: str) -> Any:
    raise ValueError(f"non-finite number {name}")


def parse_lines(text: str) -> List[Tuple[int, Any, Optional[str]]]:
    """(line number, decoded object, error) for every non-empty line; error is set when the JSON is invalid."""
    parsed: List[Tuple[int, Any, Optional[str]]] = []
    for number, raw in enumerate(text.split("\n"), start=1):
        if not raw.strip():
            continue
        try:
            parsed.append((number, json.loads(raw, parse_constant=_reject_constant), None))
        except ValueError as error:
            parsed.append((number, None, f"invalid JSON ({error})"))
    return parsed


def check_text(schema: Dict[str, Any], text: str) -> Tuple[List[FileViolation], List[FileViolation]]:
    """(violations, warnings) of a whole file. File rules R1, R2 (and the cross-field and R7 checks) apply to files whose
    first session line has schema `/3`; `/2` files and files without a session keep their legacy shape."""
    lines = parse_lines(text)
    violations: List[FileViolation] = []
    warnings: List[FileViolation] = []
    sessions = [(n, o) for n, o, e in lines if e is None and isinstance(o, dict) and o.get("type") == "session"]
    strict3 = bool(sessions) and sessions[0][1].get("schema") == SCHEMA_V3
    first_number = lines[0][0] if lines else None
    for number, obj, error in lines:
        if error is not None:
            violations.append(FileViolation(number, "R3", error))
            continue
        if not isinstance(obj, dict):
            violations.append(FileViolation(number, "R3", "line is not a JSON object"))
            continue
        for v in validate_line(schema, obj):
            violations.append(FileViolation(number, v.rule, v.message))
    if strict3:
        if sessions[0][0] != first_number:
            violations.append(FileViolation(sessions[0][0], "R1", "the first non-empty line must be the session line"))
        for number, _ in sessions[1:]:
            violations.append(FileViolation(number, "R2", "exactly one session line is allowed"))
        session = sessions[0][1]
        receiver, model = session.get("receiver"), session.get("deviceModel")
        if session.get("origin") == "measured" and receiver is not None and model is not None and receiver != model:
            violations.append(FileViolation(sessions[0][0], "receiver-matches-device",
                                            "receiver must be omitted or equal to deviceModel for origin measured"))
        declared = session.get("beacons")
        if isinstance(declared, list):
            ids = {b.get("id") for b in declared if isinstance(b, dict)}
            for number, obj, error in lines:
                if error is None and isinstance(obj, dict) and obj.get("type") == "measurement":
                    if isinstance(obj.get("beacon"), str) and obj["beacon"] not in ids:
                        warnings.append(FileViolation(number, "R7", f"beacon {obj['beacon']!r} is not in session.beacons"))
    violations.sort(key=lambda v: (v.line, v.rule, v.message))
    return violations, warnings


# ---------------------------------------------------------------------------------------------------------------
# Origin resolution (shared table: recording/schema/origin-resolution.json)
# ---------------------------------------------------------------------------------------------------------------

def resolve_origin(session: Optional[Dict[str, Any]], file_name: Optional[str] = None) -> str:
    """`measured`, `external`, `simulated` or `unknown`. The file name never matters. Raises
    UnrecognizedOrigin for a declared value that is none of the three declarable origins."""
    del file_name  # by design: renamed or nameless input resolves identically
    if not isinstance(session, dict) or session.get("schema") == SCHEMA_V2 or "origin" not in session:
        return "unknown"
    declared = session["origin"]
    if isinstance(declared, str) and declared in DECLARABLE_ORIGINS:
        return declared
    raise UnrecognizedOrigin(f"unrecognized origin {declared!r}")


def run_origin_table(path: Path = ORIGIN_TABLE_PATH) -> List[str]:
    """Failures of the shared origin table (empty when all cases pass)."""
    failures: List[str] = []
    for case in json.loads(path.read_text(encoding="utf-8"))["cases"]:
        session: Optional[Dict[str, Any]] = None
        if case.get("schema") is not None:
            session = {"type": "session", "t": 0, "schema": case["schema"]}
            if "origin" in case and case["origin"] is not None:
                session["origin"] = case["origin"]
        try:
            actual = resolve_origin(session, case.get("fileName"))
        except UnrecognizedOrigin:
            actual = "error"
        if actual != case["expected"]:
            failures.append(f"{case['id']}: expected {case['expected']}, got {actual}")
    return failures


# ---------------------------------------------------------------------------------------------------------------
# Samples
# ---------------------------------------------------------------------------------------------------------------

def summarize(text: str) -> Dict[str, Any]:
    """Summary used in expectations.json: schema, origin, line counts per type, markers, continuous truth."""
    counts: Dict[str, int] = {}
    markers = continuous = 0
    session: Optional[Dict[str, Any]] = None
    for _, obj, error in parse_lines(text):
        if error is not None or not isinstance(obj, dict):
            continue
        kind = obj.get("type")
        counts[kind] = counts.get(kind, 0) + 1
        if kind == "session" and session is None:
            session = obj
        if kind == "truth":
            if obj.get("kind") == "continuous":
                continuous += 1
            else:
                markers += 1
    try:
        origin = resolve_origin(session)
    except UnrecognizedOrigin:
        origin = "error"
    return {"schema": session.get("schema") if session else None, "origin": origin,
            "lines": dict(sorted(counts.items())), "markers": markers, "continuousTruth": continuous}


def sample_files(samples_dir: Path = SAMPLES_DIR) -> Dict[str, Path]:
    """`valid/name` and `invalid/name` (without extension) -> path."""
    found: Dict[str, Path] = {}
    for folder in ("valid", "invalid"):
        for path in sorted((samples_dir / folder).glob("*.jsonl")):
            found[f"{folder}/{path.stem}"] = path
    return found


def check_samples(only: Optional[str] = None) -> Tuple[List[str], List[str]]:
    """(report lines, failure lines). `only` limits the run to samples whose key contains the text."""
    schema = load_schema()
    expectations = json.loads(EXPECTATIONS_PATH.read_text(encoding="utf-8"))
    report: List[str] = []
    failures: List[str] = []
    files = sample_files()
    for key in sorted(set(files) | set(expectations)):
        if only and only not in key:
            continue
        expected = expectations.get(key)
        path = files.get(key)
        if expected is None or path is None:
            failures.append(f"FAIL {key} no-expectation-or-file -")
            continue
        text = path.read_text(encoding="utf-8")
        violations, _ = check_text(schema, text)
        problem: Optional[Tuple[str, int]] = None
        if expected["valid"]:
            if violations:
                problem = (violations[0].rule, violations[0].line)
            elif summarize(text) != expected["summary"]:
                problem = ("summary", 0)
        else:
            hit = next((v for v in violations if v.rule == expected["rule"] and v.line == expected["line"]), None)
            if hit is None:
                problem = (violations[0].rule if violations else "accepted", violations[0].line if violations else 0)
        if problem is None:
            report.append(f"ok {key}")
        else:
            line = f"FAIL {key} {problem[0]} {problem[1]}"
            report.append(line)
            failures.append(line)
    for failure in run_origin_table():
        line = f"FAIL origin-resolution {failure} -"
        report.append(line)
        failures.append(line)
    return report, failures


def main(argv: Optional[Sequence[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Conformance runner for indooro-recording/3")
    parser.add_argument("--check", action="store_true", help="verify all samples (default behaviour; exit 1 on failure)")
    parser.add_argument("--sample", metavar="NAME", help="only samples whose key (valid/NAME or invalid/NAME) contains NAME")
    args = parser.parse_args(argv)
    report, failures = check_samples(args.sample)
    print("\n".join(report))
    if failures:
        print(f"{len(failures)} failure(s)", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
