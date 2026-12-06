"""Herkunft einer Aufnahme (origin) fuer die Feldwerkzeuge. Nur Standardbibliothek.

Regel (recording/README.md, AD-5): Eine Aufnahme ist nur `measured`, wenn ihre Kopfzeile `session` das ausdruecklich
erklaert (`indooro-recording/3`, `origin: measured`, geschrieben vom App-Recorder). `/2`-Aufnahmen, Aufnahmen ohne
Kopfzeile und `/3` ohne `origin` sind `unknown`, unabhaengig vom Dateinamen. `unknown` ist kein Messnachweis.
Die gemeinsame Tabelle `recording/schema/origin-resolution.json` wird von Swift, TypeScript und Python geprueft.
"""

from __future__ import annotations

import json
from pathlib import Path
from typing import Dict, Iterable, Optional

SCHEMA_V2 = "indooro-recording/2"
DECLARABLE_ORIGINS = ("measured", "external", "simulated")
COMPARISON_SCHEMA_V2 = "indooro-position-comparison/2"
KEY = "recordingOrigin"  # Schluessel in `<name>-comparison.json`

# Anzeige in Berichten (Deutsch). `unknown` wird nie als Messung dargestellt.
LABELS: Dict[str, str] = {
    "measured": "gemessen (origin measured)",
    "simulated": "SIMULIERT (keine Messung)",
    "external": "EXTERN (Fremddaten, keine eigene Messung)",
    "unknown": "UNBEKANNT (kein Messnachweis)",
}


class UnrecognizedOrigin(ValueError):
    """Die Kopfzeile erklaert eine Herkunft, die kein Leser raten darf."""


def resolve_origin(session: Optional[Dict[str, object]], file_name: Optional[str] = None) -> str:
    """`measured`, `external`, `simulated` oder `unknown`. Der Dateiname spielt nie eine Rolle."""
    del file_name
    if not isinstance(session, dict) or session.get("schema") == SCHEMA_V2 or "origin" not in session:
        return "unknown"
    declared = session["origin"]
    if isinstance(declared, str) and declared in DECLARABLE_ORIGINS:
        return declared
    raise UnrecognizedOrigin(f"unrecognized origin {declared!r}")


def origin_of_records(records: Iterable[Dict[str, object]]) -> str:
    """Herkunft aus den dekodierten Zeilen. Ein nicht erkannter Wert wird wie `unknown` behandelt (der strenge
    Pruefer `check_recording_anonymized` meldet ihn vorher als Verstoss)."""
    session = next((r for r in records if isinstance(r, dict) and r.get("type") == "session"), None)
    try:
        return resolve_origin(session)
    except UnrecognizedOrigin:
        return "unknown"


def origin_of_text(text: str) -> str:
    records = []
    for raw in text.splitlines():
        if not raw.strip():
            continue
        try:
            obj = json.loads(raw)
        except ValueError:
            continue
        if isinstance(obj, dict):
            records.append(obj)
            if obj.get("type") == "session":
                break
    return origin_of_records(records)


def origin_of_file(path: Path) -> str:
    try:
        return origin_of_text(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError):
        return "unknown"


def is_measured_evidence(origin: object) -> bool:
    """Nur ausdruecklich erklaerte Messungen zaehlen als Messnachweis."""
    return origin == "measured"


def comparison_key(data: Dict[str, object]) -> str:
    """Schluessel der Herkunft in einer Vergleichsdatei: `/2` fuehrt sie in `origin`, das aeltere `/1` in `recordingOrigin`
    (bei `/1` bezeichnet `origin` nur das alte Namens-Label `field`/`synthetic` und belegt nichts)."""
    return "origin" if data.get("schema") == COMPARISON_SCHEMA_V2 else KEY


def origin_of_comparison(data: Dict[str, object]) -> str:
    """Herkunft aus einer Vergleichsdatei; alles ausser measured/simulated/external ist `unknown`."""
    value = data.get(comparison_key(data))
    return value if isinstance(value, str) and value in DECLARABLE_ORIGINS else "unknown"


def annotate_comparison(path: Path, origin: str) -> None:
    """Schreibt die Herkunft der Aufnahme in eine `*-comparison.json` (Schluessel siehe `comparison_key`)."""
    data = json.loads(path.read_text(encoding="utf-8"))
    if isinstance(data, dict):
        data[comparison_key(data)] = origin
        path.write_text(json.dumps(data, sort_keys=True) + "\n", encoding="utf-8")
