"""Scenario tests for repository configuration rules (standard library only).

Each test names the OpenSpec scenario whose THEN it asserts.
"""
import hashlib
import json
import re
import subprocess
import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
POM_NS = {"m": "http://maven.apache.org/POM/4.0.0"}


def tracked(*patterns):
    out = subprocess.run(["git", "-C", str(ROOT), "ls-files", "-z", *patterns],
                         check=True, capture_output=True).stdout
    return [p for p in out.decode("utf-8").split("\0") if p]


def duplicate_groups(files):
    """Groups of byte-identical non-empty files; files maps path to bytes."""
    by_hash = {}
    for path, data in files.items():
        if data.strip():
            by_hash.setdefault(hashlib.sha256(data).hexdigest(), []).append(path)
    return sorted(sorted(g) for g in by_hash.values() if len(g) > 1)


def locked_version(lock_path, package):
    lock = json.loads(lock_path.read_text(encoding="utf-8"))
    return lock["packages"]["node_modules/" + package]["version"]


class VitestCoveragePackageMatchesVitest(unittest.TestCase):
    """EP-28 extend-ci-test-coverage: Vitest coverage package matches vitest."""

    PROJECTS = ["pilot-showcase", "tools/beacon-lab"]

    def test_installed_versions_equal_in_each_project(self):
        for project in self.PROJECTS:
            with self.subTest(project=project):
                lock = ROOT / project / "package-lock.json"
                vitest = locked_version(lock, "vitest")
                coverage = locked_version(lock, "@vitest/coverage-v8")
                self.assertEqual(vitest, coverage)

    def test_both_projects_show_the_same_version(self):
        versions = {locked_version(ROOT / p / "package-lock.json", "vitest") for p in self.PROJECTS}
        versions |= {locked_version(ROOT / p / "package-lock.json", "@vitest/coverage-v8")
                     for p in self.PROJECTS}
        self.assertEqual(1, len(versions), versions)

    def test_coverage_package_is_a_dev_dependency_pinned_exactly(self):
        for project in self.PROJECTS:
            with self.subTest(project=project):
                pkg = json.loads((ROOT / project / "package.json").read_text(encoding="utf-8"))
                self.assertNotIn("@vitest/coverage-v8", pkg.get("dependencies", {}))
                self.assertRegex(pkg["devDependencies"]["@vitest/coverage-v8"], r"^\d+\.\d+\.\d+$")


class LedgerHeaderDocumentsProcedure(unittest.TestCase):
    """EP-97 accept-readiness-enum-additions-in-contract-ledger: Header documents the procedure."""

    LEDGER = ROOT / "api" / "openapi" / "oasdiff-accepted-breaking.txt"

    def header(self):
        lines = []
        for line in self.LEDGER.read_text(encoding="utf-8").splitlines():
            if not line.startswith("#"):
                break
            lines.append(line)
        return "\n".join(lines)

    def test_header_names_suggest_command(self):
        self.assertIn("npm run contract:breaking:suggest", self.header())

    def test_header_requires_new_marker_per_acceptance(self):
        header = re.sub(r"\s*\n#\s*", " ", self.header())
        self.assertRegex(header, r"NEW marker per acceptance")

    def test_suggest_script_exists_in_package_json(self):
        pkg = json.loads((ROOT / "package.json").read_text(encoding="utf-8"))
        self.assertIn("contract:breaking:suggest", pkg["scripts"])


class BackendTestPhaseSkipsIntegrationTests(unittest.TestCase):
    """EP-86 add-backend-integration-tests-with-postgres-in-ci: Test phase does not run integration tests."""

    def plugins(self):
        tree = ET.parse(ROOT / "backend" / "indooro_server" / "pom.xml")
        found = {}
        for plugin in tree.getroot().iterfind(".//m:build/m:plugins/m:plugin", POM_NS):
            found[plugin.findtext("m:artifactId", namespaces=POM_NS)] = plugin
        return found

    @staticmethod
    def patterns(plugin, tag):
        return [e.text.strip() for e in plugin.iterfind(f"m:configuration/m:{tag}/m:{tag[:-1]}", POM_NS)]

    def test_surefire_has_no_include_that_matches_it_classes(self):
        surefire = self.plugins()["maven-surefire-plugin"]
        # Surefire defaults (Test*, *Test, *Tests, *TestCase) never match *IT.java.
        for pattern in self.patterns(surefire, "includes"):
            self.assertNotRegex(pattern.replace("**/", ""), r"IT(\.java)?$", pattern)
        self.assertEqual([], [e for e in surefire.iterfind("m:executions", POM_NS)])

    def test_failsafe_owns_it_classes_in_the_verify_phase(self):
        failsafe = self.plugins()["maven-failsafe-plugin"]
        self.assertEqual(["**/*IT.java"], self.patterns(failsafe, "includes"))
        goals = {g.text for g in failsafe.iterfind("m:executions/m:execution/m:goals/m:goal", POM_NS)}
        self.assertEqual({"integration-test", "verify"}, goals)

    def test_full_run_it_is_excluded_from_failsafe(self):
        failsafe = self.plugins()["maven-failsafe-plugin"]
        self.assertIn("**/StoreOnboardingFullRunIT.java", self.patterns(failsafe, "excludes"))


class JqwikIsTestScopedAndPinned(unittest.TestCase):
    """EP-68 add-backend-property-tests: Library is test scoped and pinned."""

    def test_dependency_scope_and_version(self):
        root = ET.parse(ROOT / "backend" / "indooro_server" / "pom.xml").getroot()
        deps = [d for d in root.iterfind("m:dependencies/m:dependency", POM_NS)
                if d.findtext("m:groupId", namespaces=POM_NS) == "net.jqwik"]
        self.assertEqual(1, len(deps))
        dep = deps[0]
        self.assertEqual("test", dep.findtext("m:scope", namespaces=POM_NS))
        version = dep.findtext("m:version", namespaces=POM_NS)
        self.assertEqual("${jqwik.version}", version)
        value = root.findtext("m:properties/m:jqwik.version", namespaces=POM_NS)
        self.assertRegex(value, r"^\d+\.\d+\.\d+$")
        self.assertNotIn("LATEST", value.upper())

    def test_database_file_stays_out_of_the_repository(self):
        props = (ROOT / "backend" / "indooro_server" / "src" / "test" / "resources"
                 / "junit-platform.properties").read_text(encoding="utf-8")
        match = re.search(r"^jqwik\.database\s*=\s*(\S+)", props, re.M)
        self.assertIsNotNone(match)
        path = "backend/indooro_server/" + match.group(1)
        result = subprocess.run(["git", "-C", str(ROOT), "check-ignore", "-q", path])
        self.assertEqual(0, result.returncode, path + " is not ignored by git")
        self.assertEqual([], tracked("*.jqwik-database", "*jqwik-database*"))


class SwiftDuplicateScan(unittest.TestCase):
    """EP-01 port-navigation-core-to-linux: Duplicate scan."""

    def test_no_identical_swift_files_across_test_trees(self):
        files = {p: (ROOT / p).read_bytes()
                 for p in tracked("swift/indooro-EinkaeuferFinal/*.swift") if "/.build/" not in p}
        self.assertTrue(files)
        self.assertEqual([], duplicate_groups(files))

    def test_scan_reports_identical_helper_files(self):
        with tempfile.TemporaryDirectory() as tmp:
            a = Path(tmp, "Tests/A/Helper.swift")
            b = Path(tmp, "Packages/Tests/B/Helper.swift")
            for path in (a, b):
                path.parent.mkdir(parents=True)
                path.write_text("func helper() {}\n")
            Path(tmp, "Tests/A/Other.swift").write_text("func other() {}\n")
            files = {str(p.relative_to(tmp)): p.read_bytes() for p in Path(tmp).rglob("*.swift")}
        self.assertEqual([["Packages/Tests/B/Helper.swift", "Tests/A/Helper.swift"]],
                         duplicate_groups(files))


if __name__ == "__main__":
    unittest.main()
