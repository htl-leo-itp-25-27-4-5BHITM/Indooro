"""Schlechte Eingaben fuer alle Kommandozeilenwerkzeuge (Task 1.3, openspec/changes/archive/2026-12-12-harden-field-scripts, Design D5).

Tabellentest: je Werkzeug und Eingabeart (fehlend, Ordner, binaer, leer, `"t":NaN`) muss `main` einen dokumentierten
Exit-Code liefern und darf keinen Traceback ausgeben. Regressionsschutz fuer das geprobte Verhalten, keine neue Funktion.
Die Swift-Schritte sind durch Runner ersetzt, die ausfallen; echte Aufnahmen und Personendaten kommen nicht vor.
"""

import contextlib
import io
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import analyze_walk  # noqa: E402
import check_recording_anonymized  # noqa: E402
import compare_positioning  # noqa: E402
import evaluate_field_day  # noqa: E402
import field_stats  # noqa: E402
import import_recordings  # noqa: E402
import positioning_verdict  # noqa: E402
import validate_recording  # noqa: E402

LAYOUT = Path(__file__).resolve().parent / "fixtures" / "synthetic" / "layout-spar-leonding-002.json"
NAN_LINE = '{"type":"measurement","t":NaN,"source":"ranging","beacon":"Indooro1","rssi":-60}\n'
KINDS = ("missing", "directory", "binary", "empty", "nan")


def failing_runner(*_args, **_kwargs):
    raise analyze_walk.AnalysisError("Swift-Schritt im Test nicht verfuegbar", 1)


def make_input(kind, root):
    path = root / "bad.jsonl"
    if kind == "directory":
        path.mkdir()
    elif kind == "binary":
        path.write_bytes(b"\xff\xfe\x00\x01\x80\x81")
    elif kind == "empty":
        path.write_text("", encoding="utf-8")
    elif kind == "nan":
        path.write_text(NAN_LINE, encoding="utf-8")
    return path


def _import_argv(path, root):
    incoming = root / "incoming"
    incoming.mkdir()
    if path.exists():
        (path.rename(incoming / path.name))
    return ["--site", "testraum", "--date", "2026-10-20", "--incoming", str(incoming),
            "--recordings", str(root / "recordings"), "--dry-run"]


# Werkzeug -> (main, argv-Bauer, erlaubte Exit-Codes)
TOOLS = {
    "check_recording_anonymized": (check_recording_anonymized.main, lambda p, r: [str(p)], {0, 1, 2}),
    "validate_recording": (validate_recording.main, lambda p, r: [str(p)], {0, 1, 2}),
    "import_recordings": (import_recordings.main, _import_argv, {0, 1, 2}),
    "analyze_walk": (
        lambda argv: analyze_walk.main(argv, runner=failing_runner),
        lambda p, r: [str(p), "--layout", str(LAYOUT), "--work-dir", str(r / "work"), "--out", str(r / "report.md")],
        {1, 2},
    ),
    "compare_positioning": (
        lambda argv: compare_positioning.main(argv, runner=failing_runner),
        lambda p, r: [str(p), "--layout", str(LAYOUT), "--work-dir", str(r / "work")],
        {1, 2},
    ),
    "field_stats": (field_stats.main, lambda p, r: ["--ticks", str(p)], {1, 2}),
    "positioning_verdict": (positioning_verdict.main, lambda p, r: [str(p)], {1, 2}),
    "evaluate_field_day": (
        lambda argv: evaluate_field_day.main(
            argv, replay_runner=failing_runner, compare_runner=failing_runner, shadow=lambda *a: None),
        lambda p, r: [str(p), "--layout", str(LAYOUT), "--out", str(r / "out"), "--offline", "--no-lab-import"],
        {1, 2},
    ),
}


class ToolRunner(unittest.TestCase):
    def run_tool(self, name, kind):
        main, build_argv, _ = TOOLS[name]
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            path = make_input(kind, root)
            argv = build_argv(path, root)
            out, err = io.StringIO(), io.StringIO()
            with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
                try:
                    code = main(argv)
                except SystemExit as exit_:
                    code = exit_.code
            return code, out.getvalue(), err.getvalue()


class BadInputs(ToolRunner):
    """Die Tests je Werkzeug und Eingabeart werden unten erzeugt."""


def _make_test(name, kind):
    def test(self):
        code, out, err = self.run_tool(name, kind)
        self.assertIn(code, TOOLS[name][2], f"{name} / {kind}: Exit {code}\n{out}\n{err}")
        self.assertNotIn("Traceback", out + err, f"{name} / {kind}")

    return test


for _name in TOOLS:
    for _kind in KINDS:
        setattr(BadInputs, f"test_{_name}_{_kind}", _make_test(_name, _kind))


class EmptyFile(ToolRunner):
    """Der Pruefer meldet die leere Datei nicht mehr als in Ordnung (der Import lehnt sie schon lange ab)."""

    def test_empty_file_is_not_clean_in_validator(self):
        code, out, _ = self.run_tool("validate_recording", "empty")
        self.assertEqual(code, 1)
        self.assertIn("empty", out)


if __name__ == "__main__":
    unittest.main()
