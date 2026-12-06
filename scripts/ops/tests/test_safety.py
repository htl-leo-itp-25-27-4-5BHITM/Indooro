"""Sicherheitspruefungen ueber alle Skripte in scripts/ops (ohne Netzwerk)."""

import re
import unittest
from pathlib import Path

OPS_DIR = Path(__file__).resolve().parent.parent
SCRIPTS = sorted(OPS_DIR.glob("*.py"))  # nur die Skripte, nicht tests/
REPO_ROOT = OPS_DIR.parent.parent


class ScriptSafetyTest(unittest.TestCase):

    def test_scripts_exist(self):
        names = {path.name for path in SCRIPTS}
        self.assertTrue({"backup_postgres.py", "export_products.py", "restore_postgres.py",
                         "pilot_smoke.py"} <= names, names)

    def test_no_down_with_volume_flag_in_any_script(self):
        for path in SCRIPTS:
            text = path.read_text(encoding="utf-8")
            with self.subTest(script=path.name):
                self.assertNotIn("down -v", text)
                self.assertNotIn("down\", \"-v\"", text)
                self.assertNotIn("'-v'", text)
                self.assertNotIn('"-v"', text)
                self.assertNotIn("--volumes", text)

    def test_no_shell_true_and_no_bash_only_calls(self):
        for path in SCRIPTS:
            text = path.read_text(encoding="utf-8")
            with self.subTest(script=path.name):
                self.assertNotIn("shell=True", text)
                self.assertNotIn("os.system", text)

    def test_ops_root_has_no_init_file(self):
        # discover muss scripts/ops als Startverzeichnis nutzen, nicht als Paket.
        self.assertFalse((OPS_DIR / "__init__.py").exists())
        self.assertTrue((OPS_DIR / "tests" / "__init__.py").exists())

    def test_compose_files_have_no_version_key(self):
        # Compose v2+ ignoriert "version" und warnt: "the attribute `version` is obsolete".
        files = sorted(
            [p for p in REPO_ROOT.glob("*compose*.y*ml") if p.suffix in (".yml", ".yaml")]
            + [p for p in OPS_DIR.glob("*.y*ml") if p.suffix in (".yml", ".yaml")]
        )
        names = {str(p.relative_to(REPO_ROOT)) for p in files}
        for expected in ("docker-compose.yml", "docker-compose.dev.yml", "scripts/ops/restore-compose.yml"):
            self.assertIn(expected, names, f"{expected} not scanned (guard would pass vacuously)")
        for path in files:
            for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
                with self.subTest(file=str(path.relative_to(REPO_ROOT)), line=number):
                    self.assertIsNone(
                        re.match(r"^version\s*:", line),
                        f"{path.relative_to(REPO_ROOT)}:{number} has an obsolete top-level 'version' key",
                    )


if __name__ == "__main__":
    unittest.main()
