"""EP-95: beide Discovery-Formen finden gleich viele Tests; Compose meldet kein "is obsolete"."""

import shutil
import subprocess
import sys
import unittest
from pathlib import Path

OPS_DIR = Path(__file__).resolve().parent.parent
REPO_ROOT = OPS_DIR.parent.parent

_COUNT = (
    "import sys, unittest;"
    "suite = unittest.TestLoader().discover(*sys.argv[1:]);"
    "print(suite.countTestCases())"
)


def _count(*discover_args):
    """Zaehlt die Tests einer Discovery-Form in einem eigenen Interpreter, ohne sie auszufuehren."""
    result = subprocess.run(
        [sys.executable, "-I", "-c", _COUNT, *discover_args],
        cwd=REPO_ROOT, capture_output=True, text=True, timeout=120, check=False,
    )
    if result.returncode != 0:
        raise AssertionError(f"discovery {discover_args} failed: {result.stderr}")
    return int(result.stdout.strip().splitlines()[-1])


class DiscoveryFormsTest(unittest.TestCase):

    def test_both_discovery_forms_report_the_same_test_count(self):
        # Spiegelt die zwei CI-Schritte: "discover scripts/ops" und "discover -s scripts/ops/tests -p 'test_*.py'".
        from_ops_dir = _count("scripts/ops")
        from_tests_dir = _count("scripts/ops/tests", "test_*.py")
        self.assertGreater(from_ops_dir, 0)
        self.assertEqual(from_ops_dir, from_tests_dir)


class ComposeObsoleteWarningTest(unittest.TestCase):

    @unittest.skipUnless(shutil.which("docker"), "docker not installed")
    def test_compose_config_prints_no_obsolete_warning(self):
        probe = subprocess.run(["docker", "compose", "version"], capture_output=True, text=True, check=False)
        if probe.returncode != 0:
            self.skipTest("Docker Compose v2 not installed")
        result = subprocess.run(
            ["docker", "compose", "-f", "docker-compose.yml", "config", "--no-interpolate", "-q"],
            cwd=REPO_ROOT, capture_output=True, text=True, timeout=120, check=False,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertNotIn("is obsolete", result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main()
