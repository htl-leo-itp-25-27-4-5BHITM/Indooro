"""Unit tests for scripts/ci/check_failsafe_reports.py (standard library only)."""
import io
import os
import subprocess
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import check_failsafe_reports as checker  # noqa: E402


class CheckFailsafeReportsTest(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self._tmp.cleanup)
        self.module = Path(self._tmp.name)
        self.src = self.module / "src" / "test" / "java"
        self.reports = self.module / "target" / "failsafe-reports"

    def it(self, package, name):
        d = self.src / package.replace(".", "/")
        d.mkdir(parents=True, exist_ok=True)
        (d / f"{name}.java").write_text(f"package {package};\nclass {name} {{}}\n")

    def report(self, package, name, attrs='tests="1" skipped="0"'):
        self.reports.mkdir(parents=True, exist_ok=True)
        (self.reports / f"TEST-{package}.{name}.xml").write_text(
            f'<?xml version="1.0"?><testsuite name="{package}.{name}" {attrs}></testsuite>')

    def run_check(self, *manual, reports=None):
        argv = ["--module", str(self.module)]
        if reports:
            argv += ["--reports", reports]
        for m in manual:
            argv += ["--manual", m]
        out = io.StringIO()
        with redirect_stdout(out):
            code = checker.main(argv)
        return code, out.getvalue()

    def test_all_ran(self):
        self.it("at.htl.a", "FooIT")
        self.it("at.htl.b", "BarIT")
        self.report("at.htl.a", "FooIT", 'tests="3" skipped="0"')
        self.report("at.htl.b", "BarIT", 'tests="1" skipped="0"')
        self.assertEqual(self.run_check()[0], 0)

    def test_report_directory_missing(self):
        self.it("at.htl.a", "FooIT")
        code, out = self.run_check()
        self.assertEqual(code, 1)
        self.assertIn("failsafe-reports", out)

    def test_it_without_report(self):
        self.it("at.htl.a", "FooIT")
        self.reports.mkdir(parents=True)
        code, out = self.run_check()
        self.assertEqual(code, 1)
        self.assertIn("FooIT", out)

    def test_skipped(self):
        self.it("at.htl.a", "FooIT")
        self.report("at.htl.a", "FooIT", 'tests="2" skipped="1"')
        code, out = self.run_check()
        self.assertEqual(code, 1)
        self.assertIn("FooIT", out)
        self.assertIn("skipped", out)
        self.assertIn("1", out)

    def test_zero_tests(self):
        self.it("at.htl.a", "FooIT")
        self.report("at.htl.a", "FooIT", 'tests="0" skipped="0"')
        code, out = self.run_check()
        self.assertEqual(code, 1)
        self.assertIn("FooIT", out)

    def test_manual_absent_allowed(self):
        self.it("at.htl.a", "FooIT")
        self.it("at.htl.fullrun", "StoreOnboardingFullRunIT")
        self.report("at.htl.a", "FooIT")
        code, out = self.run_check("StoreOnboardingFullRunIT")
        self.assertEqual(code, 0)
        self.assertNotIn("StoreOnboardingFullRunIT", out)

    def test_stale_manual_name(self):
        self.it("at.htl.a", "FooIT")
        self.report("at.htl.a", "FooIT")
        code, out = self.run_check("DoesNotExistIT")
        self.assertEqual(code, 1)
        self.assertIn("DoesNotExistIT", out)

    def test_missing_tests_attribute(self):
        self.it("at.htl.a", "FooIT")
        self.report("at.htl.a", "FooIT", 'skipped="0"')
        code, out = self.run_check()
        self.assertEqual(code, 1)
        self.assertIn("FooIT", out)

    def test_missing_skipped_attribute(self):
        self.it("at.htl.a", "FooIT")
        self.report("at.htl.a", "FooIT", 'tests="1"')
        self.assertEqual(self.run_check()[0], 1)

    def test_cli_exit_code(self):
        self.it("at.htl.a", "FooIT")
        script = Path(checker.__file__)
        proc = subprocess.run([sys.executable, "-I", str(script), "--module", str(self.module)],
                              capture_output=True, text=True)
        self.assertEqual(proc.returncode, 1)


if __name__ == "__main__":
    unittest.main()
