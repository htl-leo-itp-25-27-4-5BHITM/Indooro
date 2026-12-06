"""Tests fuer recording_origin.py: gemeinsame Herkunftstabelle und Annotation der Vergleichsdatei."""

import json
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import recording_origin as ro  # noqa: E402

TABLE = HERE.parents[1] / "recording" / "schema" / "origin-resolution.json"
SAMPLES = HERE.parents[1] / "recording" / "schema" / "samples"


class OriginTableTests(unittest.TestCase):
    def test_every_case_of_the_shared_table_passes(self):
        cases = json.loads(TABLE.read_text(encoding="utf-8"))["cases"]
        self.assertGreaterEqual(len(cases), 15)
        for case in cases:
            session = None
            if case["schema"] is not None:
                session = {"type": "session", "t": 0, "schema": case["schema"]}
                if case.get("origin") is not None:
                    session["origin"] = case["origin"]
            try:
                actual = ro.resolve_origin(session, case["fileName"])
            except ro.UnrecognizedOrigin:
                actual = "error"
            self.assertEqual(actual, case["expected"], case["id"])

    def test_file_name_is_ignored(self):
        legacy = {"schema": "indooro-recording/2"}
        for name in ("rehearsal-a.jsonl", "synthetic-a.jsonl", "walk.jsonl", None):
            self.assertEqual(ro.resolve_origin(legacy, name), "unknown")

    def test_only_a_declared_measured_origin_is_measured_evidence(self):
        self.assertTrue(ro.is_measured_evidence("measured"))
        for origin in ("unknown", "simulated", "external", None, "field", ""):
            self.assertFalse(ro.is_measured_evidence(origin), origin)


class ReaderTests(unittest.TestCase):
    def test_samples_resolve_as_expected(self):
        expectations = json.loads((SAMPLES / "expectations.json").read_text(encoding="utf-8"))
        for key, expected in expectations.items():
            if not expected["valid"]:
                continue
            path = SAMPLES / f"{key}.jsonl"
            self.assertEqual(ro.origin_of_file(path), expected["summary"]["origin"], key)

    def test_unrecognized_declared_origin_reads_as_unknown_not_measured(self):
        text = '{"type":"session","t":1,"schema":"indooro-recording/3","origin":"estimated"}\n'
        self.assertEqual(ro.origin_of_text(text), "unknown")

    def test_unreadable_or_empty_input_is_unknown(self):
        self.assertEqual(ro.origin_of_text(""), "unknown")
        self.assertEqual(ro.origin_of_text("not json\n"), "unknown")
        self.assertEqual(ro.origin_of_file(Path("/nonexistent/x.jsonl")), "unknown")

    def test_labels_never_present_unknown_or_simulated_as_a_measurement(self):
        self.assertEqual(set(ro.LABELS), {"measured", "simulated", "external", "unknown"})
        for origin in ("simulated", "external", "unknown"):
            self.assertNotIn("gemessen", ro.LABELS[origin])


class AnnotationTests(unittest.TestCase):
    def test_annotation_adds_the_key_and_keeps_the_rest(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "x-comparison.json"
            path.write_text(json.dumps({"schema": "indooro-position-comparison/1", "origin": "field"}), encoding="utf-8")
            ro.annotate_comparison(path, "measured")
            data = json.loads(path.read_text(encoding="utf-8"))
            self.assertEqual(data, {"schema": "indooro-position-comparison/1", "origin": "field", "recordingOrigin": "measured"})


if __name__ == "__main__":
    unittest.main()
