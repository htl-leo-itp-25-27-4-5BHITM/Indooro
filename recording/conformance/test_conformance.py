"""Tests for run_conformance.py and the shared samples (stdlib unittest).

    python3 -I -m unittest discover -s recording/conformance -p 'test_*.py' -v
"""

import json
import math
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import run_conformance as rc  # noqa: E402

EXPECTATIONS = json.loads(rc.EXPECTATIONS_PATH.read_text(encoding="utf-8"))
SCHEMA = rc.load_schema()
# Rules that the runner reports itself (file rules), not through an `x-rule` of the schema.
RUNNER_RULES = {"R1", "R2", "receiver-matches-device"}
# Rules that only produce a warning and therefore have no invalid sample.
WARNING_RULES = {"R7"}


def v(schema, value):
    """Violation messages of a small inline schema."""
    return [x.message for x in rc.validate(schema, schema, value)]


class KeywordTests(unittest.TestCase):
    """One test per implemented keyword (inline schemas)."""

    def test_keyword_list_is_complete(self):
        for keyword in rc.KEYWORDS:
            self.assertIsInstance(keyword, str)
        self.assertEqual(len(rc.KEYWORDS), len(set(rc.KEYWORDS)))

    def test_type(self):
        self.assertEqual(v({"type": "string"}, "a"), [])
        self.assertTrue(v({"type": "string"}, 1))
        self.assertTrue(v({"type": "integer"}, True))
        self.assertTrue(v({"type": "integer"}, 1.5))
        self.assertEqual(v({"type": "integer"}, 3), [])
        self.assertTrue(v({"type": "number"}, True))
        self.assertTrue(v({"type": "number"}, float("nan")))
        self.assertEqual(v({"type": ["string", "null"]}, None), [])
        self.assertTrue(v({"type": "object"}, []))
        self.assertTrue(v({"type": "array"}, {}))
        self.assertEqual(v({"type": "boolean"}, False), [])

    def test_enum_and_const_distinguish_booleans_from_numbers(self):
        self.assertEqual(v({"enum": ["a", 1]}, "a"), [])
        self.assertTrue(v({"enum": ["a", 1]}, True))
        self.assertTrue(v({"const": 1}, True))
        self.assertTrue(v({"const": "x"}, "y"))
        self.assertEqual(v({"const": "x"}, "x"), [])

    def test_pattern_is_anchored_only_by_the_pattern(self):
        self.assertEqual(v({"pattern": "^M[0-9]$"}, "M1"), [])
        self.assertTrue(v({"pattern": "^M[0-9]$"}, "M12"))
        self.assertEqual(v({"pattern": "M"}, "xMx"), [])
        self.assertTrue(v({"pattern": "^M[0-9]$"}, "M1\n"), "a trailing newline must not match `$`")

    def test_length_keywords(self):
        self.assertTrue(v({"minLength": 2}, "a"))
        self.assertTrue(v({"maxLength": 2}, "abc"))
        self.assertEqual(v({"minLength": 1, "maxLength": 2}, "ab"), [])

    def test_number_bounds(self):
        self.assertTrue(v({"minimum": 0}, -1))
        self.assertEqual(v({"minimum": 0}, 0), [])
        self.assertTrue(v({"maximum": 3}, 4))
        self.assertTrue(v({"exclusiveMinimum": 0}, 0))
        self.assertEqual(v({"exclusiveMinimum": 0}, 0.1), [])

    def test_array_keywords(self):
        self.assertTrue(v({"minItems": 1}, []))
        self.assertTrue(v({"maxItems": 1}, [1, 2]))
        messages = v({"items": {"type": "integer"}}, [1, "a"])
        self.assertEqual(len(messages), 1)
        self.assertIn("[1]", messages[0])

    def test_object_keywords(self):
        schema = {"required": ["a"], "properties": {"a": {"type": "integer"}}, "additionalProperties": False}
        self.assertEqual(v(schema, {"a": 1}), [])
        self.assertTrue(v(schema, {}))
        self.assertTrue(v(schema, {"a": "x"}))
        self.assertTrue(v(schema, {"a": 1, "b": 2}))
        self.assertEqual(v({"additionalProperties": {"type": "integer"}}, {"a": 1}), [])
        self.assertTrue(v({"additionalProperties": {"type": "integer"}}, {"a": "x"}))

    def test_if_then_all_of_not(self):
        schema = {"allOf": [{"if": {"required": ["a"]}, "then": {"required": ["b"]}}]}
        self.assertEqual(v(schema, {}), [])
        self.assertEqual(v(schema, {"a": 1, "b": 2}), [])
        self.assertTrue(v(schema, {"a": 1}))
        self.assertTrue(v({"not": {}}, 1))
        self.assertEqual(v({"not": {"type": "string"}}, 1), [])

    def test_ref(self):
        schema = {"$defs": {"n": {"type": "integer"}}, "properties": {"a": {"$ref": "#/$defs/n"}}}
        self.assertEqual(v(schema, {"a": 1}), [])
        self.assertTrue(v(schema, {"a": "x"}))

    def test_x_rule_names_the_violation_and_unnamed_ones_use_the_path(self):
        schema = {"properties": {"a": {"x-rule": "my-rule", "type": "integer"}, "b": {"type": "integer"}}}
        self.assertEqual(rc.validate(schema, schema, {"a": "x"})[0].rule, "my-rule")
        self.assertEqual(rc.validate(schema, schema, {"b": "x"})[0].rule, "/properties/b/type")
        self.assertEqual(rc.rule_ids(schema), ["my-rule"])

    def test_unknown_keywords_are_annotations(self):
        self.assertEqual(v({"title": "x", "description": "y", "x-other": 1}, 5), [])


class LineAndFileRuleTests(unittest.TestCase):
    def check(self, *lines):
        return rc.check_text(SCHEMA, "\n".join(json.dumps(line) for line in lines) + "\n")

    SESSION = {"type": "session", "t": 1, "schema": "indooro-recording/3", "origin": "measured",
               "app": "Indooro 1.0", "deviceModel": "iPhone15,3", "os": "iOS 18.1"}

    def test_non_finite_numbers_are_rejected(self):
        violations, _ = rc.check_text(SCHEMA, '{"type":"sync","t":NaN,"label":"sync-1"}\n')
        self.assertEqual([x.rule for x in violations], ["R3"])

    def test_invalid_json_and_non_objects_are_reported_with_the_line(self):
        violations, _ = rc.check_text(SCHEMA, "[1]\n\nnot json\n")
        self.assertEqual([(x.line, x.rule) for x in violations], [(1, "R3"), (3, "R3")])

    def test_empty_lines_are_ignored_for_session_first(self):
        text = "\n" + json.dumps(self.SESSION) + "\n"
        violations, _ = rc.check_text(SCHEMA, text)
        self.assertEqual(violations, [])

    def test_r7_is_only_a_warning(self):
        session = dict(self.SESSION, beacons=[{"id": "A", "x": 0, "y": 0}])
        violations, warnings = self.check(session, {"type": "measurement", "t": 2, "source": "rssi", "beacon": "B", "rssi": -60})
        self.assertEqual(violations, [])
        self.assertEqual([(w.rule, w.line) for w in warnings], [("R7", 2)])

    def test_legacy_files_do_not_need_a_session_first(self):
        legacy = {"type": "session", "t": 1, "schema": "indooro-recording/2", "app": "Indooro 1.0", "deviceModel": "iPhone15,3", "os": "iOS 18.1"}
        violations, _ = self.check({"type": "sync", "t": 0, "label": "sync-1"}, legacy, legacy)
        self.assertEqual(violations, [])


class OriginTests(unittest.TestCase):
    def test_shared_origin_table_passes(self):
        self.assertEqual(rc.run_origin_table(), [])

    def test_file_name_never_changes_the_origin(self):
        session = {"schema": "indooro-recording/3", "origin": "measured"}
        for name in (None, "walk.jsonl", "synthetic-x.jsonl", "rehearsal-x.jsonl"):
            self.assertEqual(rc.resolve_origin(session, name), "measured")
        legacy = {"schema": "indooro-recording/2"}
        for name in (None, "walk.jsonl", "synthetic-x.jsonl", "rehearsal-x.jsonl"):
            self.assertEqual(rc.resolve_origin(legacy, name), "unknown")
        self.assertEqual(rc.resolve_origin(None, "rehearsal-x.jsonl"), "unknown")

    def test_unrecognized_declared_origin_is_an_error(self):
        with self.assertRaises(rc.UnrecognizedOrigin):
            rc.resolve_origin({"schema": "indooro-recording/3", "origin": "estimated"})

    def test_table_has_every_required_scenario(self):
        ids = {case["id"] for case in json.loads(rc.ORIGIN_TABLE_PATH.read_text(encoding="utf-8"))["cases"]}
        for needed in ("v2-same-bytes-renamed-from-rehearsal-to-walk", "v2-with-session-nameless-stream",
                       "v3-without-origin", "v3-measured-with-synthetic-prefix", "v3-unrecognized-origin-estimated"):
            self.assertIn(needed, ids)


class TruthAtTimeVectorTests(unittest.TestCase):
    """Shared truth-at-time vectors (recording/schema/truth-at-time-vectors.json), same table as TypeScript and Swift."""

    PATH = Path(__file__).resolve().parents[1] / "schema" / "truth-at-time-vectors.json"
    DOC = json.loads(PATH.read_text(encoding="utf-8"))

    @staticmethod
    def _clean(points):
        """Finite points sorted by t, stable for equal t."""
        ok = [(float(t), float(x), float(y)) for t, x, y in points
              if all(isinstance(v, (int, float)) and math.isfinite(v) for v in (t, x, y))]
        return sorted(ok, key=lambda p: p[0])  # sorted() is stable

    @staticmethod
    def _lower_bound(pts, t):
        lo, hi = 0, len(pts)
        while lo < hi:
            mid = (lo + hi) // 2
            if pts[mid][0] < t:
                lo = mid + 1
            else:
                hi = mid
        return lo

    @classmethod
    def track_at(cls, track, t):
        if not track or t < track[0][0] or t > track[-1][0]:
            return None
        low = cls._lower_bound(track, t)
        nxt = track[low]
        if nxt[0] == t or low == 0:
            return (nxt[1], nxt[2])
        prev = track[low - 1]
        span = nxt[0] - prev[0]
        if span <= 0:
            return (nxt[1], nxt[2])
        f = (t - prev[0]) / span
        return (prev[1] + f * (nxt[1] - prev[1]), prev[2] + f * (nxt[2] - prev[2]))

    @classmethod
    def marker_at(cls, markers, t, matching, tol):
        if not markers:
            return None
        i = 0
        while i < len(markers):  # holds: consecutive identical positions
            j = i
            while j + 1 < len(markers) and abs(markers[j + 1][1] - markers[i][1]) < 1e-6 and abs(markers[j + 1][2] - markers[i][2]) < 1e-6:
                j += 1
            if j > i and markers[i][0] <= t <= markers[j][0]:
                return (markers[i][1], markers[i][2])
            i = j + 1
        idx = cls._lower_bound(markers, t)
        if matching == "interpolate":
            if idx >= len(markers):
                return None
            nxt = markers[idx]
            if nxt[0] == t:
                return (nxt[1], nxt[2])
            if idx == 0:
                return None
            prev = markers[idx - 1]
            span = nxt[0] - prev[0]
            if not span > 0:
                return None
            f = (t - prev[0]) / span
            return (prev[1] + f * (nxt[1] - prev[1]), prev[2] + f * (nxt[2] - prev[2]))
        best, best_d = None, math.inf
        for c in (markers[idx - 1] if idx > 0 else None, markers[idx] if idx < len(markers) else None):
            if c is not None and abs(c[0] - t) < best_d:
                best, best_d = c, abs(c[0] - t)
        return (best[1], best[2]) if best is not None and best_d <= tol else None

    @classmethod
    def truth_at(cls, case, t):
        track = cls._clean(case["track"])
        markers = cls._clean(case["markers"])
        got = cls.track_at(track, t)
        if got is not None:
            return got
        return cls.marker_at(markers, t, case.get("matching", "interpolate"), case.get("toleranceSec", 1))

    def test_truth_at_time_vectors(self):
        self.assertEqual(self.DOC["schema"], "indooro-truth-at-time-vectors/1")
        self.assertGreaterEqual(len(self.DOC["cases"]), 12)
        tol = self.DOC["tolerance"]
        for case in self.DOC["cases"]:
            for t, expected in case["queries"]:
                got = self.truth_at(case, t)
                label = f"{case['id']} @ {t}"
                if expected is None:
                    self.assertIsNone(got, label)
                else:
                    self.assertIsNotNone(got, label)
                    self.assertLessEqual(abs(got[0] - expected[0]), tol, label)
                    self.assertLessEqual(abs(got[1] - expected[1]), tol, label)

    def test_strictly_increasing_tracks_equal_numpy_interp(self):
        try:
            import numpy as np
        except ImportError:  # numpy is optional for this stdlib runner
            self.skipTest("numpy not installed")
        checked = 0
        for case in self.DOC["cases"]:
            track = self._clean(case["track"])
            if len(track) < 2 or any(b[0] <= a[0] for a, b in zip(track, track[1:])):
                continue
            tt = [p[0] for p in track]
            for t, _ in case["queries"]:
                if t < tt[0] or t > tt[-1]:
                    continue
                got = self.track_at(track, t)
                self.assertAlmostEqual(got[0], float(np.interp(t, tt, [p[1] for p in track])), places=6, msg=case["id"])
                self.assertAlmostEqual(got[1], float(np.interp(t, tt, [p[2] for p in track])), places=6, msg=case["id"])
                checked += 1
        self.assertGreater(checked, 5)


class SampleTests(unittest.TestCase):
    def test_expectations_cover_every_sample_file_exactly(self):
        self.assertEqual(sorted(rc.sample_files()), sorted(EXPECTATIONS))

    def test_sample_sizes_and_counts(self):
        files = rc.sample_files()
        for key, path in files.items():
            lines = [x for x in path.read_text(encoding="utf-8").split("\n") if x.strip()]
            self.assertLessEqual(len(lines), 60, key)
        self.assertGreaterEqual(sum(k.startswith("valid/") for k in files), 8)
        self.assertGreaterEqual(sum(k.startswith("invalid/") for k in files), 12)

    def test_every_valid_sample_passes_and_matches_its_summary(self):
        schema = rc.load_schema()
        for key, expected in EXPECTATIONS.items():
            if not expected["valid"]:
                continue
            text = rc.sample_files()[key].read_text(encoding="utf-8")
            violations, _ = rc.check_text(schema, text)
            self.assertEqual(violations, [], key)
            self.assertEqual(rc.summarize(text), expected["summary"], key)

    def test_every_invalid_sample_fails_with_the_expected_rule_and_line(self):
        schema = rc.load_schema()
        for key, expected in EXPECTATIONS.items():
            if expected["valid"]:
                continue
            violations, _ = rc.check_text(schema, rc.sample_files()[key].read_text(encoding="utf-8"))
            self.assertIn((expected["rule"], expected["line"]), [(x.rule, x.line) for x in violations], key)

    def test_every_invalid_sample_violates_one_rule_only(self):
        """A sample is named after one rule; the other violations must be consequences of the same rule."""
        schema = rc.load_schema()
        for key, expected in EXPECTATIONS.items():
            if expected["valid"]:
                continue
            violations, _ = rc.check_text(schema, rc.sample_files()[key].read_text(encoding="utf-8"))
            self.assertEqual({x.rule for x in violations}, {expected["rule"]}, key)

    def test_label_grammar_is_ascii_only(self):
        marker = SCHEMA["$defs"]["truth"]["properties"]["marker"]
        label = SCHEMA["$defs"]["sync"]["properties"]["label"]
        for text in ("M5\u0301", "M1\u20E3", "M5\u200D", "M\uFF15", "M\u0663", "M5\n"):
            self.assertTrue(v(marker, text), repr(text))
        for text in ("M0", "M999"):
            self.assertEqual(v(marker, text), [], text)
        self.assertTrue(v(label, "sync-5\u0301"))
        self.assertEqual(v(label, "sync-9999"), [])

    def test_combining_samples_keep_the_escape(self):
        for name in ("v3-truth-marker-combining-scalar", "v3-sync-label-combining-scalar"):
            raw = (rc.sample_files()["invalid/" + name]).read_bytes()
            self.assertIn(b"\\u0301", raw, name)
            self.assertNotIn("\u0301".encode("utf-8"), raw, name)
            self.assertTrue(raw.isascii(), name)

    def test_every_rule_has_an_invalid_sample(self):
        used = set(rc.rule_ids(SCHEMA)) | RUNNER_RULES
        covered = {e["rule"] for e in EXPECTATIONS.values() if not e["valid"]}
        self.assertEqual(sorted(used - covered), [], "rules without an invalid sample")
        self.assertEqual(sorted(covered - used - WARNING_RULES), [], "samples naming a rule that does not exist")

    def test_valid_set_has_the_required_variety(self):
        valid = {k: e["summary"] for k, e in EXPECTATIONS.items() if e["valid"]}
        origins = {s["origin"] for s in valid.values()}
        self.assertTrue({"measured", "simulated", "external", "unknown"} <= origins)
        self.assertTrue(any(s["schema"] == "indooro-recording/2" for s in valid.values()))
        self.assertTrue(any(s["schema"] is None for s in valid.values()))
        self.assertTrue(any(s["lines"].get("shadow") for s in valid.values()))
        self.assertTrue(any(s["continuousTruth"] > 0 for s in valid.values()))
        all_types = {"session", "layout", "measurement", "truth", "event", "step", "heading", "scan", "sync"}
        self.assertTrue(any(all_types <= set(s["lines"]) for s in valid.values()))

    def test_simulated_sample_counts_markers_not_continuous_truth(self):
        summary = EXPECTATIONS["valid/v3-simulated"]["summary"]
        self.assertEqual((summary["markers"], summary["continuousTruth"]), (2, 12))

    def test_command_line_check_passes(self):
        self.assertEqual(rc.main(["--check"]), 0)


if __name__ == "__main__":
    unittest.main()
