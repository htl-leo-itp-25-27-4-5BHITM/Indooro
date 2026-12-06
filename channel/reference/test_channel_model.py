"""Tests of the channel reference, the data files and the README (one test per spec scenario)."""
import copy
import json
import os
import re
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import channel_model as cm  # noqa: E402
import run_vectors as rv  # noqa: E402

README = os.path.join(rv.CHANNEL_DIR, "README.md")


def read(path):
    with open(path, encoding="utf-8") as handle:
        return handle.read()


TOL = rv.load(rv.VECTORS_PATH)["toleranceDb"]


def params(**kw):
    p = {"p1m_dbm": -60.0, "path_loss_n": 2.0, "d0_m": 0.3}
    p.update(kw)
    return p


class MeanModelScenarios(unittest.TestCase):
    def test_path_loss_at_reference_and_clamped_distances(self):
        p = params()
        for d, want in ((10.0, -80.0), (100.0, -100.0), (0.1, -49.542425)):
            self.assertAlmostEqual(cm.mean_rssi(d, p), want, delta=TOL)

    def test_reference_distance_for_three_exponents(self):
        for n in (2.0, 2.6, 3.1):
            self.assertAlmostEqual(cm.mean_rssi(1.0, params(path_loss_n=n)), -60.0, delta=TOL)

    def test_obstacle_loss_is_capped(self):
        p = params(obstacle_model="count", shelf_loss_db=6.0, max_shelf_loss_db=24.0)
        self.assertAlmostEqual(cm.obstacle_loss(p, crossings=2), 12.0, delta=TOL)
        self.assertAlmostEqual(cm.obstacle_loss(p, crossings=5), 24.0, delta=TOL)
        q = params(obstacle_model="per_metre", shelf_loss_db_per_m=2.0, max_shelf_loss_db=24.0)
        self.assertAlmostEqual(cm.obstacle_loss(q, shelf_length_m=1.5), 3.0, delta=TOL)
        self.assertAlmostEqual(cm.obstacle_loss(q, shelf_length_m=15.0), 24.0, delta=TOL)

    def test_body_loss_rises_smoothly_behind_the_user(self):
        p = {"body_loss_db": 10.0}
        got = [cm.body_loss(a, p) for a in (0, 90, 100, 135, 180)]
        for g, w in zip(got, (0.0, 0.0, 0.301537, 5.0, 10.0)):
            self.assertAlmostEqual(g, w, delta=TOL)

    def test_equality_at_the_sensitivity_limit_is_received(self):
        p = {"sensitivity_dbm": -95.0}
        self.assertTrue(cm.is_received(-95.0, p))
        self.assertFalse(cm.is_received(-95.1, p))

    def test_quantisation_rounds_half_to_even(self):
        self.assertEqual([cm.quantize(v) for v in (-70.5, -71.5, -70.4, -70.6)], [-70, -72, -70, -71])

    def test_offsets_add(self):
        self.assertAlmostEqual(cm.mean_rssi(1.0, params(), offsets_db=[2.0, -1.5, 0.5]), -59.0, delta=TOL)


class DataFiles(unittest.TestCase):
    def test_all_vector_cases_pass(self):
        problems, count = rv.check_all()
        self.assertEqual(problems, [])
        self.assertGreaterEqual(count, 20)

    def test_vector_file_is_valid_and_hand_derived(self):
        doc = rv.load(rv.VECTORS_PATH)
        self.assertEqual(rv.schema_errors(doc, rv.load(rv.VECTORS_SCHEMA), "v"), [])
        self.assertTrue(all(c["provenance"] == "hand-derived" for c in doc["cases"]))
        for term in cm.TERMS:
            if term in cm.DETERMINISTIC_TERMS:
                self.assertTrue(any(term in c["terms"] for c in doc["cases"]), term)

    def test_statistics_file_is_valid_and_has_no_seeds(self):
        doc = rv.load(rv.STATISTICS_PATH)
        self.assertEqual(rv.schema_errors(doc, rv.load(rv.STATISTICS_SCHEMA), "s"), [])
        self.assertEqual({t["term"] for t in doc["terms"]}, {"fast_fading", "shadow_field", "packet_loss", "beacon_offset", "crowd_shadow"})  # crowd_shadow: EP-59

        def keys(node):
            if isinstance(node, dict):
                for k, v in node.items():
                    yield k
                    yield from keys(v)
            elif isinstance(node, list):
                for v in node:
                    yield from keys(v)

        self.assertFalse([k for k in keys(doc) if "seed" in k.lower() and k != "seeds"])  # `seeds`: count of draws (EP-59 crowd entry)

    def test_malformed_vector_fails(self):
        schema = rv.load(rv.VECTORS_SCHEMA)
        base = rv.load(rv.VECTORS_PATH)
        cases = []
        no_prov = copy.deepcopy(base); del no_prov["cases"][0]["provenance"]; cases.append(no_prov)
        bad_schema = copy.deepcopy(base); bad_schema["schema"] = "indooro-channel-vectors/9"; cases.append(bad_schema)
        bad_term = copy.deepcopy(base); bad_term["cases"][0]["terms"] = ["unknown_term"]; cases.append(bad_term)
        bad_id = copy.deepcopy(base); bad_id["cases"][0]["id"] = "Bad Id"; cases.append(bad_id)
        for doc in cases:
            self.assertNotEqual(rv.schema_errors(doc, schema, "v"), [])
        dup = copy.deepcopy(base); dup["cases"][1]["id"] = dup["cases"][0]["id"]
        self.assertTrue(any("duplicate id" in e for e in rv.vector_errors(dup)))
        missing = copy.deepcopy(base); del missing["cases"][3]["params"]["p1m_dbm"]
        self.assertTrue(any("p1m_dbm" in e for e in rv.vector_errors(missing)))
        nan = copy.deepcopy(base); nan["cases"][0]["expected"]["rssiDbm"] = float("nan")
        self.assertTrue(any("NaN" in e for e in rv.vector_errors(nan)))

    def test_a_wrong_expected_value_fails_the_runner(self):
        doc = rv.load(rv.VECTORS_PATH)
        case = copy.deepcopy(doc["cases"][0]); case["expected"]["rssiDbm"] += 0.01
        self.assertNotEqual(rv.run_case(case, doc["toleranceDb"]), [])

    def test_profile_file_is_valid_and_simulated(self):
        doc = rv.load(rv.PROFILES_PATH)
        schema = rv.load(rv.PROFILES_SCHEMA)
        self.assertEqual(rv.schema_errors(doc, schema, "p"), [])
        self.assertEqual(rv.profile_errors(doc), [])
        for p in doc["profiles"]:
            self.assertEqual(p["origin"], "simulated")
            self.assertIn(p["sourceClass"], ("literature", "external_data", "assumption"))
        self.assertEqual({p["id"] for p in doc["profiles"]}, {"lab-synthetic", "lab-placement", "field-testroom", "sim-default", "sim-crowd-busy"})  # sim-crowd-busy: EP-59

    def test_profile_without_origin_or_not_simulated_fails(self):
        doc = rv.load(rv.PROFILES_PATH)
        schema = rv.load(rv.PROFILES_SCHEMA)
        a = copy.deepcopy(doc); del a["profiles"][0]["origin"]
        self.assertNotEqual(rv.schema_errors(a, schema, "p"), [])
        b = copy.deepcopy(doc); b["profiles"][0]["origin"] = "measured"
        self.assertNotEqual(rv.schema_errors(b, schema, "p"), [])
        self.assertNotEqual(rv.profile_errors(b), [])
        c = copy.deepcopy(doc); c["profiles"][0]["sourceClass"] = "measured"
        self.assertNotEqual(rv.schema_errors(c, schema, "p"), [])

    def test_field_profile_declares_unmodelled_terms(self):
        field = next(p for p in rv.load(rv.PROFILES_PATH)["profiles"] if p["id"] == "field-testroom")
        for term in ("obstacle_per_metre", "obstacle_count", "body_loss", "shadow_field"):
            self.assertNotIn(term, field["modelledTerms"])
        text = read(README)
        row = next(l for l in text.splitlines() if l.startswith("| `scripts/field/make_synthetic_walk.py`"))
        self.assertIn("shelf loss, body loss, spatial shadowing", row)

    def test_legacy_profiles_keep_the_legacy_numbers(self):
        by_id = {p["id"]: p["params"] for p in rv.load(rv.PROFILES_PATH)["profiles"]}
        self.assertEqual(by_id["lab-synthetic"], {"p1m_dbm": -70.0, "path_loss_n": 2.6, "d0_m": 0.1, "sigma_fast_db": 3.0,
                                                  "beacon_offset_sigma_db": 1.5, "loss_base": 0.05, "sensitivity_dbm": -100.0})
        self.assertEqual((by_id["lab-placement"]["p1m_dbm"], by_id["lab-placement"]["path_loss_n"]), (-72.0, 2.8))
        self.assertEqual(by_id["field-testroom"], {"p1m_dbm": -59.0, "path_loss_n": 2.2, "d0_m": 0.3, "sigma_fast_db": 2.5})


class Readme(unittest.TestCase):
    def setUp(self):
        self.text = read(README)

    def test_legacy_names_map_to_sigma_fast_db(self):
        for line in self.text.splitlines():
            if "`shadowingStdDb`" in line and line.startswith("|"):
                self.assertIn("`sigma_fast_db`", line)
                self.assertTrue("`RSSI_SIGMA_DB`" in line or "`rssi_sigma_db`" in line)
                break
        else:
            self.fail("no mapping row for shadowingStdDb")

    def test_profile_table_does_not_call_a_profile_measured(self):
        table = re.search(r"<!-- profiles:begin -->(.*?)<!-- profiles:end -->", self.text, re.S).group(1)
        for word in ("measured", "gemessen"):
            self.assertNotIn(word, table.lower())
        for pid in ("lab-synthetic", "lab-placement", "field-testroom", "sim-default", "sim-crowd-busy"):
            self.assertIn(f"`{pid}`", table)

    def test_readme_lists_every_generator(self):
        for g in ("signal.py", "synthetic.ts", "simulate.ts", "make_synthetic_walk.py", "make_synthetic_recordings.py"):
            self.assertIn(g, self.text)

    def test_no_cross_language_draw_comparison_in_reference(self):
        # The reference and the runner contain no random numbers at all.
        for name in ("channel_model.py", "run_vectors.py"):
            src = read(os.path.join(HERE, name))
            self.assertNotIn("import random", src)
            self.assertNotIn("numpy", src)


if __name__ == "__main__":
    unittest.main()
