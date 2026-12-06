"""The anonymization checker and the schema runner (recording/conformance) must agree on the shared samples.

Both validators are stdlib-only Python. The checker owns anonymity patterns, the runner owns the schema file; for the
rules both implement (structure, origin blocks, anonymity keys) their verdict on every sample has to be the same.
"""

import json
import sys
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(REPO / "recording" / "conformance"))

import check_recording_anonymized as checker  # noqa: E402
import run_conformance as runner  # noqa: E402

# Rules or behaviour that exist on one side only. Every entry says why; the test below proves the list is exact.
INTENTIONAL_DIFFERENCES = {
    # R7 (measurement beacon not in session.beacons) is only a warning in the runner; the checker has no such rule.
    "rules": {"R7"},
    # A reader skips unknown line types (Swift, Lab); both strict validators reject them. No difference in verdict.
    "unknown line type": "both reject",
    # Free text (layout.shopName, event.plan[].title) is plain `string` in the schema; the checker restricts it
    # (--allow-free-text) because it owns the anonymity rules. No sample uses free text, so no verdict differs.
    "free text": "checker stricter than the schema",
}


class AgreementTests(unittest.TestCase):
    def setUp(self):
        self.schema = runner.load_schema()
        self.samples = runner.sample_files()

    def verdicts(self, path):
        text = path.read_text(encoding="utf-8")
        checker_lines = {v.line for v in checker.check_lines(checker.split_lines(text))}
        runner_lines = {v.line for v in runner.check_text(self.schema, text)[0]}
        return checker_lines, runner_lines

    def test_same_verdict_on_every_sample(self):
        for key, path in self.samples.items():
            checker_lines, runner_lines = self.verdicts(path)
            self.assertEqual(bool(checker_lines), bool(runner_lines), key)

    def test_same_lines_are_reported_on_every_sample(self):
        for key, path in self.samples.items():
            checker_lines, runner_lines = self.verdicts(path)
            self.assertEqual(checker_lines, runner_lines, key)

    def test_expectations_agree_with_both(self):
        expectations = json.loads(runner.EXPECTATIONS_PATH.read_text(encoding="utf-8"))
        for key, expected in expectations.items():
            checker_lines, _ = self.verdicts(self.samples[key])
            self.assertEqual(bool(checker_lines), not expected["valid"], key)

    def test_no_sample_hits_an_intentional_difference_by_accident(self):
        self.assertEqual(INTENTIONAL_DIFFERENCES["rules"], {"R7"})
        for key, path in self.samples.items():
            _, warnings = runner.check_text(self.schema, path.read_text(encoding="utf-8"))
            self.assertEqual({w.rule for w in warnings} - INTENTIONAL_DIFFERENCES["rules"], set(), key)

    def test_unknown_line_type_is_rejected_by_both(self):
        line = '{"type":"gps","t":1}'
        self.assertTrue(checker.check_lines([line]))
        self.assertTrue(runner.check_text(self.schema, line + "\n")[0])

    def test_denied_keys_are_rejected_by_both(self):
        for key in sorted(checker.DENIED_KEYS):
            line = json.dumps({"type": "sync", "t": 1, "label": "sync-1", key: "x"})
            self.assertTrue(checker.check_lines([line]), key)
            self.assertTrue(runner.check_text(self.schema, line + "\n")[0], key)

    def test_origin_blocks_agree_on_generated_variants(self):
        base = json.loads((runner.SAMPLES_DIR / "valid" / "v3-simulated.jsonl").read_text(encoding="utf-8").split("\n")[0])
        variants = []
        for key in ("source", "receiver", "origin"):
            variants.append({k: v for k, v in base.items() if k != key})
        for key in ("app", "deviceModel", "os"):
            variants.append(dict(base, **{key: "iPhone15,3" if key == "deviceModel" else "x"}))
        variants.append(dict(base, source=dict(base["source"], parameterHash="ABC")))
        variants.append(dict(base, source=dict(base["source"], seed=-1)))
        variants.append(dict(base, source=dict(base["source"], kind="dataset")))
        variants.append(dict(base, origin="measured"))
        variants.append(dict(base, receiver="Max's iPhone"))
        variants.append(dict(base, environment={"beaconCount": 2000}))
        variants.append(base)
        for variant in variants:
            line = json.dumps(variant)
            self.assertEqual(
                bool(checker.check_lines([line])),
                bool(runner.check_text(self.schema, line + "\n")[0]),
                line,
            )


if __name__ == "__main__":
    unittest.main()
