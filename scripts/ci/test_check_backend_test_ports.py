"""Unit tests for scripts/ci/check_backend_test_ports.py (standard library only)."""
import io
import os
import subprocess
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import check_backend_test_ports as checker  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[2]
MVNW = "backend/indooro_server/mvnw"


class MvnwModeTest(unittest.TestCase):
    def test_non_executable_fails_and_names_file(self):
        findings = checker.check_mvnw_mode(f"100644 abc 0\t{MVNW}\n")
        self.assertEqual(len(findings), 1)
        self.assertIn(MVNW, findings[0].message)

    def test_executable_passes(self):
        self.assertEqual(checker.check_mvnw_mode(f"100755 abc 0\t{MVNW}\n"), [])

    def test_not_in_git_is_skipped_with_reason(self):
        self.assertIsNone(checker.check_mvnw_mode(""))
        self.assertIn("skipped", checker.SKIP_REASON_MVNW)


class TestPortPropertyTest(unittest.TestCase):
    def test_present(self):
        self.assertEqual(checker.check_test_port_property("a=b\n%test.quarkus.http.test-port=0\n"), [])

    def test_whitespace_tolerated(self):
        self.assertEqual(checker.check_test_port_property("  %test.quarkus.http.test-port = 0  \n"), [])

    def test_absent_fails(self):
        self.assertEqual(len(checker.check_test_port_property("quarkus.http.port=8080\n")), 1)

    def test_commented_out_fails(self):
        self.assertEqual(len(checker.check_test_port_property("#%test.quarkus.http.test-port=0\n")), 1)

    def test_other_value_fails(self):
        self.assertEqual(len(checker.check_test_port_property("%test.quarkus.http.test-port=8081\n")), 1)


class FixedPortsTest(unittest.TestCase):
    def scan(self, text, path="src/test/java/at/htl/Foo.java", allow=None):
        return checker.find_fixed_ports({path: text}, allow if allow is not None else {})

    def test_stub_port_constant_fails(self):
        findings = self.scan("class A { static final int STUB_PORT = 18761; }")
        self.assertTrue(findings)
        self.assertEqual(findings[0].path, "src/test/java/at/htl/Foo.java")

    def test_default_port_constant_fails(self):
        self.assertTrue(self.scan("private static final int DEFAULT_PORT = 9201;"))
        self.assertTrue(self.scan("private final static int OS_PORT = 9200;"))

    def test_free_port_call_passes(self):
        self.assertEqual(self.scan("static final int STUB_PORT = TestPorts.freePort();"), [])

    def test_literal_8081_fails(self):
        self.assertTrue(self.scan('String u = "http://localhost:8081/x";'))

    def test_literal_in_comment_passes(self):
        self.assertEqual(self.scan("// was 8081 before\n/* 18761 and\n 18762 */ int x = 1;"), [])

    def test_allow_list_entry_passes(self):
        text = "private static final int DEFAULT_OPENSEARCH_PORT = 9201;"
        path = "backend/indooro_server/src/test/java/at/htl/testsupport/TestPorts.java"
        self.assertEqual(self.scan(text, path, {path: "reason"}), [])

    def test_default_allow_list_has_reasons(self):
        self.assertIn("backend/indooro_server/src/test/java/at/htl/testsupport/TestPorts.java", checker.ALLOW_LIST)
        for path, reason in checker.ALLOW_LIST.items():
            self.assertTrue(reason.strip(), path)


class MainTest(unittest.TestCase):
    def run_main(self, *argv):
        out = io.StringIO()
        with redirect_stdout(out):
            code = checker.main(list(argv))
        return code, out.getvalue()

    def test_real_repository_is_clean(self):
        code, out = self.run_main("--root", str(REPO_ROOT))
        self.assertEqual(code, 0, out)

    def test_mvnw_is_executable_and_runs(self):
        """Scenario 'Fresh checkout': the wrapper is executable on disk and `./mvnw -v` starts."""
        mvnw = REPO_ROOT / MVNW
        self.assertTrue(os.access(mvnw, os.X_OK), "mvnw is not executable")
        result = subprocess.run([str(mvnw), "-v"], cwd=mvnw.parent, capture_output=True, text=True, timeout=300)
        output = result.stdout + result.stderr
        if result.returncode != 0 and any(word in output.lower() for word in ("download", "curl", "wget", "resolve")):
            self.skipTest("Maven distribution not cached and not downloadable here")
        self.assertEqual(result.returncode, 0, output)
        self.assertIn("Maven home", output)

    def test_usage_error_returns_2(self):
        code, _ = self.run_main("--root", str(REPO_ROOT / "does-not-exist"))
        self.assertEqual(code, 2)


class MainExitCodeOnDirtyTreeTest(unittest.TestCase):
    """Exit code 1 of main on a synthetic tree (no git work tree, so the mvnw mode check is skipped)."""

    def make_tree(self, properties, java=None):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        root = Path(tmp.name)
        props = root / checker.PROPERTIES
        props.parent.mkdir(parents=True)
        props.write_text(properties, encoding="utf-8")
        tests = root / checker.TEST_SOURCES / "at/htl"
        tests.mkdir(parents=True)
        for name, text in (java or {}).items():
            (tests / name).write_text(text, encoding="utf-8")
        return root

    def run_main(self, root):
        out = io.StringIO()
        with redirect_stdout(out):
            code = checker.main(["--root", str(root)])
        return code, out.getvalue()

    def test_clean_synthetic_tree_exits_0(self):
        root = self.make_tree("%test.quarkus.http.test-port=0\n", {"Ok.java": "class Ok { int p = TestPorts.freePort(); }"})
        code, out = self.run_main(root)
        self.assertEqual(code, 0, out)

    def test_fixed_stub_port_exits_1_and_names_the_file(self):
        root = self.make_tree("%test.quarkus.http.test-port=0\n",
                              {"StubTest.java": "class StubTest { static final int STUB_PORT = 18761; }"})
        code, out = self.run_main(root)
        self.assertEqual(code, 1, out)
        self.assertIn("StubTest.java", out)
        self.assertIn("fixed-port", out)

    def test_removed_test_port_property_exits_1_and_reports_it(self):
        root = self.make_tree("quarkus.http.port=8080\n")
        code, out = self.run_main(root)
        self.assertEqual(code, 1, out)
        self.assertIn("test-port-property", out)
        self.assertIn("%test.quarkus.http.test-port=0", out)

    def test_commented_out_test_port_property_exits_1(self):
        root = self.make_tree("#%test.quarkus.http.test-port=0\n")
        code, _ = self.run_main(root)
        self.assertEqual(code, 1)


if __name__ == "__main__":
    unittest.main()
