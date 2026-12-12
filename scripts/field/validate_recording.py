#!/usr/bin/env python3
"""Zeitachsenpruefung fuer Navigationsaufzeichnungen (JSON Lines).

Ergaenzt `check_recording_anonymized.py` (jede Zeile fuer sich) um die Frage, ob die Zeilenfolge als Aufnahme
brauchbar ist: Uhr zurueck- oder vorgestellt, Luecken im Messstrom, fehlende Wahrheitsmarken, Marker, die
wandern, unplausible Funkwerte. Die Aufnahme wird nie veraendert, sortiert oder repariert.

Fehler (Aufnahme unbrauchbar): empty, time-backwards, time-jump. Hinweise (Aufnahme gueltig): time-backwards-small,
t-implausible, measurement-gap, no-measurement, no-truth, short-recording, marker-moved, rssi-implausible.
Info (zaehlt nie als Warnung, nicht fuer --strict, Importnotizen oder Exit): truth-track (Herkunft simulated oder
external, keine getippten Marker, aber eine Spur aus truth kind continuous; ersetzt dort no-truth).
Alle Schwellen stehen in `Limits` und sind VORLAEUFIG: sie sind Schaetzwerte, keine Messwerte; echte Werte
brauchen die ersten Feldaufnahmen des Teams.

Task 2.1 (openspec/changes/archive/2026-12-12-harden-field-scripts); Info truth-track: openspec/changes/archive/2026-12-12-fix-no-truth-warning-for-continuous-only-recordings.

Aufruf (Repo-Wurzel):
    python3 -I scripts/field/validate_recording.py [--strict] [--json] [--allow-uuid UUID] [--allow-free-text] FILE...

Exit: 0 kein Verstoss und kein Fehler, 1 Verstoss oder Zeitachsenfehler (mit --strict auch Hinweis),
2 Datei nicht lesbar.
"""

from __future__ import annotations

import argparse
import json
import math
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Dict, Iterable, List, Optional, Sequence, Tuple

sys.path.insert(0, str(Path(__file__).resolve().parent))

from check_recording_anonymized import (  # noqa: E402
    DEFAULT_ALLOWED_UUIDS,
    Violation,
    _parse_allowed_uuid,
    check_lines,
    split_lines,
)
from recording_origin import origin_of_records  # noqa: E402

ERROR = "error"
WARNING = "warning"
INFO = "info"

# Herkuenfte, bei denen eine kontinuierliche Wahrheitsspur die getippten Marker ersetzen darf.
TRACK_ORIGINS = ("simulated", "external")


@dataclass(frozen=True)
class Limits:
    """Schwellen der Zeitachsenpruefung. Alle Werte sind vorlaeufig (Schaetzung, nicht gemessen)."""

    backward_tolerance_s: float = 1.0  # darunter wird eine zu fruehe Zeile ignoriert (zwei Schreib-Threads)
    backward_error_s: float = 5.0  # time-backwards (Fehler)
    forward_error_s: float = 3600.0  # time-jump (Fehler)
    measurement_gap_warn_s: float = 10.0
    min_duration_s: float = 30.0
    marker_move_warn_m: float = 1.0  # Layout-Einheit ist 1 m
    rssi_min: float = -110.0
    rssi_max: float = -20.0
    epoch_min: float = 1577836800.0  # 2020-01-01 UTC
    epoch_max: float = 4102444800.0  # 2100-01-01 UTC
    max_listed: int = 5  # je Code werden hoechstens so viele Vorkommen aufgelistet, der Rest wird gezaehlt


DEFAULT_LIMITS = Limits()


@dataclass(frozen=True)
class Finding:
    code: str
    severity: str  # "error" | "warning" | "info"
    line: int  # 1-basiert, 0 fuer Befunde der ganzen Datei
    message: str  # Deutsch, eine Zeile


@dataclass(frozen=True)
class Stats:
    lines: int
    duration_s: float
    measurements: int
    marker_truths: int
    max_measurement_gap_s: float
    track_points: int = 0


@dataclass(frozen=True)
class TimelineReport:
    findings: Tuple[Finding, ...]
    stats: Stats
    totals: Dict[str, int] = field(default_factory=dict)  # Code -> Gesamtzahl (auch der nicht aufgelisteten)

    @property
    def errors(self) -> List[Finding]:
        return [f for f in self.findings if f.severity == ERROR]

    @property
    def warnings(self) -> List[Finding]:
        return [f for f in self.findings if f.severity == WARNING]

    @property
    def infos(self) -> List[Finding]:
        return [f for f in self.findings if f.severity == INFO]

    def omitted(self, code: str) -> int:
        listed = sum(1 for f in self.findings if f.code == code)
        return max(0, self.totals.get(code, listed) - listed)


class _Collector:
    def __init__(self, limits: Limits) -> None:
        self.limits = limits
        self.findings: List[Finding] = []
        self.totals: Dict[str, int] = {}

    def add(self, code: str, severity: str, line: int, message: str) -> None:
        self.totals[code] = self.totals.get(code, 0) + 1
        if self.totals[code] <= self.limits.max_listed:
            self.findings.append(Finding(code, severity, line, message))


def _num(value: object) -> Optional[float]:
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        return None
    number = float(value)
    return number if math.isfinite(number) else None


def _fmt(value: float) -> str:
    return f"{value:.1f}"


def check_timeline(lines: Sequence[str], limits: Limits = DEFAULT_LIMITS) -> TimelineReport:
    """Zeitachse und Inhalt einer Aufnahme. Setzt nichts voraus: Zeilen ohne JSON-Objekt, `type` (Text) oder
    endliches `t` werden uebersprungen (das meldet `check_lines`); wirft nie wegen des Inhalts."""
    out = _Collector(limits)
    non_empty = 0
    parsed: List[Tuple[int, Dict[str, object], str, float]] = []
    for number, raw in enumerate(lines, start=1):
        text = raw.rstrip("\r\n") if isinstance(raw, str) else ""
        if not text.strip():
            continue
        non_empty += 1
        try:
            obj = json.loads(text)
        except (ValueError, RecursionError):
            continue
        if not isinstance(obj, dict):
            continue
        kind = obj.get("type")
        t = _num(obj.get("t"))
        if not isinstance(kind, str) or t is None:
            continue
        parsed.append((number, obj, kind, t))

    if non_empty == 0:
        out.add("empty", ERROR, 0, "Datei enthaelt keine Zeile")
        return TimelineReport(tuple(out.findings), Stats(0, 0.0, 0, 0, 0.0), dict(out.totals))

    # t-implausible: alle Zeilen mit lesbarem t
    implausible = [(n, t) for n, _, _, t in parsed if not (limits.epoch_min <= t <= limits.epoch_max)]
    if implausible:
        out.add(
            "t-implausible", WARNING, implausible[0][0],
            f"{len(implausible)} Zeile(n) mit t ausserhalb 2020 bis 2100 (erste: t={_fmt(implausible[0][1])}); "
            "Uhr des Geraets falsch?",
        )

    # Ordnungsstrom: ohne step (Intervallende des Schrittzaehlers) und session (Kopfzeile)
    stream = [(n, t) for n, _, kind, t in parsed if kind not in ("step", "session")]
    max_prev: Optional[float] = None
    prev_t: Optional[float] = None
    in_excursion = False
    for number, t in stream:
        if max_prev is not None and prev_t is not None:
            behind = max_prev - t
            if behind > limits.backward_error_s:
                if not in_excursion:
                    out.add(
                        "time-backwards", ERROR, number,
                        f"t={_fmt(t)} liegt {_fmt(behind)} s vor dem bisherigen Maximum {_fmt(max_prev)} "
                        "(Uhr zurueckgestellt?)",
                    )
                in_excursion = True
            else:
                in_excursion = False
                if behind > limits.backward_tolerance_s:
                    out.add(
                        "time-backwards-small", WARNING, number,
                        f"t={_fmt(t)} liegt {_fmt(behind)} s vor dem bisherigen Maximum {_fmt(max_prev)}",
                    )
            if t - prev_t > limits.forward_error_s:
                out.add(
                    "time-jump", ERROR, number,
                    f"{_fmt(t - prev_t)} s Sprung nach vorn von t={_fmt(prev_t)} auf t={_fmt(t)} (Uhr vorgestellt?)",
                )
        max_prev = t if max_prev is None else max(max_prev, t)
        prev_t = t
    time_errors = bool(out.totals.get("time-backwards") or out.totals.get("time-jump"))

    # Messungen
    measurements = [(n, obj, t) for n, obj, kind, t in parsed if kind == "measurement"]
    max_gap = 0.0
    previous: Optional[Tuple[int, float]] = None
    for number, _, t in measurements:
        if previous is not None:
            gap = t - previous[1]
            if gap > 0:
                max_gap = max(max_gap, gap)
            if gap > limits.measurement_gap_warn_s:
                out.add(
                    "measurement-gap", WARNING, number,
                    f"{_fmt(gap)} s ohne Messung (Zeile {previous[0]} bis {number})",
                )
        previous = (number, t)
    if not measurements:
        out.add("no-measurement", WARNING, 0, "keine Messung in der Aufnahme; der Replay liefert keine Position")

    bad_rssi = [
        (n, v) for n, obj, _ in measurements
        if (v := _num(obj.get("rssi"))) is not None and not (limits.rssi_min <= v <= limits.rssi_max)
    ]
    if bad_rssi:
        out.add(
            "rssi-implausible", WARNING, bad_rssi[0][0],
            f"{len(bad_rssi)} Messung(en) mit rssi ausserhalb {limits.rssi_min:.0f} bis {limits.rssi_max:.0f} dBm "
            f"(erste: {bad_rssi[0][1]:.0f}; 0 heisst meist unbekannt)",
        )

    # Wahrheitsmarken: truth ohne kind `continuous` (kontinuierliche Wahrheit ist eine Spur, kein Tipp). Aufnahmen
    # im Format /2 und aelter haben keinen `marker`; ihre getippten truth-Zeilen zaehlen ebenfalls.
    marker_truths: List[Tuple[int, Optional[str], float, float]] = []
    track_points = 0
    for number, obj, kind, t in parsed:
        if kind != "truth":
            continue
        if obj.get("kind") == "continuous":
            if t is not None and math.isfinite(t):
                track_points += 1
            continue
        label, x, y = obj.get("marker"), _num(obj.get("x")), _num(obj.get("y"))
        marker_truths.append((
            number, label if isinstance(label, str) and label else None,
            x if x is not None else math.nan, y if y is not None else math.nan,
        ))
    role = next((obj.get("role") for _, obj, kind, _ in parsed if kind == "session"), None)
    if not marker_truths and role != "calibration":
        origin = origin_of_records([obj for _, obj, _, _ in parsed])
        if origin in TRACK_ORIGINS and track_points > 0:
            out.add(
                "truth-track", INFO, 0,
                f"Wahrheitsspur: {track_points} Punkte (kind continuous), Herkunft {origin}; keine getippten Marker",
            )
        else:
            out.add("no-truth", WARNING, 0, "keine Wahrheitsmarke (truth ausser kind continuous); ohne sie gibt es keinen Positionsfehler")

    first_seen: Dict[str, Tuple[int, float, float]] = {}
    reported: set = set()
    for number, label, x, y in marker_truths:
        if label is None:
            continue
        if label not in first_seen:
            first_seen[label] = (number, x, y)
            continue
        first_line, fx, fy = first_seen[label]
        distance = math.hypot(x - fx, y - fy)
        if distance > limits.marker_move_warn_m and label not in reported:
            reported.add(label)
            out.add(
                "marker-moved", WARNING, number,
                f"Marker {label} in Zeile {first_line} bei ({fx:.1f} / {fy:.1f}) und in Zeile {number} bei "
                f"({x:.1f} / {y:.1f}), {distance:.1f} m auseinander",
            )

    duration = 0.0
    if stream:
        duration = stream[-1][1] - stream[0][1]
        if not time_errors and duration < limits.min_duration_s:
            out.add(
                "short-recording", WARNING, 0,
                f"Aufnahme dauert nur {_fmt(duration)} s (unter {limits.min_duration_s:.0f} s)",
            )
    stats = Stats(
        lines=non_empty,
        duration_s=round(duration, 3),
        measurements=len(measurements),
        marker_truths=len(marker_truths),
        max_measurement_gap_s=round(max_gap, 3),
        track_points=track_points,
    )
    ordered = sorted(out.findings, key=lambda f: (f.line, f.code))
    return TimelineReport(tuple(ordered), stats, dict(out.totals))


def validate_text(
    text: str,
    allowed_uuids: Iterable[str] = DEFAULT_ALLOWED_UUIDS,
    allow_free_text: bool = False,
    limits: Limits = DEFAULT_LIMITS,
) -> Tuple[List[Violation], TimelineReport]:
    """Anonymitaets-/Formatpruefung (`check_lines`) und Zeitachse einer Aufnahme."""
    lines = split_lines(text)
    return check_lines(lines, allowed_uuids, allow_free_text), check_timeline(lines, limits)


def _overflow_text(report: TimelineReport, code: str) -> str:
    kind = "Fehler" if any(f.code == code and f.severity == ERROR for f in report.findings) else "Hinweise"
    return f"... und {report.omitted(code)} weitere {kind} [{code}] (insgesamt {report.totals[code]})"


def notes_for_report(report: TimelineReport) -> List[str]:
    """Deutsche Hinweiszeilen (nur Warnungen) fuer Berichte, ohne Aufzaehlungszeichen. Leer ohne Warnung."""
    notes: List[str] = []
    codes: List[str] = []
    for finding in report.warnings:
        where = f"Zeile {finding.line}: " if finding.line else ""
        notes.append(f"{where}[{finding.code}] {finding.message}")
        if finding.code not in codes:
            codes.append(finding.code)
    for code in codes:
        if report.omitted(code):
            notes.append(_overflow_text(report, code))
    return notes


def error_lines(report: TimelineReport) -> List[str]:
    """`Zeile N: [code] Meldung` je Fehler, mit Hinweis auf nicht aufgelistete weitere."""
    lines = [f"Zeile {f.line}: [{f.code}] {f.message}" for f in report.errors]
    for code in sorted({f.code for f in report.errors}):
        if report.omitted(code):
            lines.append(_overflow_text(report, code))
    return lines


def _finding_json(finding: Finding) -> Dict[str, object]:
    return {"code": finding.code, "line": finding.line, "message": finding.message, "severity": finding.severity}


def _document(name: str, violations: Sequence[Violation], report: TimelineReport) -> Dict[str, object]:
    return {
        "errors": [_finding_json(f) for f in report.errors],
        "file": name,
        "infos": [_finding_json(f) for f in report.infos],
        "ok": not violations and not report.errors,
        "stats": {
            "durationS": report.stats.duration_s,
            "lines": report.stats.lines,
            "markerTruths": report.stats.marker_truths,
            "maxMeasurementGapS": report.stats.max_measurement_gap_s,
            "measurements": report.stats.measurements,
            "trackPoints": report.stats.track_points,
        },
        "totals": dict(sorted(report.totals.items())),
        "violations": [{"line": v.line, "reason": v.reason} for v in violations],
        "warnings": [_finding_json(f) for f in report.warnings],
    }


def main(argv: Optional[Sequence[str]] = None) -> int:
    parser = argparse.ArgumentParser(
        description="Prueft Navigationsaufzeichnungen (JSON Lines) auf Anonymitaet und Zeitachse.",
    )
    parser.add_argument("files", nargs="+", metavar="FILE", help="Aufzeichnung(en) (.jsonl)")
    parser.add_argument("--strict", action="store_true", help="auch Hinweise (Warnungen) gelten als Fehler (Exit 1)")
    parser.add_argument("--json", action="store_true", help="ein JSON-Dokument je Datei und Zeile, Schluessel sortiert")
    parser.add_argument("--allow-uuid", action="append", default=[], type=_parse_allowed_uuid, metavar="UUID",
                        help="zusaetzlich erlaubte UUID (nur Beacon-UUIDs; wiederholbar)")
    parser.add_argument("--allow-free-text", action="store_true",
                        help="Freitext in layout.shopName und event.plan[].title zulassen")
    args = parser.parse_args(argv)

    allowed = list(DEFAULT_ALLOWED_UUIDS) + list(args.allow_uuid)
    failed = False
    unreadable = False
    for name in args.files:
        try:
            text = Path(name).read_text(encoding="utf-8")
        except (OSError, UnicodeDecodeError) as error:
            print(f"Fehler: {name} ist nicht lesbar ({error})", file=sys.stderr)
            unreadable = True
            continue
        violations, report = validate_text(text, allowed, args.allow_free_text)
        ok = not violations and not report.errors
        if not ok or (args.strict and report.warnings):
            failed = True
        if args.json:
            print(json.dumps(_document(name, violations, report), sort_keys=True, ensure_ascii=False))
            continue
        for violation in violations:
            print(f"{name}:{violation.line}: {violation.reason}")
        for finding in report.findings:
            label = {ERROR: "Fehler", INFO: "Info"}.get(finding.severity, "Warnung")
            print(f"{name}:{finding.line}: {label} [{finding.code}] {finding.message}")
        for code in sorted(report.totals):
            if report.omitted(code):
                print(f"{name}: {_overflow_text(report, code)}")
        stats = report.stats
        if not ok:
            print(f"{name}: NICHT in Ordnung ({len(violations)} Verstoss/Verstoesse, {len(report.errors)} Zeitachsenfehler)")
        elif report.warnings:
            print(f"{name}: in Ordnung, {len(report.warnings)} Warnung(en) "
                  f"({stats.lines} Zeilen, {stats.duration_s:.0f} s, {stats.measurements} Messungen)")
        else:
            print(f"{name}: in Ordnung ({stats.lines} Zeilen, {stats.duration_s:.0f} s, {stats.measurements} Messungen)")

    if failed:
        return 1
    if unreadable:
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
