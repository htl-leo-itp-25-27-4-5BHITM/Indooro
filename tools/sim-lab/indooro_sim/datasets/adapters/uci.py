"""UCI Waldo (`uci-ibeacon-waldo`, design D3): unit = cell label; iPhone 6S, 13 iBeacons, labelled grid cells.

Input `BLE_RSSI_dataset/iBeacon_RSSI_Labeled.csv`, header `location,date,b3001..b3013`, `-200` = not heard. Beacon and cell
coordinates exist only as a picture, so without the sidecar `geometry.json` (`indooro-dataset-geometry/1`, written by a person)
only `fingerprints.csv` and `detection-stats.json` are produced and the warning `W_GEOMETRY_MISSING` is reported (exit 0).
"""
from __future__ import annotations

import csv
import json
import math
from pathlib import Path
from typing import Any, Dict, List

from .. import DatasetError, EXIT_INVALID
from ..convert import Result, Unit, beacon_element, marker_name

NOT_HEARD = -200
LAYOUT_ID = "uci-waldo-1f"
RECEIVER = "iPhone 6S"
GEOMETRY_FILE = "geometry.json"


def labeled_csv(root: Path) -> Path:
    for p in (root / "BLE_RSSI_dataset" / "iBeacon_RSSI_Labeled.csv", root / "iBeacon_RSSI_Labeled.csv"):
        if p.is_file():
            return p
    raise DatasetError("E_FORMAT", "iBeacon_RSSI_Labeled.csv not found", EXIT_INVALID)


def read_labeled(path: Path):
    with open(path, newline="", encoding="utf-8-sig") as f:
        rows = [r for r in csv.reader(f) if r and any(c.strip() for c in r)]
    head = [h.strip() for h in rows[0]]
    if head[:2] != ["location", "date"] or len(head) < 3:
        raise DatasetError("E_FORMAT", "header must start with location,date followed by beacon columns", EXIT_INVALID)
    out = []
    for n, r in enumerate(rows[1:], 2):
        if len(r) != len(head):
            raise DatasetError("E_FORMAT", f"line {n}: {len(r)} columns, header has {len(head)}", EXIT_INVALID)
        try:
            vals = [float(c) for c in r[2:]]
        except ValueError:
            raise DatasetError("E_FORMAT", f"line {n}: RSSI not numeric", EXIT_INVALID)
        if not all(math.isfinite(v) for v in vals):
            raise DatasetError("E_FORMAT", f"line {n}: RSSI not finite", EXIT_INVALID)
        out.append((r[0].strip(), r[1].strip(), vals))
    return head[2:], out


def read_geometry(root: Path):
    p = root / GEOMETRY_FILE
    if not p.is_file():
        return None
    try:
        g = json.loads(p.read_text(encoding="utf-8"))
    except ValueError as e:
        raise DatasetError("E_GEOMETRY", f"geometry.json is not valid JSON: {e}", EXIT_INVALID)
    ok = isinstance(g, dict) and g.get("schema") == "indooro-dataset-geometry/1" and set(g) <= {"schema", "note", "beacons", "cells"}
    for key in ("beacons", "cells"):
        part = g.get(key) if ok else None
        ok = ok and isinstance(part, dict) and part and all(
            isinstance(v, list) and len(v) == 2 and all(isinstance(c, (int, float)) and not isinstance(c, bool) and math.isfinite(c) and c >= 0 for c in v)
            for v in part.values())
    if not ok:
        raise DatasetError("E_GEOMETRY", "geometry.json does not match indooro-dataset-geometry/1", EXIT_INVALID)
    return g


def _fmt(v: float) -> str:
    return "" if v == NOT_HEARD else (str(int(v)) if float(v).is_integer() else repr(v))


def convert(entry: Dict[str, Any], root: Path) -> Result:
    beacons, rows = read_labeled(labeled_csv(root))
    geom = read_geometry(root)
    cells = sorted({r[0] for r in rows})
    units: Dict[str, Unit] = {}
    for label in cells:
        units[label] = Unit(f"cell-{label}", RECEIVER, write_recording=geom is not None)
    per_beacon = {b: [0, 0] for b in beacons}       # rows, detections
    per_cell = {c: [0, 0] for c in cells}           # values, detections
    ordered = sorted(enumerate(rows), key=lambda ir: (ir[1][1], ir[0]))   # date order, file order as tie break
    for _, (label, _date, vals) in ordered:
        u = units[label]
        row: Dict[str, int] = {}
        for b, v in zip(beacons, vals):
            u.add_value(row, b, v, NOT_HEARD)
            per_beacon[b][0] += 1
            per_cell[label][0] += 1
            if b in row:
                per_beacon[b][1] += 1
                per_cell[label][1] += 1
        u.epochs.append((float(len(u.epochs) + 1), row))
    fp = ["location,date," + ",".join(beacons)]
    fp += [f"{loc},{date}," + ",".join(_fmt(v) for v in vals) for loc, date, vals in rows]
    total = sum(v[0] for v in per_beacon.values())
    det = sum(v[1] for v in per_beacon.values())
    stats = {"schema": "indooro-detection-stats/1", "origin": "external", "label": "EXTERNAL REAL DATA, not a measurement by the Indooro team",
             "datasetId": entry["id"], "citation": entry["citation"], "licence": entry["licence"]["id"],
             "rows": len(rows), "values": total, "detectionRate": round(det / total, 6) if total else None,
             "rejectedOutOfRange": sum(u.rejected for u in units.values()),
             "beacons": {b: {"values": v[0], "detections": v[1], "rate": round(v[1] / v[0], 6) if v[0] else None} for b, v in per_beacon.items()},
             "cells": {c: {"values": v[0], "detections": v[1], "rate": round(v[1] / v[0], 6) if v[0] else None} for c, v in per_cell.items()}}
    extra = {"fingerprints.csv": "\n".join(fp) + "\n", "detection-stats.json": json.dumps(stats, indent=1, sort_keys=True) + "\n"}
    warnings: List[str] = []
    if geom is None:
        warnings.append("W_GEOMETRY_MISSING: no geometry.json sidecar (indooro-dataset-geometry/1); only fingerprints.csv and "
                        "detection-stats.json were written")
        return Result(list(units.values()), None, LAYOUT_ID, [], extra, warnings, {"cells": len(cells), "geometry": "missing"})
    known = [c for c in cells if c in geom["cells"]]
    for c in cells:
        if c not in geom["cells"]:
            units[c].write_recording = False
            warnings.append(f"W_CELL_NO_COORDINATE: cell {c} is not in geometry.json")
    for k, c in enumerate(known, 1):
        x, y = geom["cells"][c]
        units[c].truth = (marker_name(k), float(x), float(y))
    decl = [{"id": b, "x": round(float(geom["beacons"][b][0]), 3), "y": round(float(geom["beacons"][b][1]), 3)} for b in beacons if b in geom["beacons"]]
    for b in beacons:
        if b not in geom["beacons"]:
            warnings.append(f"W_BEACON_NO_COORDINATE: beacon {b} is not in geometry.json")
    pts = [p for p in geom["beacons"].values()] + [geom["cells"][c] for c in known]
    size = int(math.ceil(max(max(p) for p in pts))) + 1
    layout = {"shopName": LAYOUT_ID, "gridSize": {"width": size, "height": size},
              "elements": [beacon_element(i, b["id"], i, b["x"], b["y"]) for i, b in enumerate(decl, 1)]}
    notes = {"cells": len(cells), "geometry": "sidecar geometry.json (hand transcription; geometric uncertainty applies)",
             "markerRule": "cells sorted by label, M<index>"}
    return Result([units[c] for c in cells], layout, LAYOUT_ID, decl, extra, warnings, notes)
