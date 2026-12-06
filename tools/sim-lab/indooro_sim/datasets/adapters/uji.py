"""UJI BLE library zone (`uji-ble-db`, design D3): unit = (phone, point), epochs at 1 s in row order.

File names and columns (from the dataset notes, not from any code in the archive): `data/rss/lib_rss.csv` (rows x beacons,
100 = not heard), `lib_crd.csv` (x, y in metres), `lib_ids.csv` (8-digit id: first digit = phone, third digit = campaign;
the decoding is NOT verified by the dataset notes), `data/dep/lib.csv` (`id,x,y`), `data/obs/lib.csv` (`id,x,y,type`, type 1 =
shelf). Campaign `3` = calibration role, campaign `2` = evaluation role.
"""
from __future__ import annotations

import csv
import math
from pathlib import Path
from typing import Any, Dict, List, Tuple

import numpy as np

from .. import DatasetError, EXIT_INVALID
from ..convert import Result, Unit, beacon_element, marker_name

NOT_HEARD = 100
PHONES = {"1": "Galaxy A5 (2017)", "2": "bq Aquaris X5 Plus", "3": "Galaxy S6"}
ROLES = {"3": "calibration", "2": "evaluation"}
LAYOUT_ID = "uji-lib"


def _rows(path: Path, header: bool) -> List[List[str]]:
    try:
        with open(path, newline="", encoding="utf-8-sig") as f:
            rows = [r for r in csv.reader(f) if r and any(c.strip() for c in r)]
    except OSError as e:
        raise DatasetError("E_FORMAT", f"cannot read {path.name}: {e}", EXIT_INVALID)
    return rows[1:] if header else rows


def _num(s: str, where: str) -> float:
    try:
        v = float(s)
    except ValueError:
        raise DatasetError("E_FORMAT", f"{where}: not a number: {s!r}", EXIT_INVALID)
    if not math.isfinite(v):
        raise DatasetError("E_FORMAT", f"{where}: not finite", EXIT_INVALID)
    return v


def _key(v: str):
    return (0, int(v)) if v.strip().lstrip("-").isdigit() else (1, v)


def read_raw(data: Path) -> Dict[str, Any]:
    """Strict CSV reading of the library zone. `data` is the dataset's `data` directory."""
    rss = np.array([[_num(c, "lib_rss.csv") for c in r] for r in _rows(data / "rss" / "lib_rss.csv", False)], dtype=float)
    crd = np.array([[_num(c, "lib_crd.csv") for c in r[:2]] for r in _rows(data / "rss" / "lib_crd.csv", False)], dtype=float)
    ids = [r[0].strip() for r in _rows(data / "rss" / "lib_ids.csv", False)]
    dep = [(r[0].strip(), _num(r[1], "dep"), _num(r[2], "dep")) for r in _rows(data / "dep" / "lib.csv", True)]
    obs: Dict[str, Dict[str, Any]] = {}
    for r in _rows(data / "obs" / "lib.csv", True):
        o = obs.setdefault(r[0].strip(), {"x": [], "y": [], "type": int(_num(r[3], "obs type"))})
        o["x"].append(_num(r[1], "obs")); o["y"].append(_num(r[2], "obs"))
    if not (len(rss) == len(crd) == len(ids)) or rss.ndim != 2 or rss.shape[1] != len(dep):
        raise DatasetError("E_FORMAT", f"inconsistent shapes: rss {rss.shape}, crd {crd.shape}, ids {len(ids)}, beacons {len(dep)}", EXIT_INVALID)
    for i in ids:
        if len(i) < 3 or not i.isdigit() or i[0] not in PHONES:
            raise DatasetError("E_FORMAT", f"fingerprint id {i!r} cannot be decoded (phone digit 1-3, campaign digit)", EXIT_INVALID)
    rects = [(min(o["x"]), min(o["y"]), max(o["x"]), max(o["y"]), o["type"]) for _, o in sorted(obs.items(), key=lambda kv: _key(kv[0]))]
    return {"rss": rss, "crd": crd, "ids": ids, "dep": dep, "rects": rects}


def beacon_name(dep_id: str, j: int) -> str:
    return f"UJI{int(dep_id):02d}" if dep_id.isdigit() else f"UJI{j + 1:02d}"


def build_layout(raw: Dict[str, Any]) -> Tuple[dict, List[dict], List[dict]]:
    """Layout JSON, declared beacons and the per-shelf rasterisation fidelity."""
    from ... import spatial
    pts = [(x, y) for _, x, y in raw["dep"]] + [(r[0], r[1]) for r in raw["rects"]] + [(r[2], r[3]) for r in raw["rects"]]
    if min(min(p) for p in pts) < 0 or np.min(raw["crd"]) < 0:
        raise DatasetError("E_FORMAT", "negative coordinates are not supported by the layout frame", EXIT_INVALID)
    top = max(max(p) for p in pts + [tuple(c) for c in raw["crd"]])
    size = int(math.ceil(top)) + 1
    elements: List[dict] = []
    for k, (x0, y0, x1, y1, typ) in enumerate(raw["rects"]):
        elements.append({"id": k + 1, "type": "shelf" if typ == 1 else "wall", "x": round(x0, 3), "y": round(y0, 3),
                         "width": round(x1 - x0, 3), "height": round(y1 - y0, 3)})
    beacons: List[dict] = []
    for j, (did, x, y) in enumerate(raw["dep"]):
        name = beacon_name(did, j)
        elements.append(beacon_element(len(raw["rects"]) + j + 1, name, j + 1, x, y))
        beacons.append({"id": name, "x": round(x, 3), "y": round(y, 3)})
    layout = {"shopName": LAYOUT_ID, "gridSize": {"width": size, "height": size}, "elements": elements}
    model = spatial.build(layout)
    fid = []
    for k, (x0, y0, x1, y1, typ) in enumerate(raw["rects"]):
        if typ != 1:
            continue
        area = (x1 - x0) * (y1 - y0)
        ys, xs = np.nonzero(model.obstacle_id == k)
        cov = 0.0
        for cx, cy in zip(xs.tolist(), ys.tolist()):
            cov += max(0.0, min(x1, cx + 1) - max(x0, cx)) * max(0.0, min(y1, cy + 1) - max(y0, cy))
        share = 1.0 if area <= 0 else min(1.0, cov / area)                    # share of the shelf area inside the 1 m raster
        union = area + len(xs) - cov
        iou = 1.0 if union <= 0 else min(1.0, cov / union)                    # also penalises raster cells outside the shelf
        fid.append({"shelf": k + 1, "widthM": round(x1 - x0, 3), "heightM": round(y1 - y0, 3), "rasterShare": round(share, 3),
                    "rasterIoU": round(iou, 3), "flag": "below 0.8" if min(share, iou) < 0.8 else ""})
    return layout, beacons, fid


def convert(entry: Dict[str, Any], root: Path) -> Result:
    raw = read_raw(root / "data")
    layout, beacons, fid = build_layout(raw)
    names = [b["id"] for b in beacons]
    point_index: Dict[Tuple[str, float, float], int] = {}
    units: Dict[Tuple[str, int], Unit] = {}
    warnings: List[str] = []
    for i, (fid_s, (x, y)) in enumerate(zip(raw["ids"], raw["crd"])):
        phone, camp = fid_s[0], fid_s[2]
        pkey = (camp, float(x), float(y))
        idx = point_index.setdefault(pkey, len(point_index) + 1)
        u = units.get((phone, idx))
        if u is None:
            u = Unit(f"p{phone}-c{camp}-{marker_name(idx)}", PHONES[phone], role=ROLES.get(camp),
                     truth=(marker_name(idx), float(x), float(y)))
            if camp not in ROLES:
                warnings.append(f"W_CAMPAIGN_UNKNOWN: campaign digit {camp} has no role")
            units[(phone, idx)] = u
        row: Dict[str, int] = {}
        for j, v in enumerate(raw["rss"][i]):
            u.add_value(row, names[j], None if v == NOT_HEARD else float(v), None)
        u.epochs.append((float(len(u.epochs) + 1), row))
    ordered = [units[k] for k in sorted(units, key=lambda k: (k[1], k[0]))]
    notes = {"points": len(point_index), "units": len(ordered), "epochSpacingS": 1.0,
             "rasterisationFidelity": fid, "roleRule": "campaign 3 = calibration, campaign 2 = evaluation",
             "idDecoding": "phone = first digit, campaign = third digit; not verified by the dataset notes"}
    return Result(ordered, layout, LAYOUT_ID, beacons, warnings=sorted(set(warnings)), notes=notes)
