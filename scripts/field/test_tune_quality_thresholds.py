"""Tests for tune_quality_thresholds.py (use-aisle-confidence-in-navigation task 5.4, scenario "Reliability table")."""

import contextlib
import io
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import tune_quality_thresholds as tune  # noqa: E402

FIXTURES = Path(__file__).resolve().parent / "fixtures" / "quality"
HEADER = ",".join(tune.HEADER)


def run(path, *extra):
    out, err = io.StringIO(), io.StringIO()
    with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
        code = tune.main([str(path), *extra])
    return code, out.getvalue(), err.getvalue()


class ReliabilityTableTests(unittest.TestCase):
    def test_fixture_matches_the_committed_table_and_is_deterministic(self):
        source = FIXTURES / "replay-quality.csv"
        code, first, _ = run(source)
        self.assertEqual(code, 0)
        self.assertEqual(first, (FIXTURES / "replay-quality.expected.md").read_text(encoding="utf-8"))
        self.assertEqual(first, run(source)[1])

    def test_rates_and_shares_per_bin(self):
        ticks = tune.read_ticks(FIXTURES / "replay-quality.csv")
        report = tune.build_report(ticks)
        self.assertIn("| 0.6-0.7 | 5 | 0.500 | 5 | 4 | 0.800 |", report)
        self.assertIn("| 2-3 m | 3 | 0.333 | 3 | 3 | 1.000 |", report)
        self.assertIn("| 0-1 m | 1 | 0.111 | 0 | 0 | - |", report, "a bin without scored ticks has no rate")

    def test_state_filter_selects_ticks(self):
        ticks = tune.read_ticks(FIXTURES / "replay-quality.csv")
        report = tune.build_report(ticks, "tracking")
        self.assertIn("selected ticks: 6", report)
        self.assertNotIn("0.2-0.3", report)

    def test_bin_edges_are_stable_for_decimal_values(self):
        self.assertEqual(tune._bin_index(0.3, 0.1), 3)
        self.assertEqual(tune._bin_index(0.7, 0.1), 7)
        self.assertEqual(tune._bin_index(3.0, 1.0), 3)

    def test_bad_input_exits_with_two(self):
        with tempfile.TemporaryDirectory() as tmp:
            bad_header = Path(tmp) / "a.csv"
            bad_header.write_text("x,y\n1,2\n", encoding="utf-8")
            self.assertEqual(run(bad_header)[0], 2)
            bad_state = Path(tmp) / "b.csv"
            bad_state.write_text(f"{HEADER}\n0.35,0.5,2.0,lost,1,1\n", encoding="utf-8")
            code, _, err = run(bad_state)
            self.assertEqual(code, 2)
            self.assertIn("unknown state", err)
            bad_number = Path(tmp) / "c.csv"
            bad_number.write_text(f"{HEADER}\n0.35,abc,2.0,tracking,1,1\n", encoding="utf-8")
            self.assertEqual(run(bad_number)[0], 2)
            self.assertEqual(run(Path(tmp) / "missing.csv")[0], 2)

    def test_empty_input_gives_an_empty_table(self):
        with tempfile.TemporaryDirectory() as tmp:
            empty = Path(tmp) / "e.csv"
            empty.write_text(HEADER + "\n", encoding="utf-8")
            code, out, _ = run(empty)
        self.assertEqual(code, 0)
        self.assertIn("(no ticks)", out)


if __name__ == "__main__":
    unittest.main()
