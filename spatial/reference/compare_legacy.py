"""Compares the reference with the legacy walkable rules over every layout JSON of the repository.

For each tracked JSON file with ``gridSize`` and ``elements`` (or a ``layout`` member holding them) it prints the
number of cells on which the reference differs from the Swift rule (``walkable_cells``) and from the Java
readiness rule (``readiness_walkable_cells``), both as mirrored in ``scripts/beacon-planner/layout.py``.

``python3 -I spatial/reference/compare_legacy.py``  exit 0 always; exit 2 only if the file list or the mirror
module cannot be loaded. Unparseable or unusable files are listed as skipped.
"""
from __future__ import annotations

import importlib.util
import json
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)

from spatial_model import derive  # noqa: E402

PLANNER_LAYOUT = os.path.join(ROOT, "scripts", "beacon-planner", "layout.py")


def load_planner_layout():
    spec = importlib.util.spec_from_file_location("beacon_planner_layout", PLANNER_LAYOUT)
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module  # dataclasses need the module registered while it executes
    spec.loader.exec_module(module)
    return module


def tracked_json_files():
    out = subprocess.run(["git", "-C", ROOT, "ls-files", "-z", "*.json"], check=True, capture_output=True)
    return sorted(p for p in out.stdout.decode("utf-8").split("\0") if p)


def as_layout(document):
    if not isinstance(document, dict):
        return None
    if "gridSize" not in document and isinstance(document.get("layout"), dict):
        document = document["layout"]
    if isinstance(document.get("gridSize"), dict) and isinstance(document.get("elements"), list):
        return document
    return None


def reference_walkable(document):
    model = derive(document)
    return {(i, j) for j, row in enumerate(model["blockedRows"]) for i, ch in enumerate(row) if ch == "."}


def compare(planner, document):
    """Returns (swift_diff, java_diff) cell counts for one layout document."""
    parsed = planner.parse_layout(document)
    reference = reference_walkable(document)
    # The planner grid is int(width) x int(height) as well; cells outside the common grid cannot differ.
    swift = planner.walkable_cells(parsed)
    java = planner.readiness_walkable_cells(parsed)
    return len(reference ^ swift), len(reference ^ java)


def notes(document):
    types = {e.get("type") for e in document["elements"] if isinstance(e, dict)}
    flags = [t for t in ("anchor", "poi") if t in types]
    if any(isinstance(e, dict) and isinstance(e.get("rotation"), (int, float)) and e["rotation"] % 360 != 0
           for e in document["elements"]):
        flags.append("rotated")
    if "boundary" in document:
        flags.append("boundary")
    return ",".join(flags) or "-"


def main() -> int:
    try:
        planner = load_planner_layout()
        files = tracked_json_files()
    except Exception as error:  # noqa: BLE001 - report and exit 2 as documented
        print(f"cannot load inputs: {error}", file=sys.stderr)
        return 2
    print("path gridSize reference-vs-swift reference-vs-java notes")
    compared = skipped = 0
    for path in files:
        try:
            with open(os.path.join(ROOT, path), encoding="utf-8") as handle:
                document = as_layout(json.load(handle))
        except (OSError, ValueError):
            continue  # not JSON we can read: not a layout
        if document is None:
            continue
        grid = document["gridSize"]
        label = f"{grid.get('width')}x{grid.get('height')}"
        try:
            swift_diff, java_diff = compare(planner, document)
        except Exception as error:  # noqa: BLE001 - planner rejects e.g. grids below 1 x 1
            skipped += 1
            print(f"{path} {label} skipped ({type(error).__name__}: {error})")
            continue
        compared += 1
        print(f"{path} {label} {swift_diff} {java_diff} {notes(document)}")
    print(f"compared {compared} layouts, skipped {skipped}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
