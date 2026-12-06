"""Tests of the crowd_shadow term of the channel reference (EP-59): hand-derived vectors, validator, statistical entry.
Standard library only."""
import copy
import json
import os
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import channel_model as cm  # noqa: E402
import run_vectors as rv  # noqa: E402

P = {"crowd_loss_db": 10.0, "crowd_loss_cap_db": 20.0, "crowd_body_radius_m": 0.25, "crowd_edge_m": 0.25,
     "crowd_exclude_radius_m": 0.4}
EXPECTED = {  # derived by hand from the formula of design D2 (descriptions in the file show each derivation)
    "crowd-on-the-link": 10.0, "crowd-beside-inside-body": 10.0, "crowd-edge-middle": 5.0, "crowd-outside": 0.0,
    "crowd-beyond-beacon-end": 0.0, "crowd-behind-receiver": 0.0, "crowd-excluded-near-receiver": 0.0,
    "crowd-two-on-the-link": 20.0, "crowd-three-capped": 20.0, "crowd-quarter-edge": 8.535534,
    "crowd-diagonal-link": 10.0,
}


class CrowdVectors(unittest.TestCase):
    def setUp(self):
        self.doc = rv.load(rv.CROWD_PATH)

    def test_file_has_the_eleven_cases_of_the_design(self):
        self.assertEqual({c["id"]: c["expected"]["lossDb"] for c in self.doc["cases"]}, EXPECTED)

    def test_cases_are_hand_derived_and_complete(self):
        for c in self.doc["cases"]:
            self.assertEqual((c["provenance"], c["terms"]), ("hand-derived", ["crowd_shadow"]))
            for name in cm.REQUIRED_PARAMS["crowd_shadow"]:
                self.assertIn(name, c["params"])
        self.assertEqual(self.doc["toleranceDb"], 0.0001)

    def test_schema_and_semantics_valid(self):
        self.assertEqual(rv.schema_errors(self.doc, rv.load(rv.VECTORS_SCHEMA), "crowd-shadow.json"), [])
        self.assertEqual(rv.vector_errors(self.doc), [])

    def test_reference_passes_every_case(self):
        for c in self.doc["cases"]:
            self.assertEqual(rv.run_case(c, self.doc["toleranceDb"]), [], c["id"])

    def test_wrong_expected_value_fails(self):
        c = copy.deepcopy(self.doc["cases"][0])
        c["expected"]["lossDb"] += 0.01
        self.assertNotEqual(rv.run_case(c, self.doc["toleranceDb"]), [])

    def test_case_without_provenance_exits_non_zero_and_names_the_id(self):
        doc = copy.deepcopy(self.doc)
        cid = doc["cases"][3]["id"]
        del doc["cases"][3]["provenance"]
        self.assertTrue(any(cid in e for e in rv.schema_errors(doc, rv.load(rv.VECTORS_SCHEMA), "v")))
        with tempfile.TemporaryDirectory() as tmp:
            path = os.path.join(tmp, "bad.json")
            with open(path, "w", encoding="utf-8") as handle:
                json.dump(doc, handle)
            self.assertEqual(rv.main(["--file", path]), 1)

    def test_unknown_term_is_rejected(self):
        doc = copy.deepcopy(self.doc)
        doc["cases"][0]["terms"] = ["crowd_shadows"]
        self.assertNotEqual(rv.schema_errors(doc, rv.load(rv.VECTORS_SCHEMA), "v"), [])

    def test_missing_parameter_is_reported(self):
        doc = copy.deepcopy(self.doc)
        del doc["cases"][0]["params"]["crowd_edge_m"]
        self.assertTrue(any("crowd_edge_m" in e for e in rv.vector_errors(doc)))

    def test_check_all_covers_the_crowd_file(self):
        problems, count = rv.check_all()
        self.assertEqual(problems, [])
        self.assertGreaterEqual(count, 20 + len(EXPECTED))


class CrowdFormula(unittest.TestCase):
    def test_distance_is_to_the_segment_not_to_the_line(self):
        self.assertAlmostEqual(cm.segment_distance((12.0, 0.0), (0.0, 0.0), (10.0, 0.0)), 2.0)
        self.assertAlmostEqual(cm.segment_distance((5.0, 3.0), (0.0, 0.0), (10.0, 0.0)), 3.0)
        self.assertAlmostEqual(cm.segment_distance((1.0, 1.0), (0.0, 0.0), (0.0, 0.0)), 2 ** 0.5)

    def test_no_agents_no_loss(self):
        self.assertEqual(cm.crowd_link_loss((0, 0), (10, 0), [], P), 0.0)


class CrowdStatistics(unittest.TestCase):
    def test_statistics_entry_matches_the_analytic_value(self):
        entry = next(t for t in rv.load(rv.STATISTICS_PATH)["terms"] if t["term"] == "crowd_shadow")
        self.assertEqual((entry["toleranceStdErrors"], entry["draws"]), (4, entry["setup"]["seeds"]))
        self.assertAlmostEqual(entry["checks"][0]["expected"], cm.snapshot_blocking_probability(entry["setup"], entry["params"]), places=9)

    def test_snapshot_probability_on_a_tiny_grid(self):
        # 4 x 3 grid, link y = 1.2 from x 1 to 3, r + e = 0.5: centres (1.5, 1.5) and (2.5, 1.5) are 0.3 away, (0.5/3.5, 1.5)
        # are 0.583 away, rows y = 0.5 / 2.5 are 0.7 / 1.3 away. q = 2/12, N = 3.
        setup = {"gridWidthM": 4, "gridHeightM": 3, "receiver": [1.0, 1.2], "beacon": [3.0, 1.2], "agents": 3, "seeds": 100}
        self.assertAlmostEqual(cm.snapshot_blocking_probability(setup, P), 1.0 - (1.0 - 2.0 / 12.0) ** 3, places=12)


if __name__ == "__main__":
    unittest.main()
