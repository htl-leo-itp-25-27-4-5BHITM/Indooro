"""Shared conversion glue (design D3): recordings `indooro-recording/3` with `origin: external`, layouts, reports.

Output is deterministic (sorted keys, 3-decimal numbers, LF, no absolute paths, no clock) and written below
`research-data/converted/<id>/` by default, which is git-ignored. Values outside -110..-30 dBm are never written; they are
counted per unit. The dataset's receiver model goes into `receiver`; no device or person identifier is written.
"""
from __future__ import annotations

import json
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Dict, List, Optional, Sequence, Tuple

from . import DatasetError, EXIT_INVALID, fetch, registry
from .. import __version__
from ..recording import SCHEMA, canonical, dump_line, order_lines
from ..scenario import PROJECT_UUID

CONVERTER = f"indooro-sim-lab-{__version__}"
RSSI_MIN, RSSI_MAX = -110, -30
REPO_ROOT = registry.SIMLAB_ROOT.parents[1]
DEFAULT_DATA_ROOT = REPO_ROOT / "research-data" / "external"
DEFAULT_OUT_ROOT = REPO_ROOT / "research-data" / "converted"
LABEL = "EXTERNAL REAL DATA, not a measurement by the Indooro team"


@dataclass
class Unit:
    name: str
    receiver: str
    epochs: List[Tuple[float, Dict[str, int]]] = field(default_factory=list)   # (t seconds, {beacon: rssi})
    truth: Optional[Tuple[str, float, float]] = None                            # (marker, x, y), written at the first epoch
    role: Optional[str] = None
    rejected: int = 0                                                           # values outside -110..-30 dBm, never written
    not_heard: int = 0
    write_recording: bool = True
    beacons: Optional[List[dict]] = None                                        # declared beacons of this unit (default: the dataset's)

    def add_value(self, row: Dict[str, int], beacon: str, value: Optional[float], not_heard_value: Optional[float]) -> None:
        if value is None or (not_heard_value is not None and value == not_heard_value):
            self.not_heard += 1
        elif RSSI_MIN <= value <= RSSI_MAX:
            row[beacon] = int(round(value))
        else:
            self.rejected += 1


@dataclass
class Result:
    units: List[Unit]
    layout: Optional[dict]
    layout_id: str
    beacons: List[dict]                       # declared beacons for the session line: {id, x, y}
    extra_files: Dict[str, str] = field(default_factory=dict)
    warnings: List[str] = field(default_factory=list)
    notes: Dict[str, Any] = field(default_factory=dict)


def marker_name(index: int) -> str:
    if not 1 <= index <= 999:
        raise DatasetError("E_TOO_MANY_POINTS", f"marker index {index} does not fit ^M[0-9]{{1,3}}$", EXIT_INVALID)
    return f"M{index}"


def archive_sha(entry: Dict[str, Any]) -> Optional[str]:
    for d in entry["downloads"]:
        if d["kind"] == "archive" and d.get("sha256"):
            return d["sha256"]
    return None


def session_line(entry: Dict[str, Any], unit: Unit, layout_id: str, beacons: Sequence[dict]) -> dict:
    beacons = unit.beacons if unit.beacons is not None else beacons
    source = {"kind": "dataset", "datasetId": entry["id"], "doi": entry["doi"], "licence": entry["licence"]["id"],
              "citation": entry["citation"], "url": entry["recordUrl"], "converter": CONVERTER}
    sha = archive_sha(entry)
    if sha:
        source["archiveSha256"] = sha
    line = {"type": "session", "t": 0.0, "schema": SCHEMA, "origin": "external", "receiver": unit.receiver,
            "source": source, "environment": {"layoutId": layout_id, "beaconCount": len(beacons)},
            "beacons": [dict(b) for b in beacons]}
    if unit.role:
        line["role"] = unit.role
    return line


def recording_text(entry: Dict[str, Any], unit: Unit, layout_id: str, beacons: Sequence[dict]) -> str:
    body: List[dict] = []
    for k, (t, row) in enumerate(unit.epochs):
        if k == 0 and unit.truth is not None:
            m, x, y = unit.truth
            body.append({"type": "truth", "t": t, "x": x, "y": y, "marker": m, "kind": "marker"})
        for beacon in sorted(row):
            body.append({"type": "measurement", "t": t, "source": "rssi", "beacon": beacon, "rssi": row[beacon]})
    if not unit.epochs and unit.truth is not None:
        m, x, y = unit.truth
        body.append({"type": "truth", "t": 0.0, "x": x, "y": y, "marker": m, "kind": "marker"})
    lines = [session_line(entry, unit, layout_id, beacons), {"type": "layout", "t": 0.0, "layoutId": layout_id, "revision": 1}]
    lines += order_lines(body)
    return "\n".join(dump_line(l) for l in lines) + "\n"


def layout_text(layout: dict) -> str:
    return json.dumps(layout, sort_keys=True, indent=1, ensure_ascii=True) + "\n"


def report_json(entry: Dict[str, Any], res: Result) -> dict:
    units = [{"unit": u.name, "role": u.role, "receiver": u.receiver, "epochs": len(u.epochs),
              "measurements": sum(len(r) for _, r in u.epochs), "notHeard": u.not_heard,
              "rejectedOutOfRange": u.rejected, "recording": u.write_recording} for u in res.units]
    return {"schema": "indooro-conversion-report/1", "origin": "external", "label": LABEL, "converter": CONVERTER,
            "dataset": {"id": entry["id"], "doi": entry["doi"], "licence": entry["licence"]["id"], "citation": entry["citation"],
                        "receiver": entry["receiver"], "beaconHardware": entry["beaconHardware"], "motion": entry["motion"],
                        "groundTruth": entry["groundTruth"], "sourceType": entry["sourceType"], "capabilities": entry["capabilities"],
                        "mappingLimits": entry["mappingLimits"]},
            "totals": {"units": len(units), "recordings": sum(1 for u in units if u["recording"]),
                       "measurements": sum(u["measurements"] for u in units),
                       "rejectedOutOfRange": sum(u["rejectedOutOfRange"] for u in units)},
            "units": units, "warnings": sorted(res.warnings), "notes": res.notes}


def report_markdown(rep: dict) -> str:
    d = rep["dataset"]
    lines = [f"# Conversion report: {d['id']}", "", f"**{rep['label']}.** Origin `external`.", "",
             f"- Citation: {d['citation']}", f"- Licence: {d['licence']}", f"- DOI: {d['doi']}", f"- Converter: {rep['converter']}",
             f"- Receiver: {d['receiver']}", f"- Transmitters: {d['beaconHardware']}", f"- Motion: {d['motion']}; ground truth: {d['groundTruth']}",
             f"- Source type in the recordings: `{d['sourceType']}`", "", "## Mapping limits", ""]
    lines += [f"- {m}" for m in d["mappingLimits"]]
    t = rep["totals"]
    lines += ["", "## Totals", "", f"- units: {t['units']}, recordings written: {t['recordings']}, measurement lines: {t['measurements']}",
              f"- values outside -110..-30 dBm (not written): {t['rejectedOutOfRange']}"]
    if rep["warnings"]:
        lines += ["", "## Warnings", ""] + [f"- {w}" for w in rep["warnings"]]
    if rep["notes"]:
        lines += ["", "## Notes", "", "```json", json.dumps(rep["notes"], indent=1, sort_keys=True), "```"]
    lines += ["", "## Units", "", "| unit | role | epochs | measurements | not heard | rejected |", "|---|---|---|---|---|---|"]
    for u in rep["units"]:
        lines.append(f"| {u['unit']} | {u['role'] or '-'} | {u['epochs']} | {u['measurements']} | {u['notHeard']} | {u['rejectedOutOfRange']} |")
    lines += ["", f"Every figure or table derived from these files must print the citation and the licence above ({d['licence']}).", ""]
    return "\n".join(lines)


def write_result(entry: Dict[str, Any], res: Result, out: Path) -> List[str]:
    out.mkdir(parents=True, exist_ok=True)
    names: List[str] = []
    for u in res.units:
        if u.write_recording:
            name = f"{u.name}.jsonl"
            (out / name).write_text(recording_text(entry, u, res.layout_id, res.beacons), encoding="utf-8", newline="\n")
            names.append(name)
    if res.layout is not None and any(u.write_recording for u in res.units):
        (out / f"{entry['id']}.layout.json").write_text(layout_text(res.layout), encoding="utf-8", newline="\n")
        names.append(f"{entry['id']}.layout.json")
    for fname, text in sorted(res.extra_files.items()):
        (out / fname).write_text(text, encoding="utf-8", newline="\n")
        names.append(fname)
    rep = report_json(entry, res)
    (out / "conversion-report.json").write_text(json.dumps(rep, indent=1, sort_keys=True) + "\n", encoding="utf-8", newline="\n")
    (out / "conversion-report.md").write_text(report_markdown(rep), encoding="utf-8", newline="\n")
    return names + ["conversion-report.json", "conversion-report.md"]


def beacon_element(eid: int, beacon_id: str, minor: int, x: float, y: float) -> dict:
    return {"id": eid, "type": "beacon", "beaconId": beacon_id, "beaconUUID": PROJECT_UUID, "beaconMajor": 1,
            "beaconMinor": minor, "x": round(x, 3), "y": round(y, 3)}


def run(dataset_id: str, data_root: Optional[Path] = None, out: Optional[Path] = None, *,
        reg: Optional[Dict[str, Any]] = None, allow_unpinned: bool = False, skip_verify: bool = False) -> Tuple[List[str], Result]:
    from .adapters import ADAPTERS
    entry = registry.get(dataset_id, reg)
    root = Path(data_root or DEFAULT_DATA_ROOT) / dataset_id
    if not skip_verify:
        info = fetch.verify(entry, root, allow_unpinned)
        warnings = list(info["warnings"])
    else:
        warnings = []
    res = ADAPTERS[dataset_id](entry, root)
    res.warnings = warnings + res.warnings
    names = write_result(entry, res, Path(out) if out else DEFAULT_OUT_ROOT / dataset_id)
    return names, res
