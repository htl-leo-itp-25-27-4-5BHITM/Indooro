"""Tests for check_test_inventory.py: each case builds a temporary git repository."""
import json
import os
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
CHECKER = os.path.join(HERE, "check_test_inventory.py")
GOOD_REASON = "Manual hardware scripts, not automated."  # >= 20 characters
WF = ".github/workflows/w.yaml"


class Repo:
    def __init__(self, tmp):
        self.root = tmp
        self._git("init", "-q")

    def _git(self, *args):
        subprocess.run(["git", "-C", self.root, *args], check=True, capture_output=True)

    def write(self, rel, text=""):
        path = os.path.join(self.root, rel)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w", encoding="utf-8") as handle:
            handle.write(text)

    def commit_all(self):
        self._git("add", "-A")

    def inventory(self, suites, exempt):
        self.write(".github/test-inventory.json", json.dumps({"version": 1, "suites": suites, "exempt": exempt}))
        self.commit_all()


def suite(prefix="scripts/tool/", command="unittest discover -s scripts/tool", workflow=WF, sid="tool"):
    return {"id": sid, "prefix": prefix, "workflow": workflow, "command": command}


class CheckerTest(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self._tmp.cleanup)
        self.repo = Repo(self._tmp.name)
        self.repo.write(WF, "run: python3 -m unittest discover -s scripts/tool\n")
        self.repo.write("scripts/tool/test_tool.py", "")

    def run_checker(self):
        result = subprocess.run(
            [sys.executable, "-I", CHECKER, "--root", self.repo.root],
            capture_output=True, text=True, timeout=60)
        return result.returncode, result.stdout + result.stderr

    def test_consistent_repository_returns_0(self):
        self.repo.inventory([suite()], [])
        code, out = self.run_checker()
        self.assertEqual(code, 0, out)

    def test_file_without_suite(self):
        self.repo.write("scripts/newtool/test_newtool.py", "")
        self.repo.inventory([suite()], [])
        code, out = self.run_checker()
        self.assertEqual(code, 1)
        self.assertIn("scripts/newtool/test_newtool.py", out)
        self.assertIn("no suite or exempt entry covers it", out)

    def test_command_missing_in_workflow(self):
        self.repo.inventory([suite(command="npm run nothing")], [])
        code, out = self.run_checker()
        self.assertEqual(code, 1)
        self.assertIn("tool", out)
        self.assertIn(WF, out)
        self.assertIn("npm run nothing", out)

    def test_missing_workflow_file(self):
        self.repo.inventory([suite(workflow=".github/workflows/absent.yaml")], [])
        code, out = self.run_checker()
        self.assertEqual(code, 1)
        self.assertIn(".github/workflows/absent.yaml", out)

    def test_stale_suite_prefix(self):
        self.repo.inventory([suite(), suite(prefix="scripts/gone/", sid="gone")], [])
        code, out = self.run_checker()
        self.assertEqual(code, 1)
        self.assertIn("scripts/gone/", out)

    def test_stale_exempt_prefix(self):
        self.repo.inventory([suite()], [{"prefix": "old/", "reason": GOOD_REASON}])
        code, out = self.run_checker()
        self.assertEqual(code, 1)
        self.assertIn("old/", out)

    def test_exempt_reason_empty(self):
        self.repo.write("Beacons/test_scan.py", "")
        self.repo.inventory([suite()], [{"prefix": "Beacons/", "reason": ""}])
        code, out = self.run_checker()
        self.assertEqual(code, 1)
        self.assertIn("Beacons/", out)

    def test_exempt_reason_19_characters(self):
        self.repo.write("Beacons/test_scan.py", "")
        reason = "x" * 19
        self.repo.inventory([suite()], [{"prefix": "Beacons/", "reason": reason}])
        code, out = self.run_checker()
        self.assertEqual(code, 1)
        self.assertIn("Beacons/", out)

    def test_exempt_reason_20_characters_is_valid(self):
        self.repo.write("Beacons/test_scan.py", "")
        self.repo.inventory([suite()], [{"prefix": "Beacons/", "reason": "x" * 20}])
        code, out = self.run_checker()
        self.assertEqual(code, 0, out)

    def test_longest_prefix_wins_exempt_inside_suite(self):
        self.repo.write("scripts/tool/full_run/test_full.py", "")
        self.repo.inventory([suite()], [{"prefix": "scripts/tool/full_run/", "reason": GOOD_REASON}])
        code, out = self.run_checker()
        self.assertEqual(code, 0, out)

    def test_duplicate_prefix_is_ambiguous(self):
        self.repo.inventory([suite()], [{"prefix": "scripts/tool/", "reason": GOOD_REASON}])
        code, out = self.run_checker()
        self.assertEqual(code, 1)
        self.assertIn("scripts/tool/", out)
        self.assertIn("more than once", out)

    def test_test_file_patterns_are_detected(self):
        files = [
            "py/test_a.py", "ts/a.test.ts", "tsx/a.test.tsx", "mjs/a.test.mjs",
            "spec/a.spec.mjs", "java/src/test/java/p/FooIT.java",
            "java/src/test/java/p/FooTest.java", "swift/FooTests.swift",
        ]
        for rel in files:
            self.repo.write(rel, "")
        self.repo.inventory([suite()], [])
        code, out = self.run_checker()
        self.assertEqual(code, 1)
        for rel in files:
            self.assertIn(rel, out)

    def test_helper_files_are_not_test_files(self):
        for rel in ("py/helper.py", "ts/util.ts", "java/src/test/java/p/Support.java", "swift/Model.swift"):
            self.repo.write(rel, "")
        self.repo.inventory([suite()], [])
        code, out = self.run_checker()
        self.assertEqual(code, 0, out)


if __name__ == "__main__":
    unittest.main()
