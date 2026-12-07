"""Tests fuer make_synthetic_recordings.py (Generalprobe des Feldtags)."""

import hashlib
import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import check_recording_anonymized as checker  # noqa: E402
import make_synthetic_recordings as msr  # noqa: E402


def read(path):
    return [json.loads(line) for line in path.read_text(encoding="utf-8").splitlines() if line.strip()]


# sha256 of every file written by write_all, recorded BEFORE the channel-model adoption (EP-25, task 1.3).
# A changed hash means the generator output changed. Fix the code, not the table; a table change needs a
# recorded decision in the PR.
GOLDEN_SHA256 = {
    "rehearsal-eval-1.jsonl": "c1a857d5f56dfb911d7cdfb7b9cd9cebef1ba87dd818c7d0404aa06c73301f08",
    "rehearsal-eval-2.jsonl": "65d4c59e74c8b6b566062f62390d02e5585c833067e279fb8d6ad373648b5812",
    "rehearsal-eval-3.jsonl": "1428f60f89ec21f17b851e3adae28ad6ca84c1576272a433823692216144344f",
    "rehearsal-eval-bad-beacon4.jsonl": "115016539e75fd30ca80d1e9c9b88bfe9e1ee730ece935c4e9f31bf34347dded",
    "rehearsal-calibration-1.jsonl": "9b6fc1d63e5053c2e22cffe2a3ae06f3ffac04987105020bb6c016856fddd457",
}


class GeneratorTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.out = Path(self.tmp.name)

    def test_output_is_deterministic(self):
        first = msr.write_all(self.out / "a")
        second = msr.write_all(self.out / "b")
        for a, b in zip(first, second):
            self.assertEqual(a.read_bytes(), b.read_bytes(), a.name)

    def test_output_matches_the_recorded_golden_hashes(self):
        written = {p.name: hashlib.sha256(p.read_bytes()).hexdigest() for p in msr.write_all(self.out)}
        self.assertEqual(written, GOLDEN_SHA256)

    def test_channel_constants_equal_the_field_testroom_profile(self):
        # EP-25 task 5.1: the generator constants come from channel/profiles (profile field-testroom).
        profile = json.loads((msr.REPO_ROOT / "channel" / "profiles" / "indooro-channel-profiles.json").read_text(encoding="utf-8"))
        params = next(p for p in profile["profiles"] if p["id"] == "field-testroom")["params"]
        self.assertEqual(msr.TX_POWER_AT_1M, params["p1m_dbm"])
        self.assertEqual(msr.PATH_LOSS_EXPONENT, params["path_loss_n"])
        self.assertEqual(msr.DEFAULT_RSSI_SIGMA_DB, params["sigma_fast_db"])
        self.assertEqual(msr.RunSpec.__dataclass_fields__["rssi_sigma_db"].default, params["sigma_fast_db"])
        self.assertEqual(msr.FLOOR_DISTANCE_M, params["d0_m"])

    def test_committed_layout_fixture_matches_the_generator(self):
        self.assertEqual(msr.LAYOUT_FIXTURE.read_text(encoding="utf-8"), msr.dump_layout(msr.build_layout()))

    def test_layout_is_the_test_room(self):
        layout = msr.build_layout()
        kinds = [e["type"] for e in layout["elements"]]
        self.assertEqual(layout["gridSize"], {"width": 5, "height": 9})
        self.assertEqual(kinds.count("shelf"), 8)
        self.assertEqual(kinds.count("beacon"), 4)

    def test_every_file_passes_the_anonymization_check(self):
        for path in msr.write_all(self.out):
            lines = checker.split_lines(path.read_text(encoding="utf-8"))
            self.assertEqual(checker.check_lines(lines), [], path.name)

    def test_files_are_rehearsal_not_synthetic_and_carry_a_session(self):
        for spec, path in zip(msr.RUN_SPECS, msr.write_all(self.out)):
            self.assertTrue(path.name.startswith(msr.REHEARSAL_PREFIX))
            first = read(path)[0]
            self.assertEqual(first["type"], "session")
            # Changed from /2 by extend-recording-format-provenance: generators write /3 with origin simulated.
            self.assertEqual(first["schema"], "indooro-recording/3")
            self.assertEqual(first["role"], spec.role)

    def test_three_good_evaluation_runs_have_enough_epochs_and_all_beacons(self):
        good = [s for s in msr.RUN_SPECS if s.role == "evaluation" and not s.silent_beacons]
        self.assertEqual(len(good), 3)
        paths = {p.name: p for p in msr.write_all(self.out)}
        for spec in good:
            records = read(paths[spec.name])
            truths = [r["t"] for r in records if r["type"] == "truth"]
            epochs = (max(truths) - min(truths)) / msr.TICK_S
            self.assertGreaterEqual(epochs, 150, spec.name)
            heard = {r["beacon"] for r in records if r["type"] == "measurement"}
            self.assertEqual(heard, {b[0] for b in msr.BEACONS})
            self.assertTrue(all("marker" in r for r in records if r["type"] == "truth"))

    def test_the_bad_run_never_hears_beacon_4_and_the_calibration_run_is_marked(self):
        paths = {p.name: p for p in msr.write_all(self.out)}
        bad = read(paths["rehearsal-eval-bad-beacon4.jsonl"])
        self.assertNotIn("Indooro4", {r.get("beacon") for r in bad})
        self.assertEqual(read(paths["rehearsal-calibration-1.jsonl"])[0]["role"], "calibration")

    def test_session_declares_the_simulated_origin_and_a_complete_source(self):
        for spec, path in zip(msr.RUN_SPECS, msr.write_all(self.out)):
            session = read(path)[0]
            self.assertEqual(session["origin"], "simulated", spec.name)
            for key in ("app", "deviceModel", "os"):
                self.assertNotIn(key, session, spec.name)
            self.assertEqual(session["receiver"], msr.receiver_profile(spec.device_model))
            source = session["source"]
            self.assertEqual(source["kind"], "simulator")
            self.assertEqual(source["generator"], "make_synthetic_recordings")
            self.assertEqual(source["version"], msr.GENERATOR_VERSION)
            self.assertEqual(source["seed"], spec.seed)
            self.assertEqual(source["scenarioId"], spec.name[: -len(".jsonl")])
            self.assertRegex(source["parameterHash"], r"^[0-9a-f]{64}$")

    def test_receiver_profile_is_derived_from_the_device_model(self):
        self.assertEqual(msr.receiver_profile("iPhone15,3"), "profile-iphone15-3")
        self.assertEqual(msr.receiver_profile("iPhone14,5"), "profile-iphone14-5")

    def test_parameter_hash_is_deterministic_and_depends_on_the_parameters(self):
        specs = {s.name: s for s in msr.RUN_SPECS}
        first, same = specs["rehearsal-eval-1.jsonl"], specs["rehearsal-eval-1.jsonl"]
        self.assertEqual(msr.parameter_hash(first), msr.parameter_hash(same))
        self.assertEqual(msr.parameter_hash(specs["rehearsal-eval-1.jsonl"]), msr.parameter_hash(specs["rehearsal-eval-2.jsonl"]),
                         "seed and device do not change the parameters")
        self.assertNotEqual(msr.parameter_hash(first), msr.parameter_hash(specs["rehearsal-eval-bad-beacon4.jsonl"]))

    def test_rerun_is_byte_identical_including_the_hash(self):
        first = [p.read_bytes() for p in msr.write_all(self.out / "a")]
        second = [p.read_bytes() for p in msr.write_all(self.out / "b")]
        self.assertEqual(first, second)

    def test_measurements_and_truth_are_unchanged_from_the_v2_generator(self):
        """SHA-256 of every line after the session line, taken from the output of the /2 generator before this change."""
        expected = {
            "rehearsal-calibration-1.jsonl": "1cb9898cb3db29fb0c93c632e8f458b085d725b60406a278f847024e42b1914d",
            "rehearsal-eval-1.jsonl": "610dac086ebb72e4689b1d753342fbf64a21b6185327a5538a1bca92de53d718",
            "rehearsal-eval-2.jsonl": "322484a3e02f8f54f690d3b1ae697d78ef6edfbf0ab2b05c47560b59a818113c",
            "rehearsal-eval-3.jsonl": "827650f58ffa09916ae5c2c0def456a2e008d4a647c96556338fcbc2b74e34e0",
            "rehearsal-eval-bad-beacon4.jsonl": "e0278903d51cc9fbc3c23c99179ccd99e29faa3c1d24f4b55cb0022877109ce0",
        }
        for path in msr.write_all(self.out):
            body = "".join(path.read_text(encoding="utf-8").splitlines(keepends=True)[1:])
            self.assertEqual(hashlib.sha256(body.encode("utf-8")).hexdigest(), expected[path.name], path.name)


if __name__ == "__main__":
    unittest.main()
