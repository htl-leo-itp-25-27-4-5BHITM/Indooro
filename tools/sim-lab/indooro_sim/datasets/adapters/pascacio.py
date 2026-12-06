"""Pascacio et al. Subset A (`pascacio-ble-range`, design D3): unit = (receiver, transmitter minor, distance).

Input: `Processed-Data/Subset-A/**/ReceiverDev0N/MeasurementsBLE.csv`, no header: `TestID, Timestamp(s), RSSI(dBm), Major, Minor,
GT_x, GT_y`; in Subset A `GT_x` is the transmitter-receiver distance in metres. The TestID encoding is not decoded and no
archive script is read: units are grouped by (receiver, Minor, GT_x). The geometry is CONSTRUCTED (a corridor; the transmitter is
one beacon element at x = 0.5 m, truth at 0.5 + distance), so this dataset is refused by the static-point benchmark.
"""
from __future__ import annotations

import csv
import math
import re
from pathlib import Path
from typing import Any, Dict, List, Tuple

from .. import DatasetError, EXIT_INVALID
from ..convert import Result, Unit, beacon_element, marker_name

LAYOUT_ID = "pascacio-corridor"
RECEIVERS = {1: "Galaxy S8", 2: "Lenovo Yoga Book", 3: "Galaxy A7 Duos", 4: "Galaxy S6", 5: "Honor 20 Lite", 6: "Galaxy A5"}
TX_X, TX_Y = 0.5, 2.0
GRID = (14, 4)


def find_files(root: Path) -> List[Tuple[int, Path]]:
    out = []
    for p in sorted((root / "Processed-Data" / "Subset-A").rglob("MeasurementsBLE.csv")):
        m = re.search(r"ReceiverDev0*(\d+)", p.as_posix())
        if m:
            out.append((int(m.group(1)), p))
    if not out:
        raise DatasetError("E_FORMAT", "no Processed-Data/Subset-A/**/ReceiverDev0N/MeasurementsBLE.csv found", EXIT_INVALID)
    return out


def read_messages(root: Path) -> List[Dict[str, Any]]:
    """All messages as dicts {dev, t, rssi, minor, dist}; strict parsing, rows with a wrong column count are an error."""
    msgs = []
    for dev, p in find_files(root):
        with open(p, newline="", encoding="utf-8-sig") as f:
            for n, r in enumerate(csv.reader(f), 1):
                if not r or not any(c.strip() for c in r):
                    continue
                if len(r) < 7:
                    raise DatasetError("E_FORMAT", f"{p.name} line {n}: expected 7 columns", EXIT_INVALID)
                try:
                    t, rssi, minor, dist = float(r[1]), float(r[2]), int(float(r[4])), float(r[5])
                except ValueError:
                    raise DatasetError("E_FORMAT", f"{p.name} line {n}: not numeric", EXIT_INVALID)
                if not all(math.isfinite(v) for v in (t, rssi, dist)):
                    raise DatasetError("E_FORMAT", f"{p.name} line {n}: not finite", EXIT_INVALID)
                msgs.append({"dev": dev, "t": t, "rssi": rssi, "minor": minor, "dist": dist})
    return msgs


def convert(entry: Dict[str, Any], root: Path) -> Result:
    groups: Dict[Tuple[int, int, float], List[Dict[str, Any]]] = {}
    for m in read_messages(root):
        groups.setdefault((m["dev"], m["minor"], m["dist"]), []).append(m)
    units: List[Unit] = []
    for k, (dev, minor, dist) in enumerate(sorted(groups), 1):
        msgs = sorted(groups[(dev, minor, dist)], key=lambda m: m["t"])
        t0 = msgs[0]["t"]
        beacon = f"PB{minor}"
        u = Unit(f"dev{dev:02d}-tx{minor}-d{dist:g}m", RECEIVERS.get(dev, f"Android receiver {dev}"),
                 truth=(marker_name(k), TX_X + dist, TX_Y), beacons=[{"id": beacon, "x": TX_X, "y": TX_Y}])
        for m in msgs:
            row: Dict[str, int] = {}
            u.add_value(row, beacon, m["rssi"], None)
            u.epochs.append((m["t"] - t0 + 1.0, row))
        units.append(u)
    minors = sorted({k[1] for k in groups})
    beacons = [{"id": f"PB{mi}", "x": TX_X, "y": TX_Y} for mi in minors]
    layout = {"shopName": LAYOUT_ID, "gridSize": {"width": GRID[0], "height": GRID[1]},
              "elements": [beacon_element(k, f"PB{mi}", mi, TX_X, TX_Y) for k, mi in enumerate(minors, 1)]}
    notes = {"geometry": "constructed corridor 14 x 4 m, transmitter at x = 0.5 m, truth = 0.5 + distance", "units": len(units),
             "transmitters": minors, "unitGrouping": "(receiver, minor, distance); TestID not decoded",
             "capabilitiesPositioning": False}
    return Result(units, layout, LAYOUT_ID, beacons, notes=notes)
