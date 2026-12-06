"""CLI-Tests fuer die Optionen von anonymize_recording.py (EP-65). Nur synthetische Zeilen, keine Felddaten."""

import contextlib
import hashlib
import io
import json
import shutil
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import analyze_walk as aw  # noqa: E402
import anonymize_recording as anonymizer  # noqa: E402
import check_recording_anonymized as checker  # noqa: E402
import import_recordings as importer  # noqa: E402
import make_synthetic_recordings as msr  # noqa: E402
import validate_recording as validator  # noqa: E402
from test_analyze_walk import SYNTHETIC_LAYOUT, stub_runner  # noqa: E402

SAMPLES = Path(__file__).resolve().parents[2] / "recording" / "schema" / "samples" / "valid"

# SHA-256 der Ausgabe des Werkzeugs OHNE Optionen fuer die erzeugten Aufnahmen, aufgezeichnet vor EP-65.
GOLDEN_DEFAULT_SHA256 = {
    "rehearsal-calibration-1.jsonl": "9b6fc1d63e5053c2e22cffe2a3ae06f3ffac04987105020bb6c016856fddd457",
    "rehearsal-eval-1.jsonl": "c1a857d5f56dfb911d7cdfb7b9cd9cebef1ba87dd818c7d0404aa06c73301f08",
    "rehearsal-eval-2.jsonl": "65d4c59e74c8b6b566062f62390d02e5585c833067e279fb8d6ad373648b5812",
    "rehearsal-eval-3.jsonl": "1428f60f89ec21f17b851e3adae28ad6ca84c1576272a433823692216144344f",
    "rehearsal-eval-bad-beacon4.jsonl": "115016539e75fd30ca80d1e9c9b88bfe9e1ee730ece935c4e9f31bf34347dded",
}

SHOP = "Mein Testladen"
TITLES = ("Brot", "Milch", "Kaese")
SESSION = ('{"app":"Indooro 1.0","deviceModel":"iPhone15,3","os":"iOS 18.1.1","role":"evaluation","scenario":"S1",'
           '"schema":"indooro-recording/2","t":1792000000,"type":"session"}')


def recording_lines(extra=()):
    plan = ",".join(f'{{"id":"s{i}","title":"{title}","x":{i},"y":2}}' for i, title in enumerate(TITLES, 1))
    lines = [
        SESSION,
        f'{{"revision":1,"shopName":"{SHOP}","t":1792000000,"type":"layout"}}',
        f'{{"kind":"startTour","plan":[{plan}],"t":1792000001,"type":"event"}}',
        '{"marker":"M1","t":1792000002,"type":"truth","x":1,"y":2}',
        '{"beacon":"Indooro1","rssi":-60,"source":"rssi","t":1792000003.5,"type":"measurement"}',
        '{"major":7,"minor":99,"rssi":-70,"t":1792000004,"type":"scan"}',
        '{"major":8,"minor":12,"rssi":-80,"t":1792000005,"type":"scan"}',
        '{"major":7,"minor":99,"rssi":-71,"t":1792000006,"type":"scan"}',
        '{"major":7,"minor":99,"rssi":-72,"t":1792000007,"type":"scan"}',
        '{"marker":"M2","t":1792000060.5,"type":"truth","x":3,"y":2}',
    ]
    return lines + list(extra)


class CliCase(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self._tmp.name)
        self.addCleanup(self._tmp.cleanup)

    def write_input(self, lines, name="in.jsonl"):
        path = self.dir / name
        path.write_text("\n".join(lines) + "\n", encoding="utf-8")
        return path

    def run_tool(self, *argv):
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = anonymizer.main([str(a) for a in argv])
        return code, out.getvalue(), err.getvalue()

    def anonymise(self, lines, *options, name="out.jsonl"):
        source = self.write_input(lines)
        target = self.dir / name
        code, out, err = self.run_tool(source, target, *options)
        return code, target, out, err

    @staticmethod
    def read(path):
        return [json.loads(x) for x in path.read_text(encoding="utf-8").split("\n") if x]

    def manifest_of(self, target):
        return json.loads(Path(str(target) + ".anonymisation.json").read_text(encoding="utf-8"))


class DefaultUnchangedTests(CliCase):
    def test_golden_synthetic_recordings_without_options(self):
        generated = self.dir / "generated"
        msr.write_all(generated)
        self.assertEqual(sorted(p.name for p in generated.iterdir()), sorted(GOLDEN_DEFAULT_SHA256))
        for name, expected in GOLDEN_DEFAULT_SHA256.items():
            target = self.dir / f"out-{name}"
            code, _, err = self.run_tool(generated / name, target)
            self.assertEqual(code, 0, err)
            self.assertEqual(hashlib.sha256(target.read_bytes()).hexdigest(), expected, name)

    def test_anonymize_lines_equals_default_pipeline(self):
        lines = recording_lines(["{broken", "", "[1,2]"])
        self.assertEqual(anonymizer.anonymize_lines(lines), anonymizer.anonymise(lines, anonymizer.AnonymiseOptions()).lines)

    def test_default_output_equals_the_pre_ep65_function(self):
        def reference(line):  # Kopie von anonymize_line vor EP-65
            text = line.rstrip("\r\n")
            if not text.strip():
                return text
            try:
                obj = json.loads(text)
            except ValueError:
                return line
            if not isinstance(obj, dict):
                return line
            if obj.get("type") == "layout":
                obj.pop("shopName", None)
            elif obj.get("type") == "event" and isinstance(obj.get("plan"), list):
                for stop in obj["plan"]:
                    if isinstance(stop, dict) and "title" in stop and isinstance(stop.get("id"), str):
                        stop["title"] = f"stop-{stop['id']}"
            return json.dumps(obj, sort_keys=True, separators=(",", ":"), ensure_ascii=False)

        lines = recording_lines(["{broken", "", "  ", "[1,2]", '{ "type": "truth", "t": 1, "x": "ä" }', "42\r"])
        self.assertEqual(anonymizer.anonymize_lines(lines), [reference(x) for x in lines])

    def test_import_unchanged_and_no_manifest(self):
        incoming, recordings = self.dir / "incoming", self.dir / "recordings"
        incoming.mkdir()
        text = "\n".join([
            '{"revision":1,"shopName":"Mein Laden","t":1000000,"type":"layout"}',
            '{"beacon":"Indooro1","rssi":-60,"source":"rssi","t":1000001,"type":"measurement"}',
            '{"kind":"startTour","plan":[{"id":"shelf-3","title":"Brot","x":30.5,"y":9.5}],"t":1000002,"type":"event"}',
            '{"t":1000003,"type":"truth","x":10.5,"y":9.5}',
        ]) + "\n"
        (incoming / "a.jsonl").write_text(text, encoding="utf-8")
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = importer.main(["--site", "testraum", "--date", "2026-10-20", "--incoming", str(incoming),
                                  "--recordings", str(recordings)])
        self.assertEqual(code, 0, out.getvalue())
        self.assertEqual([p.name for p in recordings.iterdir()], ["testraum-2026-10-20-1.jsonl"])
        written = (recordings / "testraum-2026-10-20-1.jsonl").read_text(encoding="utf-8")
        self.assertEqual(written, "\n".join(anonymizer.anonymize_lines(text.split("\n")[:-1])) + "\n")
        self.assertNotIn("Mein Laden", written)


class TimeTests(CliCase):
    def test_epoch_times_become_relative_with_the_same_spacing(self):
        code, target, _, err = self.anonymise(recording_lines(), "--time", "relative")
        self.assertEqual(code, 0, err)
        before = [json.loads(x)["t"] for x in recording_lines()]
        after = [x["t"] for x in self.read(target)]
        self.assertEqual((min(after), max(after)), (0.0, 60.5))
        for (a, b), (c, d) in zip(zip(before, before[1:]), zip(after, after[1:])):
            self.assertAlmostEqual(b - a, d - c, delta=1e-6)

    def test_without_option_t_is_unchanged(self):
        code, target, _, _ = self.anonymise(recording_lines())
        self.assertEqual(code, 0)
        self.assertEqual(self.read(target)[0]["t"], 1792000000)

    def test_second_run_changes_nothing(self):
        code, first, _, _ = self.anonymise(recording_lines(), "--time", "relative", name="first.jsonl")
        self.assertEqual(code, 0)
        code, _, _ = self.run_tool(first, self.dir / "second.jsonl", "--time", "relative")
        self.assertEqual(code, 0)
        self.assertEqual(first.read_bytes(), (self.dir / "second.jsonl").read_bytes())

    def test_output_passes_checker_and_timeline_validator(self):
        generated = self.dir / "generated"
        msr.write_all(generated)
        source = generated / "rehearsal-eval-1.jsonl"
        target = self.dir / "rel.jsonl"
        self.assertEqual(self.run_tool(source, target, "--time", "relative", "--scan-ids", "pseudonymise",
                                       "--seed", "1", "--coarsen-session")[0], 0)
        lines = checker.split_lines(target.read_text(encoding="utf-8"))
        self.assertEqual(checker.check_lines(lines), [])
        with contextlib.redirect_stdout(io.StringIO()):
            code = validator.main([str(target)])
        self.assertEqual(code, 0)

    def test_analysis_result_is_unchanged_by_the_shift(self):
        generated = self.dir / "generated"
        msr.write_all(generated)
        source = generated / "rehearsal-eval-1.jsonl"
        shifted = self.dir / "shifted.jsonl"
        code, _, err = self.run_tool(source, shifted, "--time", "relative", "--scan-ids", "pseudonymise",
                                     "--seed", "1", "--coarsen-session")
        self.assertEqual(code, 0, err)
        reports = []
        for path in (source, shifted):
            work = self.dir / f"work-{path.stem}"
            calls = []
            _, report = aw.analyze(path, site="testraum", layout=SYNTHETIC_LAYOUT, markers=None, out=None, work_dir=work,
                                   min_window=20.0, position_source="est", runner=stub_runner(calls))
            reports.append(report)
        original, relative = reports

        def normalised(report, stem):
            text = report.replace(stem, "NAME")
            if "## Aufnahmequalitaet" in text:  # t nahe 0 ist fuer validate_recording ein Hinweis (t-implausible)
                start = text.index("## Aufnahmequalitaet")
                text = text[:start] + text[text.index("## ", start + 3):]
            return [x for x in text.splitlines() if not any(t in x for t in ("1970-", "2026-", "2027-", ".jsonl", "work-"))]
        self.assertEqual(normalised(original, "rehearsal-eval-1"), normalised(relative, "shifted"))
        self.assertIn("t-implausible", relative)
        relative = relative.splitlines()
        self.assertTrue(any("REPLAY stub" in x for x in relative))


class ScanTests(CliCase):
    def scan_pairs(self, target):
        return [(x["major"], x["minor"]) for x in self.read(target) if x["type"] == "scan"]

    def test_pseudonymise_hides_original_pairs_and_keeps_structure(self):
        code, target, _, err = self.anonymise(recording_lines(), "--scan-ids", "pseudonymise", "--seed", "1")
        self.assertEqual(code, 0, err)
        pairs = self.scan_pairs(target)
        self.assertEqual(len(pairs), 4)
        self.assertNotIn((7, 99), pairs)
        self.assertNotIn((8, 12), pairs)
        self.assertEqual(pairs[0], pairs[2])
        self.assertEqual(pairs[0], pairs[3])
        self.assertNotEqual(pairs[0], pairs[1])
        scans = [x for x in self.read(target) if x["type"] == "scan"]
        self.assertEqual([x["rssi"] for x in scans], [-70, -80, -71, -72])
        self.assertEqual([x["t"] for x in scans], [1792000004, 1792000005, 1792000006, 1792000007])

    def test_layout_beacon_ids_stay(self):
        code, target, _, _ = self.anonymise(recording_lines(), "--scan-ids", "pseudonymise", "--seed", "1")
        self.assertEqual(code, 0)
        self.assertIn("Indooro1", [x.get("beacon") for x in self.read(target)])

    def test_same_seed_same_output_different_seed_differs(self):
        _, a, _, _ = self.anonymise(recording_lines(), "--scan-ids", "pseudonymise", "--seed", "1", name="a.jsonl")
        _, b, _, _ = self.anonymise(recording_lines(), "--scan-ids", "pseudonymise", "--seed", "1", name="b.jsonl")
        _, c, _, _ = self.anonymise(recording_lines(), "--scan-ids", "pseudonymise", "--seed", "2", name="c.jsonl")
        self.assertEqual(a.read_bytes(), b.read_bytes())
        self.assertNotEqual(self.scan_pairs(a), self.scan_pairs(c))

    def test_without_seed_pairs_are_random_but_hidden(self):
        code, target, out, err = self.anonymise(recording_lines(), "--scan-ids", "pseudonymise")
        self.assertEqual(code, 0, err)
        self.assertNotIn((7, 99), self.scan_pairs(target))
        self.assertNotIn("99", out + err)

    def test_mapping_is_neither_printed_nor_stored(self):
        code, target, out, err = self.anonymise(recording_lines(), "--scan-ids", "pseudonymise", "--seed", "1")
        self.assertEqual(code, 0)
        new_pairs = self.scan_pairs(target)
        manifest_text = Path(str(target) + ".anonymisation.json").read_text(encoding="utf-8")
        for major, minor in new_pairs + [(7, 99), (8, 12)]:
            for text in (out, err, manifest_text):
                self.assertNotIn(f'"major":{major}', text)
        self.assertNotIn('"seed"', manifest_text)
        self.assertEqual(sorted(p.name for p in self.dir.iterdir()),
                         ["in.jsonl", "out.jsonl", "out.jsonl.anonymisation.json"])

    def test_drop_removes_all_scan_lines(self):
        code, target, _, _ = self.anonymise(recording_lines(), "--scan-ids", "drop")
        self.assertEqual(code, 0)
        types = [x["type"] for x in self.read(target)]
        self.assertNotIn("scan", types)
        self.assertEqual(len(types), len(recording_lines()) - 4)
        steps = {s["id"]: s["count"] for s in self.manifest_of(target)["steps"]}
        self.assertEqual(steps["scan-drop"], 4)

    def test_seed_without_pseudonymise_is_a_usage_error(self):
        for options in (("--seed", "5"), ("--seed", "5", "--scan-ids", "drop"), ("--seed", "5", "--scan-ids", "keep")):
            code, target, _, err = self.anonymise(recording_lines(), *options)
            self.assertEqual(code, 2, options)
            self.assertFalse(target.exists())
            self.assertFalse(Path(str(target) + ".anonymisation.json").exists())

    def test_invalid_option_values_exit_two(self):
        for options in (("--time", "random"), ("--scan-ids", "hash"), ("--seed", "x"), ("--bogus",)):
            code, target, _, _ = self.anonymise(recording_lines(), *options)
            self.assertEqual(code, 2, options)
            self.assertFalse(target.exists())


class SessionTests(CliCase):
    def test_hardware_model_and_os_are_reduced(self):
        code, target, _, err = self.anonymise(recording_lines(), "--coarsen-session")
        self.assertEqual(code, 0, err)
        session = self.read(target)[0]
        self.assertEqual((session["deviceModel"], session["os"]), ("iPhone", "iOS 18"))
        self.assertEqual(checker.check_lines(checker.split_lines(target.read_text(encoding="utf-8"))), [])

    def test_simulated_session_is_untouched(self):
        lines = (SAMPLES / "v3-simulated.jsonl").read_text(encoding="utf-8").split("\n")[:-1]
        code, target, _, err = self.anonymise(lines, "--coarsen-session")
        self.assertEqual(code, 0, err)
        self.assertEqual(self.read(target)[0], json.loads(lines[0]))
        steps = {s["id"]: s["count"] for s in self.manifest_of(target)["steps"]}
        self.assertEqual(steps["session-coarsen"], 0)


class DeniedKeyTests(CliCase):
    LINES = [SESSION.replace('"deviceModel"', '"deviceName":"Max Muster iPhone","deviceModel"')]

    def test_without_option_the_key_is_rejected_and_named(self):
        code, target, out, _ = self.anonymise(self.LINES)
        self.assertEqual(code, 1)
        self.assertIn("deviceName", out)
        self.assertFalse(target.exists())

    def test_with_option_the_key_is_removed_not_hashed(self):
        code, target, out, err = self.anonymise(self.LINES, "--drop-denied-keys")
        self.assertEqual(code, 0, out + err)
        text = target.read_text(encoding="utf-8")
        self.assertNotIn("deviceName", text)
        self.assertNotIn("Max Muster", text)
        manifest_text = Path(str(target) + ".anonymisation.json").read_text(encoding="utf-8")
        self.assertNotIn("Max Muster", manifest_text)
        step = {s["id"]: s for s in json.loads(manifest_text)["steps"]}["drop-denied-keys"]
        self.assertEqual((step["count"], step["keys"]), (1, {"deviceName": 1}))


class ManifestTests(CliCase):
    def test_content_and_no_removed_value(self):
        code, target, _, err = self.anonymise(recording_lines(), "--scan-ids", "pseudonymise", "--seed", "1",
                                              "--coarsen-session")
        self.assertEqual(code, 0, err)
        text = Path(str(target) + ".anonymisation.json").read_text(encoding="utf-8")
        manifest = json.loads(text)
        self.assertEqual(manifest["format"], "indooro-anonymisation-manifest/1")
        self.assertEqual(manifest["schema"], "indooro-recording/2")
        self.assertEqual(manifest["origin"], "unknown")
        self.assertEqual(manifest["checker"], "passed")
        steps = {s["id"]: s["count"] for s in manifest["steps"]}
        self.assertEqual(steps, {"free-text": 4, "scan-pseudonymise": 4, "session-coarsen": 1})
        self.assertEqual(manifest["input"]["lines"], len(recording_lines()))
        self.assertEqual(manifest["input"]["lineTypes"]["scan"], 4)
        self.assertEqual(manifest["output"]["sha256"], hashlib.sha256(target.read_bytes()).hexdigest())
        self.assertEqual(manifest["input"]["sha256"], hashlib.sha256((self.dir / "in.jsonl").read_bytes()).hexdigest())
        self.assertTrue(text.endswith("\n"))
        for forbidden in (SHOP, *TITLES, "iPhone15", "18.1.1", '"major"', '"minor"', "in.jsonl", "out.jsonl",
                          str(self.dir), '"seed"'):
            self.assertNotIn(forbidden, text)
        self.assertNotRegex(text, r'"(7|8|99|12)"')
        self.assertEqual(text, json.dumps(manifest, sort_keys=True, separators=(",", ":"), ensure_ascii=False) + "\n")

    def test_selected_step_with_nothing_to_do_has_count_zero_and_unselected_is_absent(self):
        code, target, _, _ = self.anonymise(recording_lines()[:6], "--time", "relative", "--scan-ids", "drop")
        self.assertEqual(code, 0)
        steps = {s["id"]: s["count"] for s in self.manifest_of(target)["steps"]}
        self.assertEqual(steps, {"free-text": 4, "scan-drop": 1, "time-relative": 5})

    def test_custom_manifest_path(self):
        source = self.write_input(recording_lines())
        custom = self.dir / "meta.json"
        code, _, _ = self.run_tool(source, self.dir / "out.jsonl", "--manifest", custom)
        self.assertEqual(code, 0)
        self.assertTrue(custom.is_file())
        self.assertFalse((self.dir / "out.jsonl.anonymisation.json").exists())

    def test_existing_manifest_exits_two_and_changes_nothing(self):
        source = self.write_input(recording_lines())
        target = self.dir / "out.jsonl"
        manifest = Path(str(target) + ".anonymisation.json")
        manifest.write_text("keep\n", encoding="utf-8")
        code, _, err = self.run_tool(source, target)
        self.assertEqual(code, 2)
        self.assertIn("existiert bereits", err)
        self.assertFalse(target.exists())
        self.assertEqual(manifest.read_text(encoding="utf-8"), "keep\n")

    def test_manifest_write_failure_removes_the_output(self):
        source = self.write_input(recording_lines())
        target = self.dir / "out.jsonl"
        code, _, err = self.run_tool(source, target, "--manifest", self.dir / "missing-folder" / "m.json")
        self.assertEqual(code, 2)
        self.assertFalse(target.exists())
        self.assertIn("Manifest", err)

    def test_manifest_path_equal_to_output_or_input_is_refused(self):
        source = self.write_input(recording_lines())
        target = self.dir / "out.jsonl"
        for clash in (target, source):
            code, _, _ = self.run_tool(source, target, "--manifest", clash)
            self.assertEqual(code, 2)
            self.assertFalse(target.exists())


class FailureTests(CliCase):
    def test_remaining_violation_writes_nothing(self):
        lines = recording_lines(['{"foo":1,"t":1792000010,"type":"truth","x":1,"y":2}'])
        code, target, out, _ = self.anonymise(lines, "--time", "relative", "--scan-ids", "pseudonymise", "--seed", "1",
                                              "--coarsen-session", "--drop-denied-keys")
        self.assertEqual(code, 1)
        self.assertIn(":11:", out)
        self.assertFalse(target.exists())
        self.assertFalse(Path(str(target) + ".anonymisation.json").exists())

    def test_unreadable_input_and_same_path_and_existing_output_exit_two(self):
        self.assertEqual(self.run_tool(self.dir / "nope.jsonl", self.dir / "o.jsonl")[0], 2)
        source = self.write_input(recording_lines())
        self.assertEqual(self.run_tool(source, source)[0], 2)
        existing = self.dir / "existing.jsonl"
        existing.write_text("keep\n", encoding="utf-8")
        self.assertEqual(self.run_tool(source, existing)[0], 2)
        self.assertEqual(existing.read_text(encoding="utf-8"), "keep\n")

    def test_guard_rejection_writes_nothing_and_exits_one(self):
        source = self.write_input(recording_lines())
        target = self.dir / "out.jsonl"
        original = anonymizer.steps.drop_scan_lines
        def evil(lines):
            result, count = original(lines)
            result[0] = dict(result[0], origin="measured")
            return result, count
        anonymizer.steps.drop_scan_lines = evil
        try:
            code, out, err = self.run_tool(source, target, "--scan-ids", "drop")
        finally:
            anonymizer.steps.drop_scan_lines = original
        self.assertEqual(code, 1)
        self.assertIn("origin changed", out + err)
        self.assertFalse(target.exists())
        self.assertFalse(Path(str(target) + ".anonymisation.json").exists())


class ProvenanceTests(CliCase):
    def test_old_recording_stays_unknown_and_is_not_upgraded(self):
        code, target, _, _ = self.anonymise(recording_lines(), "--time", "relative", "--scan-ids", "pseudonymise",
                                            "--seed", "1", "--coarsen-session", "--drop-denied-keys")
        self.assertEqual(code, 0)
        session = self.read(target)[0]
        self.assertNotIn("origin", session)
        self.assertEqual(session["schema"], "indooro-recording/2")
        self.assertEqual(self.manifest_of(target)["origin"], "unknown")

    def test_idempotent_default_run(self):
        code, first, _, _ = self.anonymise(recording_lines(), name="first.jsonl")
        self.assertEqual(code, 0)
        self.assertEqual(self.run_tool(first, self.dir / "second.jsonl")[0], 0)
        self.assertEqual(first.read_bytes(), (self.dir / "second.jsonl").read_bytes())


class V3SampleTests(CliCase):
    ALL = ("--time", "relative", "--scan-ids", "pseudonymise", "--seed", "1", "--coarsen-session", "--drop-denied-keys")

    def sample(self, name):
        return (SAMPLES / f"{name}.jsonl").read_text(encoding="utf-8").split("\n")[:-1]

    def test_origin_source_and_checker_survive_all_options(self):
        for name, origin in (("v3-measured-all-lines", "measured"), ("v3-measured-shadow", "measured"),
                             ("v3-simulated", "simulated"), ("v3-external", "external")):
            with self.subTest(name):
                lines = self.sample(name)
                code, target, out, err = self.anonymise(lines, *self.ALL, name=f"{name}-out.jsonl")
                self.assertEqual(code, 0, out + err)
                before, after = json.loads(lines[0]), self.read(target)[0]
                for key in ("schema", "origin", "source", "beacons", "environment", "scenario", "role", "shadowMode"):
                    self.assertEqual(before.get(key), after.get(key), key)
                self.assertEqual(self.manifest_of(target)["origin"], origin)
                self.assertEqual(self.manifest_of(target)["schema"], "indooro-recording/3")
                self.assertEqual(checker.check_lines(checker.split_lines(target.read_text(encoding="utf-8"))), [])
                markers = lambda ls: [x.get("marker") for x in ls if x.get("type") == "truth"]
                self.assertEqual(markers([json.loads(x) for x in lines]), markers(self.read(target)))

    def test_measured_receiver_equals_coarse_device_model(self):
        code, target, _, err = self.anonymise(self.sample("v3-measured-all-lines"), "--coarsen-session")
        self.assertEqual(code, 0, err)
        session = self.read(target)[0]
        self.assertEqual((session["deviceModel"], session["receiver"], session["os"]), ("iPhone", "iPhone", "iOS 18"))

    def test_simulated_and_external_sessions_identical_with_coarsen_only(self):
        for name in ("v3-simulated", "v3-external"):
            lines = self.sample(name)
            code, target, _, err = self.anonymise(lines, "--coarsen-session", name=f"{name}-c.jsonl")
            self.assertEqual(code, 0, err)
            self.assertEqual(self.read(target)[0], json.loads(lines[0]))


if __name__ == "__main__":
    unittest.main()
