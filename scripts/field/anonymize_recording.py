#!/usr/bin/env python3
"""Anonymisiert Navigationsaufzeichnungen (JSON Lines) vor der Pruefung.

Ohne Optionen (unveraendertes Verhalten): entfernt layout.shopName und ersetzt event.plan[].title durch
`stop-<id>`. Alle anderen Zeilen bleiben erhalten. Zeilen werden mit sortierten Schluesseln und ohne Leerzeichen
neu geschrieben. Zeilen, die kein gueltiges JSON sind, bleiben unveraendert, damit die Pruefung sie meldet.

Optionale Schritte (EP-65, alle aus; Reihenfolge fest, Logik in anonymise_steps.py):
    --drop-denied-keys        verbotene Schluessel (DENIED_KEYS der Pruefung) entfernen, nie hashen
    --scan-ids pseudonymise   fremde iBeacon-major/minor durch zufaellige andere Paare ersetzen (nie gespeichert)
    --scan-ids drop           alle scan-Zeilen entfernen
    --seed N                  nur mit pseudonymise; ein veroeffentlichter Seed macht die Zuordnung umkehrbar
    --coarsen-session         deviceModel auf die Familie, os auf die Hauptversion
    --time relative           kleinstes t wird 0.0, Abstaende bleiben (Besuchstag und -minute entfallen)
Herkunft (schema, origin, source, ...) aendert kein Schritt; ein Waechter bricht sonst mit Exit 1 ab.
Nach Erfolg steht neben der Ausgabe `<OUT>.anonymisation.json` (oder --manifest PATH) ohne Namen, Werte und Zeiten.

Task 4.5 (openspec/changes/establish-pilot-field-measurement), EP-65 (openspec/changes/archive/2026-12-12-add-recording-anonymisation-tool).

Aufruf (Repo-Wurzel):
    python -I scripts/field/anonymize_recording.py [Optionen] IN OUT

Die Ausgabedatei wird nur geschrieben, wenn Waechter und Pruefung danach keinen Verstoss melden.
Eine bestehende Ausgabe- oder Manifestdatei wird nicht ueberschrieben. Exit: 0 geschrieben, 1 Pruefung oder
Waechter lehnt ab (nichts geschrieben), 2 Aufruf oder Ein-/Ausgabe.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import random
import sys
from pathlib import Path
from typing import Any, Dict, List, Optional, Sequence

sys.path.insert(0, str(Path(__file__).resolve().parent))

import anonymise_steps as steps  # noqa: E402
from anonymise_steps import AnonymiseOptions, AnonymiseResult  # noqa: E402
from check_recording_anonymized import SESSION_SCHEMAS, check_lines, split_lines  # noqa: E402
from recording_origin import origin_of_records  # noqa: E402

MANIFEST_FORMAT = "indooro-anonymisation-manifest/1"
MANIFEST_SUFFIX = ".anonymisation.json"
TOOL_NAME = "scripts/field/anonymize_recording.py"

__all__ = [
    "AnonymiseOptions", "AnonymiseResult", "anonymise", "anonymize_line", "anonymize_lines", "build_manifest", "main",
]


def _parse(line: str) -> "steps.Line":
    """Gueltiges JSON-Objekt als dict, sonst Text (leere Zeilen ohne Zeilenende, alles andere unveraendert)."""
    text = line.rstrip("\r\n")
    if not text.strip():
        return text
    try:
        obj = json.loads(text)
    except ValueError:
        return line
    if not isinstance(obj, dict):
        return line
    return obj


def _dump(line: "steps.Line") -> str:
    if isinstance(line, dict):
        return json.dumps(line, sort_keys=True, separators=(",", ":"), ensure_ascii=False)
    return line


def anonymize_line(line: str) -> str:
    """Eine Zeile mit den Schritten ohne Optionen anonymisieren. Ungueltiges JSON wird unveraendert zurueckgegeben."""
    return anonymise([line], AnonymiseOptions()).lines[0]


def anonymize_lines(lines: Sequence[str]) -> List[str]:
    """Liste von Zeilen (ohne Zeilenende) anonymisieren. Leere Zeilen bleiben leer."""
    return anonymise(lines, AnonymiseOptions()).lines


def anonymise(lines: Sequence[str], options: AnonymiseOptions) -> AnonymiseResult:
    """Wendet die gewaehlten Schritte in fester Reihenfolge an (Design D2). Schreibt nichts, prueft nichts."""
    parsed = [_parse(line) for line in lines]
    current: List["steps.Line"] = list(parsed)
    counts: Dict[str, int] = {}
    denied: Dict[str, int] = {}
    dropped = 0
    if options.drop_denied_keys:
        current, denied = steps.drop_denied_keys(current)
        counts["drop-denied-keys"] = sum(denied.values())
    current, counts["free-text"] = steps.remove_free_text(current)
    if options.scan_ids == "pseudonymise":
        rng: random.Random = random.Random(options.seed) if options.seed is not None else random.SystemRandom()
        current, counts["scan-pseudonymise"] = steps.pseudonymise_scan_ids(current, rng)
    elif options.scan_ids == "drop":
        current, dropped = steps.drop_scan_lines(current)
        counts["scan-drop"] = dropped
    if options.coarsen_session:
        current, counts["session-coarsen"] = steps.coarsen_session(current)
    if options.time == "relative":
        current, counts["time-relative"] = steps.shift_time_to_zero(current)
    result = AnonymiseResult(
        lines=[_dump(line) for line in current], step_counts=counts, dropped_scan=dropped, denied_key_counts=denied
    )
    result.guard_reasons = steps.provenance_guard(  # type: ignore[attr-defined]
        parsed, current, dropped_scan=dropped, strip_denied=options.drop_denied_keys,
        time_relative=options.time == "relative",
    )
    return result


def _line_types(lines: Sequence["steps.Line"]) -> Dict[str, int]:
    return steps._type_counts(lines)


def build_manifest(
    source_bytes: bytes, input_lines: Sequence[str], output_bytes: bytes, result: AnonymiseResult
) -> Dict[str, Any]:
    """Manifest ohne Dateinamen, Pfade, Seed, Zuordnungen, entfernte Werte und Zeitstempel (Design D8)."""
    before = [_parse(line) for line in input_lines]
    after = [_parse(line) for line in result.lines]
    session = next((x for x in after if isinstance(x, dict) and x.get("type") == "session"), None)
    schema = session.get("schema") if isinstance(session, dict) and session.get("schema") in SESSION_SCHEMAS else None
    step_list: List[Dict[str, Any]] = []
    for step_id, count in result.step_counts.items():
        entry: Dict[str, Any] = {"id": step_id, "count": count}
        if step_id == "drop-denied-keys":
            entry["keys"] = dict(sorted(result.denied_key_counts.items()))
        step_list.append(entry)
    return {
        "format": MANIFEST_FORMAT,
        "tool": TOOL_NAME,
        "input": {
            "sha256": hashlib.sha256(source_bytes).hexdigest(),
            "lines": len(before),
            "lineTypes": _line_types(before),
        },
        "output": {
            "sha256": hashlib.sha256(output_bytes).hexdigest(),
            "lines": len(after),
            "lineTypes": _line_types(after),
        },
        "schema": schema,
        "origin": origin_of_records([x for x in after if isinstance(x, dict)]),
        "steps": step_list,
        "checker": "passed",
    }


def _build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="anonymize_recording.py",
        description="Aufnahme anonymisieren (Standard: Freitext entfernen). Weitere Schritte sind Optionen.",
    )
    parser.add_argument("source", metavar="IN")
    parser.add_argument("target", metavar="OUT")
    parser.add_argument("--time", choices=("keep", "relative"), default="keep",
                        help="relative: kleinstes t wird 0.0, Abstaende bleiben")
    parser.add_argument("--scan-ids", choices=("keep", "pseudonymise", "drop"), default="keep", dest="scan_ids",
                        help="fremde iBeacon-Kennungen (scan-Zeilen) ersetzen oder entfernen")
    parser.add_argument("--seed", type=int, default=None,
                        help="nur mit --scan-ids pseudonymise (Tests); ein veroeffentlichter Seed macht es umkehrbar")
    parser.add_argument("--coarsen-session", action="store_true", dest="coarsen_session",
                        help="deviceModel auf die Familie, os auf die Hauptversion")
    parser.add_argument("--drop-denied-keys", action="store_true", dest="drop_denied_keys",
                        help="verbotene Schluessel entfernen (nie hashen)")
    parser.add_argument("--manifest", metavar="PATH", default=None,
                        help=f"Manifestpfad (Standard: OUT{MANIFEST_SUFFIX})")
    return parser


def main(argv: Optional[Sequence[str]] = None) -> int:
    args_list = list(sys.argv[1:] if argv is None else argv)
    try:
        args = _build_parser().parse_args(args_list)
    except SystemExit as exit_request:
        return exit_request.code if isinstance(exit_request.code, int) else 2
    if args.seed is not None and args.scan_ids != "pseudonymise":
        print("Fehler: --seed gilt nur zusammen mit --scan-ids pseudonymise", file=sys.stderr)
        return 2
    options = AnonymiseOptions(
        time=args.time, scan_ids=args.scan_ids, coarsen_session=args.coarsen_session,
        drop_denied_keys=args.drop_denied_keys, seed=args.seed,
    )
    source, target = Path(args.source), Path(args.target)
    manifest_path = Path(args.manifest) if args.manifest else Path(str(target) + MANIFEST_SUFFIX)
    if source.resolve() == target.resolve():
        print("Fehler: Eingabe und Ausgabe sind dieselbe Datei", file=sys.stderr)
        return 2
    if target.exists():
        print(f"Fehler: {target} existiert bereits und wird nicht ueberschrieben", file=sys.stderr)
        return 2
    if manifest_path.resolve() in (source.resolve(), target.resolve()):
        print("Fehler: Manifest darf nicht Eingabe oder Ausgabe sein", file=sys.stderr)
        return 2
    if manifest_path.exists():
        print(f"Fehler: Manifest {manifest_path} existiert bereits und wird nicht ueberschrieben", file=sys.stderr)
        return 2
    try:
        raw = source.read_bytes()
        text = raw.decode("utf-8").replace("\r\n", "\n").replace("\r", "\n")
    except (OSError, UnicodeDecodeError) as error:
        print(f"Fehler: {source} ist nicht lesbar ({error})", file=sys.stderr)
        return 2

    input_lines = split_lines(text)
    try:
        result = anonymise(input_lines, options)
    except ValueError as error:
        print(f"Fehler: {error}", file=sys.stderr)
        return 2
    guard_reasons: List[str] = getattr(result, "guard_reasons", [])
    if guard_reasons:
        for reason in guard_reasons:
            print(f"{source}: Herkunftswaechter: {reason}")
        print("Nicht geschrieben: ein Schritt haette die Herkunft der Aufnahme veraendert.", file=sys.stderr)
        return 1
    violations = check_lines(result.lines)
    if violations:
        for violation in violations:
            print(f"{source}:{violation.line}: {violation.reason}")
        print("Nicht geschrieben: die Anonymisierungspruefung meldet Verstoesse.", file=sys.stderr)
        return 1

    content = "\n".join(result.lines) + "\n"
    content_bytes = content.encode("utf-8")
    manifest = build_manifest(raw, input_lines, content_bytes, result)
    manifest_text = json.dumps(manifest, sort_keys=True, separators=(",", ":"), ensure_ascii=False) + "\n"
    try:
        with open(os.fspath(target), "x", encoding="utf-8", newline="\n") as handle:
            handle.write(content)
    except OSError as error:
        print(f"Fehler: {target} kann nicht geschrieben werden ({error})", file=sys.stderr)
        return 2
    try:
        with open(os.fspath(manifest_path), "x", encoding="utf-8", newline="\n") as handle:
            handle.write(manifest_text)
    except OSError as error:
        try:
            target.unlink()
        except OSError:
            pass
        print(f"Fehler: Manifest {manifest_path} kann nicht geschrieben werden ({error}); Ausgabe entfernt",
              file=sys.stderr)
        return 2
    print(f"Geschrieben: {target}")
    print(f"Manifest: {manifest_path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
