#!/usr/bin/env python3
"""Anonymisierungspruefung fuer Navigationsaufzeichnungen (JSON Lines).

Prueft jede Zeile gegen eine feste Whitelist aus Zeilentypen, Schluesseln und
Wertformen. Verboten sind Geraete-, Personen- und Netzkennungen sowie Freitext.
Freitext (layout.shopName, event.plan[].title) ist nur mit --allow-free-text
erlaubt; anonymize_recording.py entfernt bzw. ersetzt ihn vorher.

Task 4.5 (openspec/changes/establish-pilot-field-measurement). Erweitert um `indooro-recording/3`
(Herkunft, Quelle, Empfaenger; openspec/changes/archive/2026-12-12-extend-recording-format-provenance, normativ: recording/README.md).

Aufruf (Repo-Wurzel):
    python -I scripts/field/check_recording_anonymized.py [--allow-uuid UUID] [--allow-free-text] FILE...

Exit: 0 alles in Ordnung, 1 mindestens ein Verstoss, 2 Datei nicht lesbar.
"""

from __future__ import annotations

import argparse
import json
import math
import re
import sys
from collections import namedtuple
from pathlib import Path
from typing import Callable, Dict, FrozenSet, Iterable, List, Optional, Sequence, Set, Tuple

Violation = namedtuple("Violation", "line reason")

# Projekt-UUID aus BEACON_STANDARD.md (Abschnitt 1). Beacon-UUIDs sind keine Geraetekennung.
DEFAULT_ALLOWED_UUIDS: Tuple[str, ...] = ("B5CAA23B-BB89-4040-99D2-FCED3EA4A62B",)

IDENTIFIER_RE = re.compile(r"^[A-Za-z0-9_.:\-]{1,64}$")
ANONYMIZED_TITLE_RE = re.compile(r"^stop-[A-Za-z0-9_.:\-]+$")
UUID_HYPHENATED_RE = re.compile(
    r"[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}"
)
UUID_BARE_RE = re.compile(r"^[0-9A-Fa-f]{32}$")

# Schluessel, die unabhaengig von der Whitelist eine eigene, klare Meldung bekommen.
DENIED_KEYS: FrozenSet[str] = frozenset({
    "devicename", "device", "name", "model", "identifierforvendor", "idfv", "udid",
    "ip", "host", "hostname", "user", "username", "email", "uuid", "machine",
})

LINE_TYPES: FrozenSet[str] = frozenset({
    "measurement", "layout", "event", "truth", "step", "heading", "scan", "session", "sync", "shadow",
})
PROXIMITY_VALUES: FrozenSet[str] = frozenset({"immediate", "near", "far", "unknown"})
EVENT_KINDS: FrozenSet[str] = frozenset({
    "startTour", "stopDone", "stopSkipped", "listChanged", "replan", "routeModeToggled",
    "calibrate", "stopTour", "setTarget", "clearTarget",
})

# indooro-recording/2: session (genau eine Kopfzeile), sync, truth.marker. Keine Freitextfelder.
# indooro-recording/3 (SESSION_SCHEMA_V3): zusaetzlich origin, receiver, environment, beacons, source.
SESSION_SCHEMA = "indooro-recording/2"
SESSION_SCHEMA_V3 = "indooro-recording/3"
SESSION_SCHEMAS: FrozenSet[str] = frozenset({SESSION_SCHEMA, SESSION_SCHEMA_V3})
SESSION_SCENARIOS: FrozenSet[str] = frozenset({"S1", "S2", "S3", "S4"})
SESSION_ROLES: FrozenSet[str] = frozenset({"calibration", "evaluation", "exploration"})
SESSION_ORIGINS: FrozenSet[str] = frozenset({"measured", "external", "simulated"})
SHADOW_STATUS: FrozenSet[str] = frozenset({
    "none", "stopped", "warmingUp", "searching", "lowConfidence", "tracking", "manual",
})
TRUTH_KINDS: FrozenSet[str] = frozenset({"marker", "continuous"})
RECEIVER_RE = re.compile(r"[A-Za-z0-9 ,._:()/+-]{1,64}")
SHA256_RE = re.compile(r"[0-9a-f]{64}")
DOI_RE = re.compile(r"10\.[0-9]{4,9}/[!-~]+")
SOURCE_URL_RE = re.compile(r"https://[!-?A-~]{1,192}")
SOURCE_VERSION_RE = re.compile(r"[A-Za-z0-9_.:+-]{1,32}")
SOURCE_CONVERTER_RE = re.compile(r"[A-Za-z0-9_.:+-]{1,64}")
SOURCE_LICENCE_RE = re.compile(r"[A-Za-z0-9_.:-]{1,32}")
CITATION_RE = re.compile(r"[^\x00-\x1f\x7f]{1,400}")
IDENTIFIER_BODY_RE = re.compile(r"[A-Za-z0-9_.:-]{1,64}")
MARKER_RE = re.compile(r"M[0-9]{1,3}")
SYNC_LABEL_RE = re.compile(r"sync-[0-9]{1,4}")
SESSION_APP_RE = re.compile(r"[0-9A-Za-z .()_-]{1,32}")
SESSION_DEVICE_MODEL_RE = re.compile(r"(iPhone|iPad|iPod|arm64|x86_64)[0-9,_A-Za-z]*")
SESSION_OS_RE = re.compile(r"iOS [0-9.]{1,16}")
SESSION_DEVICE_MODEL_MAX = 32

Validator = Callable[[str, object, "Context"], List[str]]


class Context:
    """Pruefkontext je Datei: erlaubte UUIDs (normalisiert) und Freitext-Schalter."""

    def __init__(self, allowed_uuids: Iterable[str], allow_free_text: bool) -> None:
        self.allowed: FrozenSet[str] = frozenset(normalize_uuid(value) for value in allowed_uuids)
        self.allow_free_text = allow_free_text


def normalize_uuid(value: str) -> str:
    """UUID ohne Bindestriche, kleingeschrieben. Vergleichsform fuer die Allow-Liste."""
    return value.replace("-", "").lower()


def is_uuid_shaped(value: str) -> bool:
    return UUID_BARE_RE.match(value) is not None or UUID_HYPHENATED_RE.fullmatch(value) is not None


def _uuid_reasons(name: str, value: str, ctx: Context) -> List[str]:
    candidates = [match.group(0) for match in UUID_HYPHENATED_RE.finditer(value)]
    if UUID_BARE_RE.match(value):
        candidates.append(value)
    reasons = []
    for candidate in candidates:
        if normalize_uuid(candidate) not in ctx.allowed:
            reasons.append(
                f"UUID-aehnlicher Wert in '{name}' ist nicht erlaubt (Geraetekennung?); "
                "Beacon-UUIDs nur mit --allow-uuid"
            )
            break
    return reasons


def _v_number(name: str, value: object, ctx: Context) -> List[str]:
    if isinstance(value, bool) or not isinstance(value, (int, float)) or not math.isfinite(value):
        return [f"Feld '{name}' ist keine endliche Zahl"]
    return []


def _v_int(name: str, value: object, ctx: Context) -> List[str]:
    if isinstance(value, bool) or not isinstance(value, int):
        return [f"Feld '{name}' ist keine ganze Zahl"]
    return []


def _v_bool(name: str, value: object, ctx: Context) -> List[str]:
    if not isinstance(value, bool):
        return [f"Feld '{name}' ist kein Wahrheitswert"]
    return []


def _enum(values: FrozenSet[str]) -> Validator:
    def validate(name: str, value: object, ctx: Context) -> List[str]:
        if not isinstance(value, str) or value not in values:
            return [f"Feld '{name}' hat einen unzulaessigen Wert (erlaubt: {', '.join(sorted(values))})"]
        return []
    return validate


def _pattern(pattern: "re.Pattern[str]", description: str, max_length: Optional[int] = None) -> Validator:
    """Text, der das Muster vollstaendig erfuellt (fullmatch, kein Zeilenende am Schluss)."""
    def validate(name: str, value: object, ctx: Context) -> List[str]:
        if not isinstance(value, str):
            return [f"Feld '{name}' ist kein Text"]
        if (max_length is not None and len(value) > max_length) or pattern.fullmatch(value) is None:
            return [f"Feld '{name}' entspricht nicht dem erlaubten Muster ({description})"]
        return []
    return validate


def _v_identifier(exempt_uuid: bool = False) -> Validator:
    def validate(name: str, value: object, ctx: Context) -> List[str]:
        if not isinstance(value, str):
            return [f"Feld '{name}' ist kein Text"]
        reasons = []
        if not IDENTIFIER_RE.match(value):
            reasons.append(f"Feld '{name}' ist kein Bezeichner (nur A-Z, a-z, 0-9, _ . : -, max. 64 Zeichen)")
        if not exempt_uuid:
            reasons.extend(_uuid_reasons(name, value, ctx))
        return reasons
    return validate


def _v_free_text(name: str, value: object, ctx: Context) -> List[str]:
    if not isinstance(value, str):
        return [f"Feld '{name}' ist kein Text"]
    reasons = []
    if not ctx.allow_free_text:
        reasons.append(f"Freitext in '{name}' (nur mit --allow-free-text erlaubt, anonymize_recording.py entfernt ihn)")
    reasons.extend(_uuid_reasons(name, value, ctx))
    return reasons


def _v_stop_title(name: str, value: object, ctx: Context) -> List[str]:
    if isinstance(value, str) and ANONYMIZED_TITLE_RE.match(value):
        return _uuid_reasons(name, value, ctx)
    return _v_free_text(name, value, ctx)


def _v_plan(name: str, value: object, ctx: Context) -> List[str]:
    if not isinstance(value, list):
        return [f"Feld '{name}' ist keine Liste"]
    reasons: List[str] = []
    for index, stop in enumerate(value, start=1):
        label = f"{name}[{index}]"
        if not isinstance(stop, dict):
            reasons.append(f"{label} ist kein Objekt")
            continue
        reasons.extend(check_record(stop, STOP_FIELDS, {"id", "title", "x", "y"}, label, ctx))
    return reasons


def _v_ident(name: str, value: object, ctx: Context) -> List[str]:
    """Bezeichner wie `_v_identifier()`, aber mit fullmatch (kein Zeilenende am Schluss)."""
    if not isinstance(value, str):
        return [f"Feld '{name}' ist kein Text"]
    reasons = []
    if IDENTIFIER_BODY_RE.fullmatch(value) is None:
        reasons.append(f"Feld '{name}' ist kein Bezeichner (nur A-Z, a-z, 0-9, _ . : -, max. 64 Zeichen)")
    reasons.extend(_uuid_reasons(name, value, ctx))
    return reasons


def _v_int_range(low: Optional[int], high: Optional[int]) -> Validator:
    def validate(name: str, value: object, ctx: Context) -> List[str]:
        reasons = _v_int(name, value, ctx)
        if reasons:
            return reasons
        assert isinstance(value, int)
        if (low is not None and value < low) or (high is not None and value > high):
            return [f"Feld '{name}' liegt ausserhalb des erlaubten Bereichs ({low} bis {high})"]
        return []
    return validate


def _v_number_range(low: float, high: float, low_exclusive: bool = False) -> Validator:
    def validate(name: str, value: object, ctx: Context) -> List[str]:
        reasons = _v_number(name, value, ctx)
        if reasons:
            return reasons
        assert isinstance(value, (int, float))
        if value < low or value > high or (low_exclusive and value == low):
            return [f"Feld '{name}' liegt ausserhalb des erlaubten Bereichs ({low} bis {high})"]
        return []
    return validate


def _v_citation(name: str, value: object, ctx: Context) -> List[str]:
    """Einziges begrenztes Freitextfeld von /3: 1 bis 400 druckbare Zeichen, keine Adresse, keine UUID."""
    if not isinstance(value, str):
        return [f"Feld '{name}' ist kein Text"]
    reasons: List[str] = []
    if CITATION_RE.fullmatch(value) is None:
        reasons.append(f"Feld '{name}' entspricht nicht dem erlaubten Muster (1 bis 400 druckbare Zeichen)")
    if "@" in value:
        reasons.append(f"'{name}' enthaelt '@' (E-Mail-Adresse oder Zugangsdaten in einer URL sind nicht erlaubt)")
    if UUID_HYPHENATED_RE.search(value) or UUID_BARE_RE.match(value):
        reasons.append(f"UUID-aehnlicher Wert in '{name}' ist nicht erlaubt (Geraetekennung?)")
    return reasons


def _v_object(fields: Dict[str, Validator], required: Set[str], label: str) -> Validator:
    """Verschachteltes Objekt mit fester Schluesselliste; Meldungen nennen `<name>.<schluessel>`."""
    def validate(name: str, value: object, ctx: Context) -> List[str]:
        if not isinstance(value, dict):
            return [f"Feld '{name}' ist kein Objekt"]
        return check_record(value, fields, required, label, ctx, prefix=name)
    return validate


ENVIRONMENT_FIELDS: Dict[str, Validator] = {
    # layoutId ist eine Layout-Kennung (wie layout.layoutId): UUIDs sind hier erlaubt.
    "layoutId": _v_identifier(exempt_uuid=True),
    "beaconCount": _v_int_range(0, 1000),
    "ceilingHeightM": _v_number_range(0, 30, low_exclusive=True),
}
BEACON_FIELDS: Dict[str, Validator] = {
    "id": _v_ident,
    "x": _v_number,
    "y": _v_number,
    "measuredPower": _v_int_range(-100, -30),
    "txPower": _v_number_range(-40, 20),
    "intervalMs": _v_int_range(20, 10000),
}
SIMULATOR_SOURCE_FIELDS: Dict[str, Validator] = {
    "kind": _enum(frozenset({"simulator"})),
    "generator": _v_ident,
    "version": _pattern(SOURCE_VERSION_RE, "A-Z a-z 0-9 _ . : + -, max. 32 Zeichen", 32),
    "seed": _v_int_range(0, None),
    "scenarioId": _v_ident,
    "parameterHash": _pattern(SHA256_RE, "64 Kleinbuchstaben-Hexziffern (SHA-256)"),
}
SIMULATOR_SOURCE_REQUIRED = {"kind", "generator", "version", "seed", "scenarioId", "parameterHash"}
DATASET_SOURCE_FIELDS: Dict[str, Validator] = {
    "kind": _enum(frozenset({"dataset"})),
    "datasetId": _v_ident,
    "licence": _pattern(SOURCE_LICENCE_RE, "Bezeichner, max. 32 Zeichen", 32),
    "citation": _v_citation,
    "converter": _pattern(SOURCE_CONVERTER_RE, "Bezeichner mit Version, max. 64 Zeichen", 64),
    "doi": _pattern(DOI_RE, "10.<4-9 Ziffern>/<druckbare Zeichen>"),
    "url": _pattern(SOURCE_URL_RE, "https:// ohne Zugangsdaten, max. 200 Zeichen", 200),
    "archiveSha256": _pattern(SHA256_RE, "64 Kleinbuchstaben-Hexziffern (SHA-256)"),
}
DATASET_SOURCE_REQUIRED = {"kind", "datasetId", "licence", "citation", "converter"}
SOURCE_SPECS: Dict[str, Tuple[Dict[str, Validator], Set[str]]] = {
    "simulator": (SIMULATOR_SOURCE_FIELDS, SIMULATOR_SOURCE_REQUIRED),
    "dataset": (DATASET_SOURCE_FIELDS, DATASET_SOURCE_REQUIRED),
}


def _v_source(name: str, value: object, ctx: Context) -> List[str]:
    if not isinstance(value, dict):
        return [f"Feld '{name}' ist kein Objekt"]
    kind = value.get("kind")
    if not isinstance(kind, str) or kind not in SOURCE_SPECS:
        return [f"Feld '{name}.kind' fehlt oder hat einen unzulaessigen Wert (erlaubt: {', '.join(sorted(SOURCE_SPECS))})"]
    fields, required = SOURCE_SPECS[kind]
    reasons = check_record(value, fields, required, f"'source' (kind {kind})", ctx, prefix=name)
    if kind == "dataset" and "licence" not in value:
        reasons.append("Lizenz fehlt (licence required)")
    return reasons


def _v_beacons(name: str, value: object, ctx: Context) -> List[str]:
    if not isinstance(value, list):
        return [f"Feld '{name}' ist keine Liste"]
    reasons: List[str] = []
    if len(value) > 256:
        reasons.append(f"Feld '{name}' hat mehr als 256 Eintraege")
    for index, item in enumerate(value):
        label = f"{name}[{index}]"
        if not isinstance(item, dict):
            reasons.append(f"{label} ist kein Objekt")
            continue
        reasons.extend(check_record(item, BEACON_FIELDS, {"id", "x", "y"}, label, ctx, prefix=label))
    return reasons


def _v_shadow_side(name: str, value: object, ctx: Context) -> List[str]:
    if not isinstance(value, dict):
        return [f"Feld '{name}' ist kein Objekt"]
    return check_record(value, SHADOW_SIDE_FIELDS, {"status"}, f"'{name}'", ctx, prefix=name)


SHADOW_SIDE_FIELDS: Dict[str, Validator] = {
    "status": _enum(SHADOW_STATUS),
    "x": _v_number,
    "y": _v_number,
    "confidence": _v_number,
    "t": _v_number,
}


# Feld -> Pruefung. Jeder Zeilentyp hat genau diese Schluessel; alles andere ist ein Verstoss.
STOP_FIELDS: Dict[str, Validator] = {
    "id": _v_identifier(),
    "title": _v_stop_title,
    "x": _v_number,
    "y": _v_number,
}

LINE_SPECS: Dict[str, Tuple[Dict[str, Validator], Set[str]]] = {
    "measurement": (
        {
            "type": _enum(frozenset({"measurement"})),
            "t": _v_number,
            "source": _enum(frozenset({"rssi", "ranging"})),
            "beacon": _v_identifier(),
            "rssi": _v_int,
            "accuracy": _v_number,
            "proximity": _enum(PROXIMITY_VALUES),
            "txPower": _v_number,
        },
        {"t", "source", "beacon", "rssi"},
    ),
    "layout": (
        {
            "type": _enum(frozenset({"layout"})),
            "t": _v_number,
            # layoutId ist eine Layout-Kennung, keine Geraetekennung: UUIDs sind hier erlaubt.
            "layoutId": _v_identifier(exempt_uuid=True),
            "revision": _v_int,
            "shopName": _v_free_text,
        },
        {"t", "revision"},
    ),
    "event": (
        {
            "type": _enum(frozenset({"event"})),
            "t": _v_number,
            "kind": _enum(EVENT_KINDS),
            "plan": _v_plan,
            "x": _v_number,
            "y": _v_number,
            "optimize": _v_bool,
        },
        {"t", "kind"},
    ),
    "truth": (
        {
            "type": _enum(frozenset({"truth"})),
            "t": _v_number,
            "x": _v_number,
            "y": _v_number,
            "marker": _pattern(MARKER_RE, "M gefolgt von 1 bis 3 Ziffern"),
            "kind": _enum(TRUTH_KINDS),
        },
        {"t", "x", "y"},
    ),
    "step": (
        {
            "type": _enum(frozenset({"step"})),
            "t": _v_number,
            "steps": _v_int,
            "distance": _v_number,
            "source": _enum(frozenset({"pedometer"})),
        },
        {"t", "steps", "source"},
    ),
    "heading": (
        {
            "type": _enum(frozenset({"heading"})),
            "t": _v_number,
            "degrees": _v_number,
            "accuracy": _v_number,
            "source": _enum(frozenset({"compass"})),
        },
        {"t", "degrees", "accuracy", "source"},
    ),
    # Kopfzeile von indooro-recording/2: Geraetemodell (Hardware-Kennung), nie Geraetename oder Geraete-ID.
    "session": (
        {
            "type": _enum(frozenset({"session"})),
            "t": _v_number,
            "schema": _enum(SESSION_SCHEMAS),
            "app": _pattern(SESSION_APP_RE, "A-Z a-z 0-9 Leerzeichen . ( ) _ -, max. 32 Zeichen", 32),
            "deviceModel": _pattern(
                SESSION_DEVICE_MODEL_RE, "Hardware-Kennung wie iPhone15,3, max. 32 Zeichen", SESSION_DEVICE_MODEL_MAX
            ),
            "os": _pattern(SESSION_OS_RE, "iOS <Version>"),
            "scenario": _enum(SESSION_SCENARIOS),
            "role": _enum(SESSION_ROLES),
            "shadowMode": _v_bool,
        },
        {"t", "schema", "app", "deviceModel", "os"},
    ),
    # Sync-Marke zur Zuordnung externer Referenzen.
    "sync": (
        {
            "type": _enum(frozenset({"sync"})),
            "t": _v_number,
            "label": _pattern(SYNC_LABEL_RE, "sync- gefolgt von 1 bis 4 Ziffern"),
        },
        {"t", "label"},
    ),
    # Layout-fremder iBeacon (nur Major, Minor, RSSI; bewusst ohne UUID).
    "scan": (
        {
            "type": _enum(frozenset({"scan"})),
            "t": _v_number,
            "major": _v_int,
            "minor": _v_int,
            "rssi": _v_int,
        },
        {"t", "major", "minor", "rssi"},
    ),
    # Schattenvergleich (Feldtag-Debug-Build): Status und optionale Position je Seite, keine Messung.
    "shadow": (
        {
            "type": _enum(frozenset({"shadow"})),
            "t": _v_number,
            "legacy": _v_shadow_side,
            "engine": _v_shadow_side,
        },
        {"t", "legacy", "engine"},
    ),
}

# Kopfzeile von indooro-recording/3. Welche Schluessel Pflicht oder verboten sind, haengt von `origin` ab.
SESSION_V3_FIELDS: Dict[str, Validator] = {
    "type": _enum(frozenset({"session"})),
    "t": _v_number,
    "schema": _enum(SESSION_SCHEMAS),
    "origin": _enum(SESSION_ORIGINS),
    "app": LINE_SPECS["session"][0]["app"],
    "deviceModel": LINE_SPECS["session"][0]["deviceModel"],
    "os": LINE_SPECS["session"][0]["os"],
    "receiver": _pattern(RECEIVER_RE, "A-Z a-z 0-9 Leerzeichen , . _ : ( ) / + -, max. 64 Zeichen", 64),
    "scenario": _enum(SESSION_SCENARIOS),
    "role": _enum(SESSION_ROLES),
    "shadowMode": _v_bool,
    "environment": _v_object(ENVIRONMENT_FIELDS, set(), "'environment'"),
    "beacons": _v_beacons,
    "source": _v_source,
}
DEVICE_KEYS = ("app", "deviceModel", "os")


def _unknown_key_reason(key: str, label: str) -> str:
    if key.lower() in DENIED_KEYS:
        return f"verbotener Schluessel '{key}' in {label} (Geraete- oder Personenbezug)"
    return f"unbekannter Schluessel '{key}' in {label}"


def check_record(
    record: Dict[str, object],
    fields: Dict[str, Validator],
    required: Set[str],
    label: str,
    ctx: Context,
    prefix: str = "",
) -> List[str]:
    """Prueft ein JSON-Objekt gegen Feldliste und Pflichtschluessel. `prefix` ergibt Feldnamen wie `source.citation`."""
    reasons: List[str] = []
    for key in sorted(record):
        if key not in fields:
            reasons.append(_unknown_key_reason(key, label))
    for key in sorted(required):
        if key not in record:
            reasons.append(f"Schluessel '{key}' fehlt in {label}")
    for key in sorted(record):
        if key in fields:
            reasons.extend(fields[key](f"{prefix}.{key}" if prefix else key, record[key], ctx))
    return reasons


def check_object(obj: object, ctx: Context) -> List[str]:
    """Pruefung einer dekodierten Zeile. Liefert die Verstoesse dieser Zeile."""
    if not isinstance(obj, dict):
        return ["Zeile ist kein JSON-Objekt"]
    if "type" not in obj:
        return ["Schluessel 'type' fehlt"]
    line_type = obj["type"]
    if not isinstance(line_type, str) or line_type not in LINE_TYPES:
        return [f"unbekannter Zeilentyp {line_type!r} (erlaubt: {', '.join(sorted(LINE_TYPES))})"]
    if line_type == "session" and obj.get("schema") == SESSION_SCHEMA_V3:
        return check_session_v3(obj, ctx)
    fields, required = LINE_SPECS[line_type]
    reasons = check_record(obj, fields, required, f"Zeilentyp '{line_type}'", ctx)
    if line_type == "truth" and "marker" in obj and obj.get("kind", "marker") != "marker":
        reasons.append("truth mit 'marker' braucht kind 'marker' (a marker needs kind marker)")
    return reasons


def check_session_v3(obj: Dict[str, object], ctx: Context) -> List[str]:
    """Sitzungszeile von indooro-recording/3: Schluessel nach Herkunft (measured, simulated, external)."""
    label = "Zeilentyp 'session'"
    reasons = check_record(obj, SESSION_V3_FIELDS, {"t", "schema"}, label, ctx)
    origin = obj.get("origin")
    if "origin" not in obj:
        reasons.append("Schluessel 'origin' fehlt in Zeilentyp 'session' (origin missing)")
        return reasons
    if not isinstance(origin, str) or origin not in SESSION_ORIGINS:
        return reasons  # der Wert ist bereits gemeldet; origin-spezifische Regeln waeren geraten
    if origin == "measured":
        for key in DEVICE_KEYS:
            if key not in obj:
                reasons.append(f"Schluessel '{key}' fehlt in {label} (origin measured)")
        if "source" in obj:
            reasons.append("'source' ist bei origin measured nicht erlaubt (source not allowed for origin measured)")
        receiver = obj.get("receiver")
        if receiver is not None and "deviceModel" in obj and receiver != obj.get("deviceModel"):
            reasons.append("'receiver' muss bei origin measured fehlen oder gleich 'deviceModel' sein")
        return reasons
    expected_kind = "simulator" if origin == "simulated" else "dataset"
    for key in ("receiver", "source"):
        if key not in obj:
            reasons.append(f"Schluessel '{key}' fehlt in {label} ({key} required for origin {origin})")
    for key in DEVICE_KEYS:
        if key in obj:
            reasons.append(f"'{key}' ist bei origin {origin} nicht erlaubt ({key} not allowed for origin {origin})")
    source = obj.get("source")
    if isinstance(source, dict) and source.get("kind") in SOURCE_SPECS and source.get("kind") != expected_kind:
        reasons.append(f"'source.kind' muss bei origin {origin} '{expected_kind}' sein")
    return reasons


def check_lines(
    lines: Sequence[str],
    allowed_uuids: Iterable[str] = DEFAULT_ALLOWED_UUIDS,
    allow_free_text: bool = False,
) -> List[Violation]:
    """Prueft Zeilen einer Aufzeichnung. Leere Zeilen werden ignoriert (wie in der App).

    Liefert je Verstoss ein Violation(line, reason) mit 1-basierter Zeilennummer.
    """
    ctx = Context(allowed_uuids, allow_free_text)
    violations: List[Violation] = []
    first_number: Optional[int] = None
    sessions: List[Tuple[int, object]] = []
    for number, raw in enumerate(lines, start=1):
        text = raw.rstrip("\r\n")
        if not text.strip():
            continue
        if first_number is None:
            first_number = number
        try:
            obj = json.loads(text)
        except ValueError as error:
            violations.append(Violation(number, f"kein gueltiges JSON ({error})"))
            continue
        if isinstance(obj, dict) and obj.get("type") == "session":
            sessions.append((number, obj.get("schema")))
        for reason in check_object(obj, ctx):
            violations.append(Violation(number, reason))
    # Dateiregeln R1 und R2 gelten nur fuer indooro-recording/3; /2 darf die Kopfzeile weglassen oder spaeter setzen.
    if sessions and sessions[0][1] == SESSION_SCHEMA_V3:
        if sessions[0][0] != first_number:
            violations.append(Violation(sessions[0][0], "session-Zeile muss die erste Zeile sein (R1, /3)"))
        for number, _ in sessions[1:]:
            violations.append(Violation(number, "genau eine session-Zeile erlaubt (R2, /3)"))
        violations.sort(key=lambda violation: violation.line)
    return violations


def split_lines(text: str) -> List[str]:
    """Zeilen eines Textes ohne abschliessendes Leerelement. Mittlere Leerzeilen bleiben erhalten."""
    lines = text.split("\n")
    if lines and lines[-1] == "":
        lines.pop()
    return lines


def _parse_allowed_uuid(value: str) -> str:
    if not is_uuid_shaped(value):
        raise argparse.ArgumentTypeError(f"'{value}' ist keine UUID")
    return value


def main(argv: Optional[Sequence[str]] = None) -> int:
    parser = argparse.ArgumentParser(
        description="Prueft Navigationsaufzeichnungen (JSON Lines) auf Geraete-, Personen- und Freitext-Kennungen.",
    )
    parser.add_argument("files", nargs="+", metavar="FILE", help="Aufzeichnung(en) (.jsonl)")
    parser.add_argument(
        "--allow-uuid",
        action="append",
        default=[],
        type=_parse_allowed_uuid,
        metavar="UUID",
        help="zusaetzlich erlaubte UUID (nur Beacon-UUIDs; wiederholbar)",
    )
    parser.add_argument(
        "--allow-free-text",
        action="store_true",
        help="Freitext in layout.shopName und event.plan[].title zulassen",
    )
    args = parser.parse_args(argv)

    allowed = list(DEFAULT_ALLOWED_UUIDS) + list(args.allow_uuid)
    found_violation = False
    unreadable = False
    for name in args.files:
        try:
            text = Path(name).read_text(encoding="utf-8")
        except (OSError, UnicodeDecodeError) as error:
            print(f"Fehler: {name} ist nicht lesbar ({error})", file=sys.stderr)
            unreadable = True
            continue
        lines = split_lines(text)
        violations = check_lines(lines, allowed, args.allow_free_text)
        if violations:
            found_violation = True
            for violation in violations:
                print(f"{name}:{violation.line}: {violation.reason}")
        else:
            count = sum(1 for line in lines if line.strip())
            print(f"{name}: in Ordnung ({count} Zeilen geprueft)")

    if found_violation:
        return 1
    if unreadable:
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
