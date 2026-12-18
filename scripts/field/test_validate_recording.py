"""Tests fuer validate_recording.py (Task 1.1, 1.2, 2.3; openspec/changes/archive/2026-12-12-harden-field-scripts).

Alle Aufnahmen werden im Test aus synthetischen Zeilen gebaut. Keine echten Daten, keine Personenangaben.
"""

import contextlib
import io
import json
import sys
import tempfile
import unittest
from dataclasses import replace
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import make_synthetic_recordings  # noqa: E402
import make_synthetic_walk  # noqa: E402
import validate_recording as vr  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[2]
FIXTURES = REPO_ROOT / "swift" / "indooro-EinkaeuferFinal" / "NavigationFixtures"
SAMPLES_VALID = REPO_ROOT / "recording" / "schema" / "samples" / "valid"
T0 = 1_795_000_000.0
# Gueltige /3-Kopfzeilen aus den Konformanz-Beispielen (der strenge Pruefer kennt je Herkunft Pflichtfelder).
SAMPLE_HEADERS = {"simulated": "v3-simulated.jsonl", "external": "v3-external.jsonl", "measured": "v3-measured-minimal.jsonl"}


def render(*records):
    """Dicts als JSON-Zeilen."""
    return [json.dumps(record, sort_keys=True) for record in records]


def meas(t, beacon="Indooro1", rssi=-60):
    return {"type": "measurement", "t": t, "source": "ranging", "beacon": beacon, "rssi": rssi}


def truth(t, marker="M1", x=1.0, y=2.0, kind=None):
    record = {"type": "truth", "t": t, "x": x, "y": y}
    if marker is not None:
        record["marker"] = marker
    if kind is not None:
        record["kind"] = kind
    return record


def step(t):
    return {"type": "step", "t": t, "steps": 2}


def session(role="evaluation", t=T0, origin=None, schema="indooro-recording/2"):
    record = {"type": "session", "t": t, "schema": schema, "app": "Indooro 1.0",
              "deviceModel": "iPhone15,3", "os": "iOS 18.1", "scenario": "S2", "role": role}
    if origin is not None:
        record["origin"] = origin
    return record


def track_walk(origin, seconds=40, schema="indooro-recording/3", with_session=True):
    """Aufnahme mit einer kontinuierlichen truth-Zeile je Sekunde und ohne getippte Marker."""
    records = []
    if with_session and schema == "indooro-recording/3" and origin in SAMPLE_HEADERS:
        records.append(json.loads((SAMPLES_VALID / SAMPLE_HEADERS[origin]).read_text(encoding="utf-8").splitlines()[0]))
    elif with_session:
        records.append(session(origin=origin, schema=schema))
    records += [meas(T0 + s) for s in range(seconds)]
    records += [truth(T0 + s, None, float(s), 2.0, kind="continuous") for s in range(seconds)]
    return sorted(records, key=lambda record: record["t"])


def good_walk(extra=(), start=T0, seconds=40, skip=()):
    """Gueltige, nach t geordnete Aufnahme: Messung jede Sekunde (ausser `skip`), zwei Marker, dazu `extra`."""
    records = [truth(start, "M1")]
    records += [meas(start + s) for s in range(1, seconds) if s not in skip]
    records += [truth(start + seconds, "M2", 3.0, 2.0)]
    records += list(extra)
    return sorted(records, key=lambda record: record["t"])


def gap_walk(gap_s=14):
    """Gueltige Aufnahme mit genau einer Luecke im Messstrom von `gap_s` Sekunden (Sekunden 10 bis 10+gap_s)."""
    return good_walk(skip=range(11, 10 + gap_s))


def codes(report, severity=None):
    return sorted(f.code for f in report.findings if severity is None or f.severity == severity)


class TimelineRules(unittest.TestCase):
    def check(self, *records, limits=vr.DEFAULT_LIMITS):
        return vr.check_timeline(render(*records), limits)

    def test_clean_recording_has_no_finding(self):
        report = self.check(*good_walk())
        self.assertEqual(report.findings, ())

    def test_clock_back_is_error(self):
        report = self.check(*[meas(1000 + i) for i in range(61)], meas(990))
        errors = report.errors
        self.assertEqual([f.code for f in errors], ["time-backwards"])
        self.assertEqual(errors[0].line, 62)
        self.assertIn("990.0", errors[0].message)
        self.assertIn("1060.0", errors[0].message)

    def test_clock_back_reported_once_per_excursion(self):
        report = self.check(meas(1000), meas(1100), meas(1001), meas(1002), meas(1003), meas(1101))
        self.assertEqual(codes(report, "error"), ["time-backwards"])

    def test_clock_forward_is_error(self):
        report = self.check(meas(1000), meas(5000))
        self.assertEqual([(f.code, f.line) for f in report.errors], [("time-jump", 2)])

    def test_forward_exactly_at_limit_is_not_error(self):
        report = self.check(meas(1000), meas(1000 + 3600))
        self.assertNotIn("time-jump", codes(report))

    def test_steps_are_excluded_from_ordering(self):
        report = self.check(truth(T0), *[meas(T0 + s) for s in range(1, 10)], step(T0 + 6), meas(T0 + 10),
                            step(T0 + 99999), meas(T0 + 11))
        self.assertEqual(codes(report, "error"), [])
        self.assertNotIn("time-backwards-small", codes(report))

    def test_session_is_excluded_from_ordering(self):
        report = self.check(session(t=T0 + 5000), truth(T0), meas(T0 + 1))
        self.assertEqual(codes(report, "error"), [])

    def test_empty_file(self):
        for lines in ([], [""], ["", "  "]):
            report = vr.check_timeline(lines)
            self.assertEqual([(f.code, f.severity, f.line) for f in report.findings], [("empty", "error", 0)])

    def test_garbage_lines_do_not_raise(self):
        lines = ["[1]", '{"type":"measurement"}', "kein json", '{"type":"measurement","t":NaN}', '{"t":1}',
                 '{"type":5,"t":1}', '{"type":"measurement","t":true}', "null", '"text"', "{" * 5000]
        report = vr.check_timeline(lines)
        self.assertEqual(codes(report, "error"), [])
        self.assertNotIn("time-backwards", codes(report))
        self.assertNotIn("time-jump", codes(report))

    def test_non_string_input_does_not_raise(self):
        report = vr.check_timeline([None, 5, b"x"])  # type: ignore[list-item]
        self.assertEqual(codes(report, "error"), ["empty"])

    def test_small_backward_is_warning(self):
        report = self.check(*good_walk(), meas(T0 + 38.0))  # nach dem Ende angehaengt, 2 s zu frueh
        self.assertEqual(codes(report), ["time-backwards-small"])
        self.assertEqual(codes(report, "error"), [])

    def test_backward_within_tolerance_is_ignored(self):
        report = self.check(*good_walk(), meas(T0 + 39.5))  # 0,5 s zu frueh
        self.assertEqual(report.findings, ())

    def test_t_implausible_once_with_count(self):
        report = self.check(truth(1000), meas(1001), meas(1002), meas(1040))
        found = [f for f in report.findings if f.code == "t-implausible"]
        self.assertEqual(len(found), 1)
        self.assertEqual(found[0].line, 1)
        self.assertIn("4 Zeile", found[0].message)
        self.assertEqual(report.stats.lines, 4)

    def test_measurement_gap(self):
        report = self.check(*gap_walk())
        gaps = [f for f in report.findings if f.code == "measurement-gap"]
        self.assertEqual(len(gaps), 1)
        self.assertIn("14.0 s", gaps[0].message)
        self.assertEqual(report.errors, [])

    def test_gap_of_three_second_synthetic_example(self):
        report = self.check(truth(T0), meas(T0 + 1000 - 1000), meas(T0 + 1), meas(T0 + 2), meas(T0 + 16), truth(T0 + 40, "M2"))
        gaps = [f for f in report.findings if f.code == "measurement-gap"]
        self.assertEqual([f.line for f in gaps], [5])
        self.assertIn("14.0 s", gaps[0].message)

    def test_no_gap_at_exactly_ten_seconds(self):
        report = self.check(truth(T0), meas(T0 + 1), meas(T0 + 11), truth(T0 + 40, "M2"))
        self.assertNotIn("measurement-gap", codes(report))

    def test_no_measurement(self):
        report = self.check(truth(T0), truth(T0 + 40, "M2"))
        self.assertEqual(codes(report), ["no-measurement"])

    def test_no_truth(self):
        report = self.check(*[meas(T0 + s) for s in range(40)])
        self.assertEqual(codes(report), ["no-truth"])

    def test_no_truth_not_for_calibration(self):
        report = self.check(session("calibration"), *[meas(T0 + s) for s in range(40)])
        self.assertEqual(codes(report), [])

    def test_no_truth_for_role_evaluation(self):
        report = self.check(session("evaluation"), *[meas(T0 + s) for s in range(40)])
        self.assertEqual(codes(report), ["no-truth"])

    def test_continuous_truth_does_not_silence_no_truth_or_move(self):
        continuous = [truth(T0 + s, None, float(s), 2.0, kind="continuous") for s in range(40)]
        report = self.check(*sorted(continuous + [meas(T0 + s) for s in range(40)], key=lambda r: r["t"]))
        self.assertEqual(codes(report), ["no-truth"])

    def test_simulated_track_gives_info_not_warning(self):
        report = self.check(*track_walk("simulated"))
        self.assertEqual(codes(report), ["truth-track"])
        self.assertEqual(report.warnings, [])
        info = report.infos[0]
        self.assertEqual((info.severity, info.line), ("info", 0))
        self.assertIn("40 Punkte", info.message)
        self.assertIn("simulated", info.message)
        self.assertEqual(report.stats.track_points, 40)

    def test_external_track_gives_info(self):
        report = self.check(*track_walk("external"))
        self.assertEqual(codes(report), ["truth-track"])
        self.assertIn("external", report.infos[0].message)

    def test_measured_track_keeps_no_truth(self):
        report = self.check(*track_walk("measured"))
        self.assertEqual(codes(report), ["no-truth"])

    def test_unknown_origin_keeps_no_truth(self):
        for label, records in (
            ("schema /2", track_walk("simulated", schema="indooro-recording/2")),
            ("no session", track_walk("simulated", with_session=False)),
            ("origin lab", track_walk("lab")),
            ("no origin", track_walk(None)),
        ):
            with self.subTest(label):
                self.assertEqual(codes(self.check(*records)), ["no-truth"])

    def test_simulated_without_any_truth_keeps_no_truth(self):
        report = self.check(session(origin="simulated", schema="indooro-recording/3"), *[meas(T0 + s) for s in range(40)])
        self.assertEqual(codes(report), ["no-truth"])

    def test_calibration_with_simulated_track_is_silent(self):
        records = [session("calibration", origin="simulated", schema="indooro-recording/3")]
        records += track_walk("simulated", with_session=False)
        self.assertEqual(codes(self.check(*records)), [])

    def test_info_not_in_notes_for_report(self):
        report = self.check(*track_walk("simulated"))
        self.assertEqual(vr.notes_for_report(report), [])

    def test_tapped_truth_without_marker_counts(self):
        """Format /2 und aelter: getippte truth-Zeilen ohne marker (committed Fixture) sind Wahrheitsmarken."""
        report = self.check(*[meas(T0 + s) for s in range(40)], truth(T0 + 40, None), truth(T0 + 41, None, 9.0, 9.0))
        self.assertEqual(codes(report), [])
        self.assertEqual(report.stats.marker_truths, 2)

    def test_short_recording(self):
        report = self.check(truth(T0), meas(T0 + 1), meas(T0 + 5), truth(T0 + 10, "M2"))
        self.assertEqual(codes(report), ["short-recording"])

    def test_short_recording_not_reported_with_timeline_error(self):
        report = self.check(truth(T0), meas(T0 + 1), meas(T0 - 100))
        self.assertIn("time-backwards", codes(report, "error"))
        self.assertNotIn("short-recording", codes(report))

    def test_marker_pressed_twice_at_one_place(self):
        report = self.check(*good_walk([truth(T0 + 41, "M3", 4.0, 5.0), truth(T0 + 42, "M3", 4.2, 5.1)]))
        self.assertNotIn("marker-moved", codes(report))

    def test_marker_at_two_places(self):
        report = self.check(*good_walk([truth(T0 + 41, "M3", 4.0, 5.0), truth(T0 + 42, "M3", 9.0, 5.0)]))
        moved = [f for f in report.findings if f.code == "marker-moved"]
        self.assertEqual(len(moved), 1)
        self.assertIn("M3", moved[0].message)
        self.assertEqual(moved[0].line, 43)
        self.assertIn("Zeile 42", moved[0].message)

    def test_rssi_implausible(self):
        for value in (0, -111, 5):
            report = self.check(*good_walk([meas(T0 + 20.5, rssi=value)]))
            found = [f for f in report.findings if f.code == "rssi-implausible"]
            self.assertEqual(len(found), 1, value)
        for value in (-110, -20):
            report = self.check(*good_walk([meas(T0 + 20.5, rssi=value)]))
            self.assertNotIn("rssi-implausible", codes(report), value)

    def test_warning_cap_lists_five_and_counts_all(self):
        records = [truth(T0)]
        t = T0
        for _ in range(41):
            records.append(meas(t))
            t += 12.0
        records.append(truth(t, "M2"))
        report = self.check(*records)
        gaps = [f for f in report.findings if f.code == "measurement-gap"]
        self.assertEqual(len(gaps), 5)
        self.assertEqual(report.totals["measurement-gap"], 40)
        self.assertEqual(report.omitted("measurement-gap"), 35)
        self.assertTrue(any("insgesamt 40" in note for note in vr.notes_for_report(report)))

    def test_deterministic(self):
        lines = render(*good_walk([meas(T0 + 30.0), meas(T0 + 60.0)]))
        self.assertEqual(vr.check_timeline(lines), vr.check_timeline(lines))

    def test_limits_override_changes_threshold(self):
        records = gap_walk()
        self.assertIn("measurement-gap", codes(self.check(*records)))
        relaxed = replace(vr.DEFAULT_LIMITS, measurement_gap_warn_s=20.0)
        self.assertNotIn("measurement-gap", codes(self.check(*records, limits=relaxed)))

    def test_notes_for_report_only_warnings(self):
        report = self.check(truth(T0), truth(T0 + 40, "M2"))
        self.assertEqual(vr.notes_for_report(report), ["[no-measurement] " + report.findings[0].message])
        self.assertEqual(vr.notes_for_report(self.check(*good_walk())), [])

    def test_validate_text_combines_checker_and_timeline(self):
        text = "\n".join(render(*good_walk([{"type": "layout", "t": T0, "revision": 1, "deviceName": "X"}]))) + "\n"
        violations, report = vr.validate_text(text)
        self.assertTrue(violations)
        self.assertEqual(report.errors, [])


class CommandLine(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.root = Path(self._tmp.name)

    def tearDown(self):
        self._tmp.cleanup()

    def write(self, name, *records):
        path = self.root / name
        path.write_text("\n".join(render(*records)) + "\n", encoding="utf-8")
        return str(path)

    def run_main(self, *argv):
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            try:
                code = vr.main(list(argv))
            except SystemExit as exit_:
                code = exit_.code
        return code, out.getvalue(), err.getvalue()

    def test_clean_recording_exit_0(self):
        path = self.write("clean.jsonl", *good_walk())
        code, out, err = self.run_main(path)
        self.assertEqual((code, err), (0, ""))
        self.assertIn("in Ordnung", out)

    def test_committed_fixture_exit_0(self):
        fixture = FIXTURES / "synthetic" / "synthetic-testraum-2026-10-19-1.jsonl"
        code, out, _ = self.run_main(str(fixture))
        self.assertEqual(code, 0)
        self.assertIn("in Ordnung", out)

    def test_warning_only_and_strict(self):
        path = self.write("gap.jsonl", *gap_walk())
        code, out, _ = self.run_main(path)
        self.assertEqual(code, 0)
        self.assertIn("Warnung [measurement-gap]", out)
        self.assertEqual(self.run_main(path, "--strict")[0], 1)

    def test_timeline_error_exit_1(self):
        path = self.write("jump.jsonl", meas(T0), meas(T0 + 9000))
        code, out, _ = self.run_main(path)
        self.assertEqual(code, 1)
        self.assertIn(":2: Fehler [time-jump]", out)

    def test_anonymity_violation_exit_1_with_file_and_line(self):
        path = self.write("bad.jsonl", *good_walk([{"type": "layout", "t": T0, "revision": 1, "deviceName": "X"}]))
        code, out, _ = self.run_main(path)
        self.assertEqual(code, 1)
        self.assertIn("bad.jsonl:", out)
        self.assertRegex(out, r"bad\.jsonl:\d+: ")

    def test_empty_file_exit_1(self):
        path = self.root / "empty.jsonl"
        path.write_text("", encoding="utf-8")
        code, out, _ = self.run_main(str(path))
        self.assertEqual(code, 1)
        self.assertIn("[empty]", out)

    def test_directory_exit_2_single_line(self):
        code, out, err = self.run_main(str(self.root))
        self.assertEqual(code, 2)
        self.assertEqual(len(err.strip().splitlines()), 1)
        self.assertTrue(err.startswith("Fehler:"))
        self.assertNotIn("Traceback", out + err)

    def test_missing_and_binary_exit_2(self):
        binary = self.root / "bin.jsonl"
        binary.write_bytes(b"\xff\xfe\x00\x01")
        for path in (str(self.root / "fehlt.jsonl"), str(binary)):
            code, _, err = self.run_main(path)
            self.assertEqual(code, 2)
            self.assertTrue(err.startswith("Fehler:"))

    def test_info_does_not_fail_strict(self):
        path = self.write("sim.jsonl", *track_walk("simulated"))
        code, out, err = self.run_main(path, "--strict")
        self.assertEqual((code, err), (0, ""))
        self.assertIn("Info [truth-track]", out)
        self.assertNotIn("Warnung", out)
        self.assertIn("in Ordnung", out)

    def test_json_has_infos_and_track_points(self):
        path = self.write("sim.jsonl", *track_walk("simulated"))
        code, out, _ = self.run_main(path, "--json", "--strict")
        self.assertEqual(code, 0)
        document = json.loads(out)
        self.assertEqual([f["code"] for f in document["infos"]], ["truth-track"])
        self.assertEqual(document["infos"][0]["severity"], "info")
        self.assertEqual(document["warnings"], [])
        self.assertEqual(document["stats"]["trackPoints"], 40)
        self.assertEqual(self.run_main(path, "--json", "--strict")[1], out)

    def test_measured_track_still_warns_on_command_line(self):
        path = self.write("measured.jsonl", *track_walk("measured"))
        code, out, _ = self.run_main(path, "--strict")
        self.assertEqual(code, 1)
        self.assertIn("Warnung [no-truth]", out)

    FOREIGN_UUID = "1a2b3c4d-1111-2222-3333-444455556666"

    def test_allow_uuid_is_passed_through_to_the_anonymity_check(self):
        path = self.write("uuid.jsonl", *good_walk([meas(T0 + 20, beacon=self.FOREIGN_UUID)]))
        code, out, _ = self.run_main(path)
        self.assertEqual(code, 1)
        self.assertIn("UUID-aehnlicher Wert", out)
        self.assertEqual(self.run_main(path, "--allow-uuid", self.FOREIGN_UUID)[0], 0)
        # a malformed value is a usage error, not a silent pass
        with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit) as raised:
            vr.main(["--allow-uuid", "keine-uuid", path])
        self.assertEqual(raised.exception.code, 2)

    def test_allow_free_text_is_passed_through_to_the_anonymity_check(self):
        layout = {"type": "layout", "t": T0 + 20, "revision": 1, "shopName": "Mein Laden"}
        path = self.write("text.jsonl", *good_walk([layout]))
        code, out, _ = self.run_main(path)
        self.assertEqual(code, 1)
        self.assertIn("Freitext in 'shopName'", out)
        self.assertEqual(self.run_main(path, "--allow-free-text")[0], 0)

    def test_import_and_analysis_do_not_offer_the_allow_options(self):
        import analyze_walk
        import import_recordings
        calls = [
            (import_recordings.main, ["--site", "testraum", "--date", "2026-10-19", "--allow-uuid", self.FOREIGN_UUID]),
            (import_recordings.main, ["--site", "testraum", "--date", "2026-10-19", "--allow-free-text"]),
            (analyze_walk.main, ["--allow-uuid", self.FOREIGN_UUID]),
            (analyze_walk.main, ["--allow-free-text"]),
        ]
        for main, argv in calls:
            with self.subTest(main.__module__, argv=argv[-1]):
                with contextlib.redirect_stderr(io.StringIO()) as err, self.assertRaises(SystemExit) as raised:
                    main(argv)
                self.assertEqual(raised.exception.code, 2)
                self.assertIn("unrecognized arguments", err.getvalue())

    def test_json_is_deterministic_and_sorted(self):
        path = self.write("gap.jsonl", *gap_walk())
        first = self.run_main(path, "--json")
        second = self.run_main(path, "--json")
        self.assertEqual(first, second)
        document = json.loads(first[1])
        self.assertEqual(list(document), sorted(document))
        for key in ("file", "ok", "violations", "errors", "warnings", "stats"):
            self.assertIn(key, document)
        self.assertTrue(document["ok"])
        self.assertEqual(document["warnings"][0]["code"], "measurement-gap")


class Conformance(unittest.TestCase):
    """Committed und erzeugte Aufnahmen duerfen keinen Zeitachsenfehler haben; Warnungs-Codes sind festgeschrieben."""

    # Erwartete Warnungs-Codes je Quelle (Aufgabe 2.3). Aenderung hier = sichtbare Aenderung am Generator/Fixture.
    EXPECTED = {}

    def validate(self, name, text):
        violations, report = vr.validate_text(text)
        self.assertEqual(violations, [], name)
        self.assertEqual(report.errors, [], name)
        return sorted({f.code for f in report.warnings})

    def test_committed_navigation_fixtures(self):
        # Golden traces (EP-05, NavigationFixtures/golden/*.golden.jsonl) are replay outputs, not recordings.
        files = sorted(p for p in FIXTURES.rglob("*.jsonl") if not p.name.endswith(".golden.jsonl"))
        self.assertTrue(files)
        for path in files:
            with self.subTest(path.name):
                found = self.validate(path.name, path.read_text(encoding="utf-8"))
                self.assertEqual(found, self.EXPECTED.get(path.name, []), path.name)

    def test_synthetic_walk_generator(self):
        text = make_synthetic_walk.dump_lines(make_synthetic_walk.build_recording())
        found = self.validate("synthetic-walk", text)
        self.assertEqual(found, self.EXPECTED.get("synthetic-walk", []))

    def test_rehearsal_recordings(self):
        with tempfile.TemporaryDirectory() as tmp:
            written = make_synthetic_recordings.write_all(Path(tmp))
            files = sorted(Path(tmp).glob("*.jsonl"))
            self.assertGreaterEqual(len(files), 5, written)
            for path in files:
                with self.subTest(path.name):
                    found = self.validate(path.name, path.read_text(encoding="utf-8"))
                    self.assertEqual(found, self.EXPECTED.get(path.name, []), path.name)

    def test_schema_samples(self):
        if not SAMPLES_VALID.is_dir():
            self.skipTest("recording/schema/samples/valid nicht vorhanden")
        files = sorted(SAMPLES_VALID.glob("*.jsonl"))
        self.assertTrue(files)
        for path in files:
            with self.subTest(path.name):
                report = vr.check_timeline(vr.split_lines(path.read_text(encoding="utf-8")))
                self.assertEqual(report.errors, [], path.name)

    def test_fixture_with_clock_jump_would_fail(self):
        lines = render(*[meas(T0 + s) for s in range(5)], meas(T0 + 7200))
        report = vr.check_timeline(lines)
        self.assertEqual(codes(report, "error"), ["time-jump"])


if __name__ == "__main__":
    unittest.main()
