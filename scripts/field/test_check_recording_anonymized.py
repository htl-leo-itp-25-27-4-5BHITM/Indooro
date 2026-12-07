"""Tests fuer check_recording_anonymized.py (Task 4.5). Synthetische Zeilen, keine Felddaten."""

import contextlib
import io
import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import check_recording_anonymized as checker  # noqa: E402

BEACON_UUID = "B5CAA23B-BB89-4040-99D2-FCED3EA4A62B"
FOREIGN_UUID = "1A2B3C4D-1111-2222-3333-444455556666"

CLEAN = [
    '{"beacon":"Indooro1","rssi":-60,"source":"rssi","t":1000001.5,"type":"measurement"}',
    '{"accuracy":2.5,"beacon":"TEST-3","proximity":"near","rssi":-71,"source":"ranging","t":1000002,"type":"measurement"}',
    '{"revision":1,"t":1000000,"type":"layout"}',
    '{"layoutId":"3F2504E0-4F89-11D3-9A0C-0305E82C3301","revision":2,"t":1000000,"type":"layout"}',
    '{"kind":"startTour","optimize":true,"plan":[{"id":"shelf-3","title":"stop-shelf-3","x":30.5,"y":9.5}],"t":1000002,"type":"event"}',
    '{"kind":"stopDone","t":1000002.5,"type":"event"}',
    '{"t":1000003,"type":"truth","x":10.5,"y":9.5}',
    '{"distance":0.7,"source":"pedometer","steps":4,"t":1000004,"type":"step"}',
    '{"accuracy":10,"degrees":181.5,"source":"compass","t":1000005,"type":"heading"}',
    '{"major":1,"minor":7,"rssi":-72,"t":1000006,"type":"scan"}',
]


def messages(lines, **options):
    return [(violation.line, violation.reason) for violation in checker.check_lines(lines, **options)]


def reasons(lines, **options):
    return [violation.reason for violation in checker.check_lines(lines, **options)]


class ScanLineTests(unittest.TestCase):
    def test_scan_line_with_uuid_is_rejected(self):
        line = '{"major":1,"minor":7,"rssi":-72,"t":1,"type":"scan","uuid":"%s"}' % FOREIGN_UUID
        self.assertTrue(any("uuid" in reason for reason in reasons([line])))

    def test_scan_line_needs_major_minor_rssi(self):
        self.assertTrue(any("fehlt" in reason for reason in reasons(['{"t":1,"type":"scan","major":1}'])))


SESSION = (
    '{"app":"1.4.0 (123)","deviceModel":"iPhone15,3","os":"iOS 18.1","role":"evaluation",'
    '"scenario":"S1","schema":"indooro-recording/2","t":1792000000,"type":"session"}'
)


def session_line(**changes):
    obj = json.loads(SESSION)
    for key, value in changes.items():
        if value is None:
            obj.pop(key, None)
        else:
            obj[key] = value
    return json.dumps(obj)


class RecordingV2Tests(unittest.TestCase):
    def test_session_sync_and_marker_lines_are_accepted(self):
        lines = [
            SESSION,
            '{"marker":"M3","t":1792000004.9,"type":"truth","x":11.0,"y":5.0}',
            '{"label":"sync-1","t":1792000100,"type":"sync"}',
        ]
        self.assertEqual(checker.check_lines(lines), [])

    def test_session_without_optional_fields_and_ios_patch_version_pass(self):
        line = session_line(scenario=None, role=None, os="iOS 17.6.1", deviceModel="arm64", app="1.0 (7)")
        self.assertEqual(checker.check_lines([line]), [])

    def test_session_with_extra_free_text_field_is_rejected(self):
        for key in ("note", "deviceName", "name"):
            result = reasons([session_line(**{key: "Max iPhone"})])
            self.assertTrue(any(key in reason for reason in result), (key, result))

    def test_session_values_outside_patterns_are_rejected(self):
        bad = [
            {"schema": "indooro-recording/1"},
            {"scenario": "S5"},
            {"role": "tester"},
            {"deviceModel": "Max's iPhone"},
            {"deviceModel": "iPhone" + "1" * 30},
            {"os": "Android 14"},
            {"os": "iOS 18.1\n"},
            {"app": "x" * 33},
            {"app": "1.0 <build>"},
        ]
        for change in bad:
            self.assertTrue(reasons([session_line(**change)]), change)

    def test_session_missing_required_field_is_rejected(self):
        self.assertTrue(any("fehlt" in reason for reason in reasons([session_line(os=None)])))

    def test_bad_marker_is_rejected(self):
        for marker in ("M", "M1234", "m1", "Punkt A", "M1\n", 3):
            line = '{"marker":%s,"t":1,"type":"truth","x":1,"y":2}' % json.dumps(marker)
            self.assertTrue(reasons([line]), marker)

    def test_label_with_combining_scalar_is_rejected(self):
        # json.dumps escapes the scalar, so the checker sees the same text as the shared samples.
        for marker in ("M5\u0301", "M1\u20e3"):
            line = '{"marker":%s,"t":1,"type":"truth","x":1,"y":2}' % json.dumps(marker)
            self.assertTrue(reasons([line]), marker)
        line = '{"label":%s,"t":1,"type":"sync"}' % json.dumps("sync-5\u0301")
        self.assertTrue(reasons([line]))

    def test_bad_sync_label_or_extra_key_is_rejected(self):
        for line in (
            '{"label":"sync-","t":1,"type":"sync"}',
            '{"label":"sync-12345","t":1,"type":"sync"}',
            '{"label":"Mittagspause","t":1,"type":"sync"}',
            '{"label":"sync-1","t":1,"type":"sync","note":"x"}',
            '{"t":1,"type":"sync"}',
        ):
            self.assertTrue(reasons([line]), line)


class CleanRecordingTests(unittest.TestCase):
    def test_clean_recording_passes(self):
        self.assertEqual(checker.check_lines(CLEAN), [])

    def test_step_and_heading_lines_are_accepted(self):
        self.assertEqual(checker.check_lines([CLEAN[7], CLEAN[8]]), [])

    def test_blank_lines_are_ignored(self):
        self.assertEqual(checker.check_lines(["", "   ", CLEAN[0]]), [])

    def test_beacon_uuid_in_default_list_passes_in_any_case_and_form(self):
        lines = [
            '{"beacon":"b5caa23b-bb89-4040-99d2-fced3ea4a62b","rssi":-60,"source":"rssi","t":1,"type":"measurement"}',
            '{"beacon":"B5CAA23BBB89404099D2FCED3EA4A62B","rssi":-60,"source":"rssi","t":1,"type":"measurement"}',
        ]
        self.assertEqual(checker.check_lines(lines), [])

    def test_layout_id_uuid_is_allowed(self):
        line = '{"layoutId":"9C1E4B2A-0000-4F00-8A11-ABCDEF012345","revision":1,"t":1,"type":"layout"}'
        self.assertEqual(checker.check_lines([line]), [])


class SyntaxAndTypeTests(unittest.TestCase):
    def test_invalid_json_reports_line_number(self):
        found = messages([CLEAN[0], "{not json"])
        self.assertEqual(len(found), 1)
        self.assertEqual(found[0][0], 2)
        self.assertIn("kein gueltiges JSON", found[0][1])

    def test_non_object_line_fails(self):
        self.assertIn("kein JSON-Objekt", reasons(["[1,2,3]"])[0])

    def test_missing_type_fails(self):
        self.assertIn("'type' fehlt", reasons(['{"t":1}'])[0])

    def test_unknown_line_type_fails(self):
        self.assertIn("unbekannter Zeilentyp 'gps'", reasons(['{"t":1,"type":"gps"}'])[0])

    def test_nan_is_not_a_finite_number(self):
        found = reasons(['{"t":NaN,"type":"truth","x":1,"y":1}'])
        self.assertTrue(any("keine endliche Zahl" in reason for reason in found))

    def test_bool_is_not_accepted_as_number(self):
        found = reasons(['{"t":true,"type":"truth","x":1,"y":1}'])
        self.assertTrue(any("'t' ist keine endliche Zahl" in reason for reason in found))

    def test_wrong_value_types_fail(self):
        self.assertTrue(reasons(['{"rssi":1.5,"source":"rssi","beacon":"A","t":1,"type":"measurement"}']))
        self.assertTrue(reasons(['{"optimize":"yes","kind":"startTour","t":1,"type":"event"}']))
        self.assertTrue(reasons(['{"t":1,"type":"truth","x":null,"y":1}']))

    def test_invalid_enum_values_fail(self):
        self.assertTrue(reasons(['{"beacon":"A","rssi":-60,"source":"bluetooth","t":1,"type":"measurement"}']))
        self.assertTrue(reasons(['{"kind":"startTrip","t":1,"type":"event"}']))
        self.assertTrue(reasons(['{"beacon":"A","proximity":"close","rssi":-60,"source":"rssi","t":1,"type":"measurement"}']))
        self.assertTrue(reasons(['{"distance":1,"source":"gps","steps":1,"t":1,"type":"step"}']))

    def test_missing_required_key_fails(self):
        found = reasons(['{"rssi":-60,"source":"rssi","t":1,"type":"measurement"}'])
        self.assertIn("Schluessel 'beacon' fehlt", found[0])


class IdentityTests(unittest.TestCase):
    def test_device_name_key_fails(self):
        found = reasons(['{"deviceName":"Erik","t":1,"type":"truth","x":1,"y":1}'])
        self.assertIn("verbotener Schluessel 'deviceName'", found[0])

    def test_model_key_in_measurement_fails(self):
        line = '{"beacon":"A","model":"iPhone15,2","rssi":-60,"source":"rssi","t":1,"type":"measurement"}'
        self.assertIn("verbotener Schluessel 'model'", reasons([line])[0])

    def test_device_key_nested_in_plan_fails(self):
        line = '{"kind":"startTour","plan":[{"device":"x","id":"shelf-1","title":"stop-shelf-1","x":1,"y":2}],"t":1,"type":"event"}'
        found = reasons([line])
        self.assertTrue(any("plan[1]" in reason and "'device'" in reason for reason in found))

    def test_unknown_key_fails_generally(self):
        found = reasons(['{"extra":1,"t":1,"type":"truth","x":1,"y":1}'])
        self.assertIn("unbekannter Schluessel 'extra'", found[0])

    def test_foreign_uuid_in_beacon_fails(self):
        line = f'{{"beacon":"{FOREIGN_UUID}","rssi":-60,"source":"rssi","t":1,"type":"measurement"}}'
        self.assertIn("UUID-aehnlicher Wert in 'beacon'", reasons([line])[0])

    def test_bare_32_hex_uuid_not_in_list_fails(self):
        line = '{"beacon":"1a2b3c4d111122223333444455556666","rssi":-60,"source":"rssi","t":1,"type":"measurement"}'
        self.assertIn("UUID-aehnlicher Wert", reasons([line])[0])

    def test_allow_uuid_option_extends_list(self):
        line = f'{{"beacon":"{FOREIGN_UUID}","rssi":-60,"source":"rssi","t":1,"type":"measurement"}}'
        allowed = [checker.DEFAULT_ALLOWED_UUIDS[0], FOREIGN_UUID]
        self.assertEqual(checker.check_lines([line], allowed_uuids=allowed), [])

    def test_uuid_inside_free_text_fails_even_with_flag(self):
        line = f'{{"layoutId":"L1","revision":1,"shopName":"Shop {FOREIGN_UUID}","t":1,"type":"layout"}}'
        found = reasons([line], allow_free_text=True)
        self.assertEqual(len(found), 1)
        self.assertIn("UUID-aehnlicher Wert in 'shopName'", found[0])


class FreeTextTests(unittest.TestCase):
    def test_shop_name_fails_without_flag(self):
        line = '{"revision":1,"shopName":"Mein Laden","t":1,"type":"layout"}'
        self.assertIn("Freitext in 'shopName'", reasons([line])[0])

    def test_shop_name_passes_with_flag(self):
        line = '{"revision":1,"shopName":"Mein Laden","t":1,"type":"layout"}'
        self.assertEqual(checker.check_lines([line], allow_free_text=True), [])

    def test_plain_plan_title_fails_without_flag(self):
        line = '{"kind":"startTour","plan":[{"id":"shelf-3","title":"Brot","x":1,"y":2}],"t":1,"type":"event"}'
        self.assertIn("Freitext in 'title'", reasons([line])[0])

    def test_anonymized_stop_title_passes(self):
        line = '{"kind":"startTour","plan":[{"id":"shelf-3","title":"stop-shelf-3","x":1,"y":2}],"t":1,"type":"event"}'
        self.assertEqual(checker.check_lines([line]), [])

    def test_stop_id_must_be_identifier_shaped(self):
        line = '{"kind":"startTour","plan":[{"id":"shelf 3","title":"stop-x","x":1,"y":2}],"t":1,"type":"event"}'
        self.assertIn("kein Bezeichner", reasons([line])[0])

    def test_beacon_with_whitespace_fails(self):
        line = '{"beacon":"Eriks iPhone","rssi":-60,"source":"rssi","t":1,"type":"measurement"}'
        self.assertIn("kein Bezeichner", reasons([line])[0])


class LineReportingTests(unittest.TestCase):
    def test_violations_carry_one_based_line_numbers(self):
        bad_device = '{"deviceName":"x","t":1,"type":"truth","x":1,"y":1}'
        lines = [CLEAN[0], CLEAN[6], bad_device, CLEAN[7], "garbage"]
        found = messages(lines)
        self.assertEqual([line for line, _ in found], [3, 5])


class CommandLineTests(unittest.TestCase):
    def _run(self, argv):
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = checker.main(argv)
        return code, out.getvalue(), err.getvalue()

    def test_exit_codes_and_report_format(self):
        with tempfile.TemporaryDirectory() as directory:
            good = Path(directory) / "good.jsonl"
            bad = Path(directory) / "bad.jsonl"
            good.write_text("\n".join(CLEAN) + "\n", encoding="utf-8")
            bad.write_text(CLEAN[0] + '\n{"deviceName":"x","t":1,"type":"truth","x":1,"y":1}\n', encoding="utf-8")

            code, out, _ = self._run([str(good)])
            self.assertEqual(code, 0)
            self.assertIn("in Ordnung", out)

            code, out, _ = self._run([str(bad)])
            self.assertEqual(code, 1)
            self.assertIn(f"{bad}:2: verbotener Schluessel 'deviceName'", out)

            code, _, err = self._run([str(Path(directory) / "missing.jsonl")])
            self.assertEqual(code, 2)
            self.assertIn("nicht lesbar", err)

    def test_violation_wins_over_unreadable_file(self):
        with tempfile.TemporaryDirectory() as directory:
            bad = Path(directory) / "bad.jsonl"
            bad.write_text('{"t":1,"type":"gps"}\n', encoding="utf-8")
            code, _, _ = self._run([str(bad), str(Path(directory) / "missing.jsonl")])
            self.assertEqual(code, 1)

    def test_invalid_allow_uuid_argument_is_usage_error(self):
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            with self.assertRaises(SystemExit) as raised:
                checker.main(["--allow-uuid", "keine-uuid", "x.jsonl"])
        self.assertEqual(raised.exception.code, 2)


SAMPLES = Path(__file__).resolve().parents[2] / "recording" / "schema" / "samples"


def v3_session(**changes):
    session = {
        "type": "session", "t": 1792000000, "schema": "indooro-recording/3", "origin": "measured",
        "app": "Indooro 1.0", "deviceModel": "iPhone15,3", "os": "iOS 18.1",
    }
    session.update(changes)
    return json.dumps({k: v for k, v in session.items() if v is not None}, sort_keys=True)


SIM_SOURCE = {
    "kind": "simulator", "generator": "indooro-sim-lab", "version": "0.1.0", "seed": 7,
    "scenarioId": "aisle-change", "parameterHash": "0" * 64,
}
DATASET_SOURCE = {
    "kind": "dataset", "datasetId": "sample-set", "licence": "CC-BY-4.0", "citation": "Placeholder citation.",
    "converter": "converter-0.1.0",
}


def sim_session(**changes):
    values = {"origin": "simulated", "app": None, "deviceModel": None, "os": None,
              "receiver": "profile-ios-default", "source": dict(SIM_SOURCE)}
    values.update(changes)
    return v3_session(**values)


def ext_session(**changes):
    values = {"origin": "external", "app": None, "deviceModel": None, "os": None,
              "receiver": "Example Receiver 1", "source": dict(DATASET_SOURCE)}
    values.update(changes)
    return v3_session(**values)


class RecordingV3Tests(unittest.TestCase):
    def test_session_per_origin_passes(self):
        self.assertEqual(reasons([v3_session()]), [])
        self.assertEqual(reasons([sim_session()]), [])
        self.assertEqual(reasons([ext_session()]), [])
        full = dict(DATASET_SOURCE, doi="10.5555/x-1", url="https://example.org/a", archiveSha256="a" * 64)
        self.assertEqual(reasons([ext_session(source=full)]), [])

    def test_origin_is_required_and_must_be_known(self):
        self.assertTrue(any("origin missing" in r for r in reasons([v3_session(origin=None)])))
        self.assertTrue(reasons([v3_session(origin="estimated")]))
        self.assertTrue(reasons([v3_session(origin="unknown")]), "the reader-only value is not a writer value")

    def test_provenance_block_rules(self):
        self.assertTrue(any("source required" in r for r in reasons([sim_session(source=None)])))
        self.assertTrue(any("deviceModel not allowed" in r for r in reasons([sim_session(deviceModel="iPhone15,3")])))
        self.assertTrue(any("source not allowed" in r for r in reasons([v3_session(source=dict(SIM_SOURCE))])))
        self.assertTrue(reasons([v3_session(deviceModel=None)]))
        no_licence = {k: v for k, v in DATASET_SOURCE.items() if k != "licence"}
        self.assertTrue(any("licence required" in r for r in reasons([ext_session(source=no_licence)])))
        self.assertTrue(reasons([ext_session(source=dict(SIM_SOURCE))]), "source kind must match the origin")
        self.assertTrue(reasons([sim_session(source=dict(SIM_SOURCE, parameterHash="ABC123"))]))
        self.assertTrue(reasons([sim_session(source=dict(SIM_SOURCE, seed=-1))]))
        self.assertTrue(reasons([ext_session(source=dict(DATASET_SOURCE, doi="doi:10.5555/x"))]))
        self.assertTrue(reasons([ext_session(source=dict(DATASET_SOURCE, url="http://example.org"))]))
        self.assertTrue(reasons([ext_session(source=dict(DATASET_SOURCE, url="https://user:pw@example.org"))]))

    def test_denied_keys_are_named_in_every_provenance_object(self):
        self.assertTrue(any("deviceName" in r for r in reasons([v3_session(deviceName="Max")])))
        self.assertTrue(any("verbotener Schluessel 'name'" in r for r in reasons([sim_session(source=dict(SIM_SOURCE, name="x"))])))
        self.assertTrue(any("verbotener" in r for r in reasons([v3_session(environment={"host": "x"})])))
        self.assertTrue(any("verbotener" in r for r in reasons([sim_session(beacons=[{"id": "A", "x": 0, "y": 0, "uuid": "x"}])])))

    def test_citation_is_the_only_free_text_and_is_guarded(self):
        for citation in ("Contact someone@example.org", "see https://user:pw@example.org/x", FOREIGN_UUID,
                         "id " + FOREIGN_UUID, "tab\there", "", "x" * 401):
            found = reasons([ext_session(source=dict(DATASET_SOURCE, citation=citation))])
            self.assertTrue(any("source.citation" in r for r in found), (citation, found))
        self.assertEqual(reasons([ext_session(source=dict(DATASET_SOURCE, citation="Ä long citation with (parentheses), 2024."))]), [])

    def test_receiver_environment_and_beacons(self):
        self.assertTrue(reasons([sim_session(receiver="Max's iPhone")]))
        self.assertTrue(reasons([v3_session(receiver="iPhone14,5")]), "measured receiver must equal deviceModel")
        self.assertEqual(reasons([v3_session(receiver="iPhone15,3")]), [])
        self.assertEqual(reasons([v3_session(environment={"layoutId": "room", "beaconCount": 4, "ceilingHeightM": 3.0})]), [])
        for bad in ({"notes": "x"}, {"beaconCount": 1001}, {"ceilingHeightM": 0}, {"ceilingHeightM": 31}, {"beaconCount": 1.5}):
            self.assertTrue(reasons([v3_session(environment=bad)]), bad)
        good = {"id": "Indooro1", "x": 0.5, "y": 1, "measuredPower": -59, "txPower": -4, "intervalMs": 100}
        self.assertEqual(reasons([sim_session(beacons=[good])]), [])
        for bad in ({"id": "A", "measuredPower": -59}, dict(good, measuredPower=-29), dict(good, intervalMs=19),
                    dict(good, txPower=21), dict(good, x="1")):
            self.assertTrue(reasons([sim_session(beacons=[bad])]), bad)
        self.assertTrue(reasons([sim_session(beacons=[good] * 257)]))

    def test_session_must_be_first_and_unique_in_v3(self):
        measurement = CLEAN[0]
        found = messages([measurement, v3_session()])
        self.assertEqual([line for line, reason in found if "R1" in reason], [2])
        found = messages([v3_session(), CLEAN[1], v3_session()])
        self.assertEqual([line for line, reason in found if "R2" in reason], [3])
        self.assertEqual(reasons(["", v3_session(), CLEAN[0]]), [], "blank lines do not count")

    def test_v2_keeps_its_behaviour_and_does_not_accept_v3_keys(self):
        v2 = session_line(origin="measured")
        self.assertTrue(any("origin" in r for r in reasons([v2])))
        self.assertEqual(reasons([CLEAN[0], session_line()]), [], "a /2 session may follow other lines")
        self.assertEqual(reasons([session_line(), session_line()]), [], "/2 is not checked for a single session")
        self.assertEqual(reasons([session_line(role="exploration", shadowMode=True)]), [])
        self.assertTrue(reasons([session_line(shadowMode="yes")]))

    def test_schema_enum_lists_both_versions(self):
        self.assertTrue(reasons([session_line(schema="indooro-recording/4")]))
        self.assertTrue(reasons([v3_session(schema="indooro-recording/4")]))

    def test_truth_kind(self):
        self.assertEqual(reasons(['{"t":1,"type":"truth","x":1,"y":1,"kind":"continuous"}']), [])
        self.assertEqual(reasons(['{"t":1,"type":"truth","x":1,"y":1,"marker":"M1","kind":"marker"}']), [])
        self.assertTrue(reasons(['{"t":1,"type":"truth","x":1,"y":1,"marker":"M1","kind":"continuous"}']))
        self.assertTrue(reasons(['{"t":1,"type":"truth","x":1,"y":1,"kind":"estimate"}']))

    def test_shadow_line(self):
        ok = '{"t":1,"type":"shadow","legacy":{"status":"tracking","x":1,"y":2,"confidence":0.5,"t":1},"engine":{"status":"none"}}'
        self.assertEqual(reasons([ok]), [])
        self.assertTrue(reasons(['{"t":1,"type":"shadow","legacy":{"status":"lost"},"engine":{"status":"none"}}']))
        self.assertTrue(reasons(['{"t":1,"type":"shadow","legacy":{"status":"none"}}']))
        self.assertTrue(reasons(['{"t":1,"type":"shadow","legacy":{"status":"none","name":"x"},"engine":{"status":"none"}}']))
        self.assertTrue(reasons(['{"t":1,"type":"shadow","legacy":{"status":"none"},"engine":{"status":"none"},"note":"x"}']))


class SampleTests(unittest.TestCase):
    """The shared conformance samples (recording/schema/samples) against the checker."""

    def check(self, path):
        return checker.check_lines(checker.split_lines(path.read_text(encoding="utf-8")))

    def test_every_valid_sample_passes(self):
        paths = sorted((SAMPLES / "valid").glob("*.jsonl"))
        self.assertGreaterEqual(len(paths), 8)
        for path in paths:
            self.assertEqual(self.check(path), [], path.name)

    def test_every_invalid_sample_fails_with_a_line_number(self):
        expectations = json.loads((SAMPLES / "expectations.json").read_text(encoding="utf-8"))
        paths = sorted((SAMPLES / "invalid").glob("*.jsonl"))
        self.assertGreaterEqual(len(paths), 12)
        for path in paths:
            violations = self.check(path)
            self.assertTrue(violations, path.name)
            self.assertIn(expectations[f"invalid/{path.stem}"]["line"], [v.line for v in violations], path.name)

    def test_command_line_reports_file_and_line(self):
        sample = SAMPLES / "invalid" / "v3-missing-origin.jsonl"
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            code = checker.main([str(sample)])
        self.assertEqual(code, 1)
        self.assertIn(f"{sample}:1: ", out.getvalue())
        self.assertIn("origin missing", out.getvalue())


if __name__ == "__main__":
    unittest.main()
