"""Reine Anonymisierungsschritte fuer Navigationsaufzeichnungen (EP-65, Design D2 bis D7).

Jede Funktion arbeitet auf einer Liste von Zeilen: `dict` fuer eine gueltige JSON-Zeile (Objekt), `str` fuer alles
andere (leer, kein JSON, kein Objekt). Texte bleiben unveraendert, damit die Pruefung sie meldet. Kein Dateizugriff,
nur Standardbibliothek. Die Eingabe wird nie veraendert; jeder Schritt gibt eine neue Liste zurueck.

Reihenfolge im Werkzeug (feste Reihenfolge, Design D2):
    drop_denied_keys, remove_free_text, scan (pseudonymise_scan_ids oder drop_scan_lines), coarsen_session,
    shift_time_to_zero; danach provenance_guard (vorher gegen nachher).

Herkunft (session.schema/origin/source/...) wird von keinem Schritt geschrieben; `provenance_guard` beweist das.
Nichts hier speichert oder gibt eine Zuordnung alt -> neu aus.
"""

from __future__ import annotations

import copy
import math
import random
import re
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Dict, List, Optional, Sequence, Set, Tuple, Union

sys.path.insert(0, str(Path(__file__).resolve().parent))

from check_recording_anonymized import DENIED_KEYS  # noqa: E402
from recording_origin import origin_of_records  # noqa: E402

Line = Union[Dict[str, Any], str]

TIME_DECIMALS = 6
TIME_TOLERANCE = 1e-6
SCAN_ID_SPACE = 65536
DEVICE_FAMILY_RE = re.compile(r"(iPhone|iPad|iPod|arm64|x86_64)")
OS_MAJOR_RE = re.compile(r"iOS [0-9]+")
# Schluessel der Kopfzeile, die ein Schritt aendern darf. Alles andere ist Herkunft oder Kontext.
COARSENABLE_SESSION_KEYS = frozenset({"deviceModel", "os", "receiver"})


@dataclass(frozen=True)
class AnonymiseOptions:
    time: str = "keep"  # "keep" | "relative"
    scan_ids: str = "keep"  # "keep" | "pseudonymise" | "drop"
    coarsen_session: bool = False
    drop_denied_keys: bool = False
    seed: Optional[int] = None


@dataclass
class AnonymiseResult:
    lines: List[str]
    step_counts: Dict[str, int] = field(default_factory=dict)
    dropped_scan: int = 0
    denied_key_counts: Dict[str, int] = field(default_factory=dict)


def _is_number(value: object) -> bool:
    return not isinstance(value, bool) and isinstance(value, (int, float)) and math.isfinite(value)


def _is_int(value: object) -> bool:
    return not isinstance(value, bool) and isinstance(value, int)


# --- Schritt 1: verbotene Schluessel ------------------------------------------------------------------------------

def _strip_denied(node: Any, counts: Dict[str, int]) -> Any:
    if isinstance(node, dict):
        result = {}
        for key, value in node.items():
            if isinstance(key, str) and key.lower() in DENIED_KEYS:
                counts[key] = counts.get(key, 0) + 1
                continue
            result[key] = _strip_denied(value, counts)
        return result
    if isinstance(node, list):
        return [_strip_denied(item, counts) for item in node]
    return node


def drop_denied_keys(lines: Sequence[Line]) -> Tuple[List[Line], Dict[str, int]]:
    """Entfernt jeden Schluessel aus DENIED_KEYS in jeder Tiefe (nie ein Hash). Zaehlt je Schluesselname, nie Werte."""
    counts: Dict[str, int] = {}
    result = [_strip_denied(line, counts) if isinstance(line, dict) else line for line in lines]
    return result, counts


# --- Schritt 2: Freitext (bisheriges Verhalten) -------------------------------------------------------------------

def remove_free_text(lines: Sequence[Line]) -> Tuple[List[Line], int]:
    """layout.shopName entfernen, event.plan[].title durch `stop-<id>` ersetzen. Zaehlt die Aenderungen."""
    count = 0
    result: List[Line] = []
    for line in lines:
        if not isinstance(line, dict):
            result.append(line)
            continue
        obj = copy.deepcopy(line)
        line_type = obj.get("type")
        if line_type == "layout":
            if "shopName" in obj:
                del obj["shopName"]
                count += 1
        elif line_type == "event" and isinstance(obj.get("plan"), list):
            for stop in obj["plan"]:
                if isinstance(stop, dict) and "title" in stop and isinstance(stop.get("id"), str):
                    replacement = f"stop-{stop['id']}"
                    if stop["title"] != replacement:
                        count += 1
                    stop["title"] = replacement
        result.append(obj)
    return result, count


# --- Schritt 3: fremde Beacon-Kennungen -----------------------------------------------------------------------------

def _is_scan(line: Line) -> bool:
    return isinstance(line, dict) and line.get("type") == "scan"


def drop_scan_lines(lines: Sequence[Line]) -> Tuple[List[Line], int]:
    kept = [line for line in lines if not _is_scan(line)]
    return kept, len(lines) - len(kept)


def pseudonymise_scan_ids(lines: Sequence[Line], rng: random.Random) -> Tuple[List[Line], int]:
    """Ersetzt jedes verschiedene (major, minor) durch ein anderes, verschiedenes Paar in 0..65535.

    Gleiches Eingabepaar ergibt innerhalb der Datei gleiches Ausgabepaar. Kein Ausgabepaar ist ein Eingabepaar
    (also nie die Identitaet). Die Zuordnung lebt nur in dieser Funktion und wird nie zurueckgegeben.
    Zeilen mit nicht ganzzahligen Kennungen bleiben fuer die Pruefung unveraendert.
    """
    inputs: Set[Tuple[int, int]] = set()
    for line in lines:
        if _is_scan(line) and _is_int(line.get("major")) and _is_int(line.get("minor")):
            inputs.add((line["major"], line["minor"]))
    if len(inputs) >= SCAN_ID_SPACE * SCAN_ID_SPACE // 2:
        raise ValueError("zu viele verschiedene Beacon-Kennungen fuer die Pseudonymisierung")
    mapping: Dict[Tuple[int, int], Tuple[int, int]] = {}
    used: Set[Tuple[int, int]] = set()
    count = 0
    result: List[Line] = []
    for line in lines:
        if not (_is_scan(line) and _is_int(line.get("major")) and _is_int(line.get("minor"))):
            result.append(line)
            continue
        pair = (line["major"], line["minor"])
        if pair not in mapping:
            while True:
                candidate = (rng.randrange(SCAN_ID_SPACE), rng.randrange(SCAN_ID_SPACE))
                if candidate not in inputs and candidate not in used:
                    break
            used.add(candidate)
            mapping[pair] = candidate
        obj = dict(line)
        obj["major"], obj["minor"] = mapping[pair]
        result.append(obj)
        count += 1
    return result, count


# --- Schritt 4: Sitzungsdetails ---------------------------------------------------------------------------------------

def coarsen_session(lines: Sequence[Line]) -> Tuple[List[Line], int]:
    """deviceModel auf die Familie, os auf die Hauptversion; bei `measured` /3 folgt receiver dem deviceModel.

    Aufnahmen mit Herkunft simulated oder external bleiben unveraendert (dort fehlen die Felder oder sind verboten).
    """
    origin = origin_of_records(line for line in lines if isinstance(line, dict))
    if origin in ("simulated", "external"):
        return list(lines), 0
    count = 0
    result: List[Line] = []
    for line in lines:
        if not (isinstance(line, dict) and line.get("type") == "session"):
            result.append(line)
            continue
        obj = dict(line)
        model = obj.get("deviceModel")
        if isinstance(model, str):
            family = DEVICE_FAMILY_RE.match(model)
            if family:
                obj["deviceModel"] = family.group(1)
        version = obj.get("os")
        if isinstance(version, str):
            major = OS_MAJOR_RE.match(version)
            if major:
                obj["os"] = major.group(0)
        if origin == "measured" and "receiver" in obj and isinstance(obj.get("deviceModel"), str):
            obj["receiver"] = obj["deviceModel"]
        if obj != line:
            count += 1
        result.append(obj)
    return result, count


# --- Schritt 5: Besuchszeit -------------------------------------------------------------------------------------------

def shift_time_to_zero(lines: Sequence[Line]) -> Tuple[List[Line], int]:
    """Zieht das kleinste numerische `t` der obersten Ebene von jedem numerischen `t` ab (6 Nachkommastellen)."""
    numeric = [line["t"] for line in lines if isinstance(line, dict) and _is_number(line.get("t"))]
    if not numeric:
        return list(lines), 0
    t0 = min(numeric)
    count = 0
    result: List[Line] = []
    for line in lines:
        if isinstance(line, dict) and _is_number(line.get("t")):
            obj = dict(line)
            obj["t"] = round(float(line["t"] - t0), TIME_DECIMALS)
            result.append(obj)
            count += 1
        else:
            result.append(line)
    return result, count


# --- Herkunftswaechter ------------------------------------------------------------------------------------------------

def _dicts(lines: Sequence[Line]) -> List[Dict[str, Any]]:
    return [line for line in lines if isinstance(line, dict)]


def _type_counts(lines: Sequence[Line]) -> Dict[str, int]:
    counts: Dict[str, int] = {}
    for line in lines:
        key = line.get("type") if isinstance(line, dict) else None
        name = key if isinstance(key, str) else "(ohne Typ)"
        counts[name] = counts.get(name, 0) + 1
    return counts


def _markers(lines: Sequence[Line]) -> List[object]:
    return [line.get("marker") for line in _dicts(lines) if line.get("type") == "truth" and "marker" in line]


def _sessions(lines: Sequence[Line]) -> List[Dict[str, Any]]:
    return [line for line in _dicts(lines) if line.get("type") == "session"]


def provenance_guard(
    before: Sequence[Line],
    after: Sequence[Line],
    dropped_scan: int = 0,
    strip_denied: bool = False,
    time_relative: bool = False,
) -> List[str]:
    """Gruende, warum `after` die Herkunft von `before` verletzt. Leere Liste: in Ordnung.

    Regeln (Design D5): Zahl der session-Zeilen, Herkunft, jeder session-Schluessel ausser deviceModel/os/receiver
    (und `t` bei `time_relative`, entfernte verbotene Schluessel bei `strip_denied`), Folge der truth.marker,
    Zeilenzahl je Typ (nur `scan` darf um `dropped_scan` abnehmen), bei `time_relative` die Zeitabstaende.
    """
    reasons: List[str] = []
    sessions_before, sessions_after = _sessions(before), _sessions(after)
    if len(sessions_before) != len(sessions_after):
        reasons.append(
            f"Zahl der session-Zeilen geaendert ({len(sessions_before)} -> {len(sessions_after)})"
        )
    origin_before = origin_of_records(_dicts(before))
    origin_after = origin_of_records(_dicts(after))
    declared_before = [head.get("origin", _MISSING) for head in sessions_before]
    declared_after = [head.get("origin", _MISSING) for head in sessions_after]
    if origin_before != origin_after or declared_before != declared_after:
        reasons.append(f"origin changed: {origin_before} -> {origin_after}")
    for head_before, head_after in zip(sessions_before, sessions_after):
        if strip_denied:
            head_before = _strip_denied(head_before, {})
        ignored = set(COARSENABLE_SESSION_KEYS) | ({"t"} if time_relative else set())
        for key in sorted((set(head_before) | set(head_after)) - ignored - {"origin"}):
            if head_before.get(key, _MISSING) != head_after.get(key, _MISSING):
                reasons.append(f"session-Schluessel '{key}' geaendert (Herkunft darf kein Schritt aendern)")
    if _markers(before) != _markers(after):
        reasons.append("Folge der truth.marker geaendert")
    counts_before, counts_after = _type_counts(before), _type_counts(after)
    for name in sorted(set(counts_before) | set(counts_after)):
        expected = counts_before.get(name, 0) - (dropped_scan if name == "scan" else 0)
        if counts_after.get(name, 0) != expected:
            reasons.append(
                f"Zeilenzahl fuer Typ '{name}' geaendert ({counts_before.get(name, 0)} -> {counts_after.get(name, 0)})"
            )
    if time_relative:
        reasons.extend(_spacing_reasons(before, after, dropped_scan))
    return reasons


_MISSING = object()


def _spacing_reasons(before: Sequence[Line], after: Sequence[Line], dropped_scan: int) -> List[str]:
    source = [line for line in before if not (dropped_scan and _is_scan(line))]
    times_before = [line["t"] for line in _dicts(source) if _is_number(line.get("t"))]
    times_after = [line["t"] for line in _dicts(after) if _is_number(line.get("t"))]
    if len(times_before) != len(times_after):
        return ["Abstand der Zeit t nicht pruefbar: Zahl der numerischen t geaendert"]
    for index in range(1, len(times_before)):
        delta_before = times_before[index] - times_before[index - 1]
        delta_after = times_after[index] - times_after[index - 1]
        if abs(delta_before - delta_after) > TIME_TOLERANCE + 1e-9:
            return [f"Abstand der Zeit t zwischen den Zeilen {index} und {index + 1} geaendert"]
    return []
