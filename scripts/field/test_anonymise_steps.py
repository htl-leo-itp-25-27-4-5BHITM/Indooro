"""Tests fuer anonymise_steps.py (EP-65, Design D2 bis D7). Nur synthetische Zeilen, keine Felddaten."""

import copy
import random
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import anonymise_steps as steps  # noqa: E402
import check_recording_anonymized as checker  # noqa: E402

SESSION_V2 = {"type": "session", "t": 1792000000.0, "schema": "indooro-recording/2", "app": "Indooro 1.0",
              "deviceModel": "iPhone15,3", "os": "iOS 18.1.1", "scenario": "S1", "role": "evaluation"}
SESSION_MEASURED = {"type": "session", "t": 1792000000.0, "schema": "indooro-recording/3", "origin": "measured",
                    "app": "Indooro 1.0", "deviceModel": "iPhone15,3", "os": "iOS 18.1.1", "scenario": "S1",
                    "role": "evaluation", "receiver": "iPhone15,3"}
SESSION_SIMULATED = {"type": "session", "t": 1792000000.0, "schema": "indooro-recording/3", "origin": "simulated",
                     "scenario": "S1", "role": "calibration",
                     "source": {"kind": "simulator", "generator": "gen", "version": "1.0.0", "seed": 1,
                                "scenarioId": "s1", "parameterHash": "0" * 64}}


def scan(t, major, minor, rssi=-70):
    return {"type": "scan", "t": t, "major": major, "minor": minor, "rssi": rssi}


def pairs(lines):
    return [(x["major"], x["minor"]) for x in lines if isinstance(x, dict) and x.get("type") == "scan"]


class DropDeniedKeysTests(unittest.TestCase):
    def test_removes_keys_at_top_level_and_in_plan_and_counts_per_key(self):
        lines = [
            dict(SESSION_V2, deviceName="Max iPhone"),
            {"type": "event", "t": 1, "kind": "startTour",
             "plan": [{"id": "a", "title": "stop-a", "x": 1, "y": 2, "name": "Brot"}], "UDID": "secret-udid"},
            "not json",
        ]
        result, counts = steps.drop_denied_keys(lines)
        self.assertNotIn("deviceName", result[0])
        self.assertNotIn("UDID", result[1])
        self.assertNotIn("name", result[1]["plan"][0])
        self.assertEqual(counts, {"deviceName": 1, "UDID": 1, "name": 1})
        self.assertEqual(result[2], "not json")

    def test_values_never_appear_in_result_counts_or_input_is_not_changed(self):
        lines = [dict(SESSION_V2, deviceName="Max iPhone")]
        before = copy.deepcopy(lines)
        result, counts = steps.drop_denied_keys(lines)
        self.assertEqual(lines, before, "input is not mutated")
        self.assertNotIn("Max iPhone", repr(result) + repr(counts))

    def test_no_denied_key_gives_empty_counts(self):
        _, counts = steps.drop_denied_keys([dict(SESSION_V2)])
        self.assertEqual(counts, {})


class RemoveFreeTextTests(unittest.TestCase):
    def test_shop_name_removed_and_titles_renamed(self):
        lines = [{"type": "layout", "t": 1, "revision": 1, "shopName": "Mein Laden"},
                 {"type": "event", "t": 2, "kind": "startTour", "plan": [{"id": "s1", "title": "Brot", "x": 1, "y": 2}]}]
        result, count = steps.remove_free_text(lines)
        self.assertNotIn("shopName", result[0])
        self.assertEqual(result[1]["plan"][0]["title"], "stop-s1")
        self.assertEqual(count, 2)

    def test_already_anonymous_gives_zero(self):
        lines = [{"type": "event", "t": 2, "kind": "startTour", "plan": [{"id": "s1", "title": "stop-s1", "x": 1, "y": 2}]}]
        self.assertEqual(steps.remove_free_text(lines)[1], 0)


class ShiftTimeTests(unittest.TestCase):
    def test_minimum_becomes_zero_and_spacing_is_kept(self):
        lines = [{"type": "truth", "t": 1792000060.5}, {"type": "truth", "t": 1792000000.0},
                 {"type": "truth", "t": 1792000010.123457}]
        result, count = steps.shift_time_to_zero(lines)
        self.assertEqual([x["t"] for x in result], [60.5, 0.0, 10.123457])
        self.assertEqual(count, 3)
        self.assertIsInstance(result[1]["t"], float)

    def test_bool_and_non_numbers_untouched(self):
        lines = [{"type": "a", "t": True}, {"type": "b", "t": "1792000000"}, {"type": "c", "t": 100}, {"type": "d", "t": 101.5},
                 {"type": "e"}, "raw"]
        result, count = steps.shift_time_to_zero(lines)
        self.assertIs(result[0]["t"], True)
        self.assertEqual(result[1]["t"], "1792000000")
        self.assertEqual((result[2]["t"], result[3]["t"]), (0.0, 1.5))
        self.assertNotIn("t", result[4])
        self.assertEqual(count, 2)

    def test_no_numeric_t_gives_count_zero(self):
        lines = [{"type": "a", "t": "x"}, {"type": "b"}]
        result, count = steps.shift_time_to_zero(lines)
        self.assertEqual((result, count), (lines, 0))

    def test_idempotent(self):
        lines = [{"type": "a", "t": 1792000000.25}, {"type": "b", "t": 1792000003.5}]
        once, _ = steps.shift_time_to_zero(lines)
        twice, _ = steps.shift_time_to_zero(once)
        self.assertEqual(once, twice)

    def test_nested_t_is_not_touched(self):
        lines = [{"type": "event", "t": 10, "plan": [{"id": "a", "t": 10}]}]
        result, _ = steps.shift_time_to_zero(lines)
        self.assertEqual(result[0]["plan"][0]["t"], 10)


class ScanIdTests(unittest.TestCase):
    LINES = [scan(1, 7, 99), scan(2, 8, 12), scan(3, 7, 99), scan(4, 7, 99), {"type": "truth", "t": 5, "x": 1, "y": 2}]

    def test_pairs_are_replaced_consistently_and_distinctly(self):
        result, count = steps.pseudonymise_scan_ids(self.LINES, random.Random(1))
        new = pairs(result)
        self.assertEqual(count, 4)
        self.assertNotIn((7, 99), new)
        self.assertNotIn((8, 12), new)
        self.assertEqual(new[0], new[2])
        self.assertEqual(new[0], new[3])
        self.assertNotEqual(new[0], new[1])
        for major, minor in new:
            self.assertTrue(0 <= major <= 65535 and 0 <= minor <= 65535)

    def test_rssi_t_and_other_lines_unchanged(self):
        result, _ = steps.pseudonymise_scan_ids(self.LINES, random.Random(1))
        for before, after in zip(self.LINES, result):
            self.assertEqual({k: v for k, v in before.items() if k not in ("major", "minor")},
                             {k: v for k, v in after.items() if k not in ("major", "minor")})

    def test_never_identity_even_for_many_pairs(self):
        lines = [scan(i, i % 50, i // 50) for i in range(500)]
        result, _ = steps.pseudonymise_scan_ids(lines, random.Random(3))
        old = set(pairs(lines))
        new = set(pairs(result))
        self.assertEqual(len(new), len(old), "distinct pairs stay distinct")
        self.assertFalse(old & new, "no output pair equals any input pair")

    def test_seed_is_reproducible_and_two_seeds_differ(self):
        a, _ = steps.pseudonymise_scan_ids(self.LINES, random.Random(1))
        b, _ = steps.pseudonymise_scan_ids(self.LINES, random.Random(1))
        c, _ = steps.pseudonymise_scan_ids(self.LINES, random.Random(2))
        self.assertEqual(a, b)
        self.assertNotEqual(pairs(a), pairs(c))

    def test_system_random_default_works(self):
        result, _ = steps.pseudonymise_scan_ids(self.LINES, random.SystemRandom())
        self.assertNotIn((7, 99), pairs(result))

    def test_non_integer_ids_are_left_for_the_checker(self):
        lines = [{"type": "scan", "t": 1, "major": "7", "minor": 1, "rssi": -60}, scan(2, True, 1)]
        result, count = steps.pseudonymise_scan_ids(lines, random.Random(1))
        self.assertEqual((result, count), (lines, 0))

    def test_input_not_mutated(self):
        before = copy.deepcopy(self.LINES)
        steps.pseudonymise_scan_ids(self.LINES, random.Random(1))
        self.assertEqual(self.LINES, before)

    def test_drop_scan_lines(self):
        result, count = steps.drop_scan_lines(self.LINES)
        self.assertEqual(count, 4)
        self.assertEqual(len(result), 1)
        self.assertEqual(result[0]["type"], "truth")


class CoarsenSessionTests(unittest.TestCase):
    def test_v2_model_and_os_reduced(self):
        result, count = steps.coarsen_session([dict(SESSION_V2)])
        self.assertEqual((result[0]["deviceModel"], result[0]["os"]), ("iPhone", "iOS 18"))
        self.assertEqual(count, 1)
        self.assertEqual(checker.check_lines([__import__("json").dumps(result[0])]), [])

    def test_arm64_unchanged_and_other_families(self):
        for model, expected in (("arm64", "arm64"), ("iPad13,4", "iPad"), ("x86_64", "x86_64"), ("iPod9,1", "iPod")):
            result, _ = steps.coarsen_session([dict(SESSION_V2, deviceModel=model, os="iOS 17")])
            self.assertEqual(result[0]["deviceModel"], expected)
            self.assertEqual(result[0]["os"], "iOS 17")

    def test_measured_v3_receiver_follows_device_model(self):
        result, count = steps.coarsen_session([dict(SESSION_MEASURED)])
        self.assertEqual((result[0]["deviceModel"], result[0]["receiver"]), ("iPhone", "iPhone"))
        self.assertEqual(count, 1)

    def test_simulated_and_external_untouched(self):
        external = {"type": "session", "t": 1.0, "schema": "indooro-recording/3", "origin": "external",
                    "scenario": "S1", "role": "exploration",
                    "source": {"kind": "dataset", "datasetId": "d", "licence": "CC0", "citation": "c", "converter": "x-1"}}
        for session in (SESSION_SIMULATED, external):
            result, count = steps.coarsen_session([copy.deepcopy(session)])
            self.assertEqual((result[0], count), (session, 0))

    def test_already_coarse_gives_zero(self):
        _, count = steps.coarsen_session([dict(SESSION_V2, deviceModel="iPhone", os="iOS 18")])
        self.assertEqual(count, 0)

    def test_other_session_keys_untouched(self):
        result, _ = steps.coarsen_session([dict(SESSION_MEASURED)])
        for key in ("schema", "origin", "app", "scenario", "role", "t"):
            self.assertEqual(result[0][key], SESSION_MEASURED[key])


class ProvenanceGuardTests(unittest.TestCase):
    BASE = [dict(SESSION_MEASURED), {"type": "truth", "t": 1792000001.0, "marker": "M1", "x": 1, "y": 2},
            scan(1792000002.0, 7, 99), {"type": "truth", "t": 1792000003.0, "marker": "M2", "x": 1, "y": 2}]

    def guard(self, after, **kwargs):
        return steps.provenance_guard(self.BASE, after, **kwargs)

    def test_identical_passes(self):
        self.assertEqual(self.guard(copy.deepcopy(self.BASE)), [])

    def test_all_allowed_changes_pass(self):
        after, _ = steps.coarsen_session(copy.deepcopy(self.BASE))
        after, _ = steps.pseudonymise_scan_ids(after, random.Random(1))
        after, _ = steps.shift_time_to_zero(after)
        self.assertEqual(self.guard(after, time_relative=True), [])

    def test_session_count(self):
        reasons = self.guard(copy.deepcopy(self.BASE) + [dict(SESSION_MEASURED)])
        self.assertTrue(any("session" in r for r in reasons), reasons)

    def test_non_coarsenable_session_key(self):
        after = copy.deepcopy(self.BASE)
        after[0]["scenario"] = "S2"
        self.assertTrue(any("scenario" in r for r in self.guard(after)))
        after = copy.deepcopy(self.BASE)
        after[0]["source"] = {"kind": "simulator"}
        self.assertTrue(any("source" in r for r in self.guard(after)))
        after = copy.deepcopy(self.BASE)
        del after[0]["schema"]
        self.assertTrue(any("schema" in r for r in self.guard(after)))

    def test_origin_changed(self):
        after = copy.deepcopy(self.BASE)
        after[0]["origin"] = "simulated"
        self.assertTrue(any("origin changed" in r for r in self.guard(after)))

    def test_origin_added_to_v2_is_rejected(self):
        before = [dict(SESSION_V2)]
        after = [dict(SESSION_V2, origin="measured")]
        self.assertTrue(any("origin changed" in r for r in steps.provenance_guard(before, after)))

    def test_marker_sequence(self):
        after = copy.deepcopy(self.BASE)
        after[1]["marker"], after[3]["marker"] = "M2", "M1"
        self.assertTrue(any("marker" in r for r in self.guard(after)))

    def test_line_count_per_type(self):
        after = copy.deepcopy(self.BASE)[:-1]
        self.assertTrue(any("truth" in r for r in self.guard(after)))

    def test_dropped_scan_lines_are_allowed_only_when_declared(self):
        after = [line for line in copy.deepcopy(self.BASE) if line["type"] != "scan"]
        self.assertTrue(self.guard(after))
        self.assertEqual(self.guard(after, dropped_scan=1), [])

    def test_time_spacing(self):
        after, _ = steps.shift_time_to_zero(copy.deepcopy(self.BASE))
        after[3]["t"] += 0.01
        self.assertTrue(any("Abstand" in r for r in self.guard(after, time_relative=True)))

    def test_session_t_may_change_only_with_time_relative(self):
        after = copy.deepcopy(self.BASE)
        after[0]["t"] = 5.0
        self.assertTrue(self.guard(after))

    def test_removed_denied_key_in_session_allowed_only_when_declared(self):
        before = [dict(SESSION_MEASURED, deviceName="x")]
        after = [dict(SESSION_MEASURED)]
        self.assertTrue(steps.provenance_guard(before, after))
        self.assertEqual(steps.provenance_guard(before, after, strip_denied=True), [])

    def test_guard_names_a_rewritten_origin_from_a_test_step(self):
        def evil(lines):
            out = copy.deepcopy(lines)
            out[0]["origin"] = "simulated"
            return out
        self.assertIn("origin changed", " ".join(self.guard(evil(self.BASE))))


if __name__ == "__main__":
    unittest.main()
