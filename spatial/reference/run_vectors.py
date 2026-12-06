"""Runs the spatial conformance vectors against the reference implementation.

``python3 -I spatial/reference/run_vectors.py --check``      all cases of all files, exit 1 on any failure
``python3 -I spatial/reference/run_vectors.py --case <id>``  one case, prints a diff on failure

Contains a small JSON Schema validator (draft 2020-12 subset used by vectors.schema.json; no dependency).
"""
from __future__ import annotations

import argparse
import glob
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
VECTOR_DIR = os.path.join(os.path.dirname(HERE), "vectors")
SCHEMA_PATH = os.path.join(VECTOR_DIR, "vectors.schema.json")
sys.path.insert(0, HERE)

from spatial_model import aisle_at, derive  # noqa: E402

COMPARED_KEYS = ("grid", "blockedRows", "components", "entrances", "targets", "aisles")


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
    if name == "null":
        return value is None
    if name == "integer":  # strict: 2.0 is a float and is rejected (expected has no floating-point numbers)
        return isinstance(value, int) and not isinstance(value, bool)
    if name == "number":
        return isinstance(value, (int, float)) and not isinstance(value, bool)
    raise ValueError(f"unsupported type {name}")


def _resolve(ref, root):
    node = root
    for part in ref.lstrip("#/").split("/"):
        node = node[part]
    return node


def validate(instance, schema, root=None, path="$"):
    """Returns a list of error strings (empty when valid). Supports the keywords used by the vector schema."""
    import re
    root = root or schema
    errors = []
    if "$ref" in schema:
        return validate(instance, _resolve(schema["$ref"], root), root, path)
    if "const" in schema and instance != schema["const"]:
        errors.append(f"{path}: expected constant {schema['const']!r}, got {instance!r}")
    if "enum" in schema and instance not in schema["enum"]:
        errors.append(f"{path}: {instance!r} not in {schema['enum']!r}")
    if "type" in schema:
        names = schema["type"] if isinstance(schema["type"], list) else [schema["type"]]
        if not any(_is_type(instance, n) for n in names):
            errors.append(f"{path}: expected type {'/'.join(names)}, got {type(instance).__name__}")
            return errors
    if "oneOf" in schema:
        matching = sum(1 for sub in schema["oneOf"] if not validate(instance, sub, root, path))
        if matching != 1:
            errors.append(f"{path}: matches {matching} of the oneOf alternatives")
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
        if "maxItems" in schema and len(instance) > schema["maxItems"]:
            errors.append(f"{path}: more than {schema['maxItems']} items")
        if "items" in schema:
            for k, item in enumerate(instance):
                errors += validate(item, schema["items"], root, f"{path}[{k}]")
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
                errors += validate(instance[key], sub, root, f"{path}.{key}")
    return errors


# ---------------------------------------------------------------------- running

def load_schema():
    with open(SCHEMA_PATH, encoding="utf-8") as handle:
        return json.load(handle)


def vector_files():
    return sorted(p for p in glob.glob(os.path.join(VECTOR_DIR, "*.json"))
                  if os.path.abspath(p) != SCHEMA_PATH and os.path.basename(p) not in ("reachability.json", "route-order.json"))  # other schemas


def load_vector_file(path):
    with open(path, encoding="utf-8") as handle:
        return json.load(handle)


def schema_errors(path, document, schema=None):
    """Errors of one vector file, each prefixed by file name and (when known) case id."""
    schema = schema or load_schema()
    name = os.path.basename(path)
    errors = []
    for error in validate(document, schema):
        prefix = name
        if error.startswith("$.cases["):
            index = int(error[len("$.cases["):error.index("]")])
            cases = document.get("cases") if isinstance(document, dict) else None
            if isinstance(cases, list) and index < len(cases) and isinstance(cases[index], dict):
                prefix = f"{name} case {cases[index].get('id', index)}"
        errors.append(f"{prefix}: {error}")
    return errors


def run_case(case, params):
    """Returns a list of mismatch strings (empty = pass)."""
    model = derive(case["layout"], params)
    problems = []
    for key in COMPARED_KEYS:
        if model[key] != case["expected"][key]:
            problems.append(f"{key}:\n    expected {json.dumps(case['expected'][key])}\n    actual   {json.dumps(model[key])}")
    for probe in case["expected"].get("aisleAt", []):
        x, y = probe["point"]
        actual = aisle_at(model, x + 0.5, y + 0.5)  # probes are cells; the cell centre is the point
        if actual != probe["aisleId"]:
            problems.append(f"aisleAt {probe['point']}: expected {probe['aisleId']!r}, actual {actual!r}")
    return problems


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="run all cases (default)")
    parser.add_argument("--case", help="run only the case with this id and print its diff")
    args = parser.parse_args(argv)
    schema = load_schema()
    total = passed = hand = 0
    seen = set()
    failures = []
    for path in vector_files():
        document = load_vector_file(path)
        errors = schema_errors(path, document, schema)
        if errors:
            failures += errors
            continue
        for case in document["cases"]:
            if case["id"] in seen:
                failures.append(f"{os.path.basename(path)}: duplicate case id {case['id']}")
                continue
            seen.add(case["id"])
            if args.case and case["id"] != args.case:
                continue
            total += 1
            hand += case["provenance"] == "hand-derived"
            problems = run_case(case, document["params"])
            if problems:
                failures.append(f"{os.path.basename(path)} {case['id']}:\n  " + "\n  ".join(problems))
                print(f"FAIL {case['id']}")
            else:
                passed += 1
                print(f"ok   {case['id']} ({case['provenance']})")
    for failure in failures:
        print(failure)
    print(f"{passed}/{total} cases passed, {hand} hand-derived, {total - hand} reference-generated")
    if args.case and total == 0:
        print(f"no case with id {args.case}")
        return 1
    return 1 if failures or passed != total else 0


if __name__ == "__main__":
    sys.exit(main())
