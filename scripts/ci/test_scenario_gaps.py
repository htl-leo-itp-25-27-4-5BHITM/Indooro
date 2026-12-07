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


def swift_sources(root, paths):
    """Path -> bytes of the given Swift files, without build output and without symlinks
    (a symlink shares one tracked file on purpose, so it is not a second copy)."""
    return {p: (root / p).read_bytes() for p in paths
            if "/.build/" not in p and not (root / p).is_symlink()}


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
        files = swift_sources(ROOT, tracked("swift/indooro-EinkaeuferFinal/*.swift"))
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

    def test_symlinked_source_is_not_a_copy(self):
        # EP-121: a symlink shares one tracked file on purpose (no second copy to drift).
        with tempfile.TemporaryDirectory() as tmp:
            real = Path(tmp, "UITests/ReadinessWaiter.swift")
            link = Path(tmp, "Packages/Sources/Readiness/ReadinessWaiter.swift")
            for path in (real, link):
                path.parent.mkdir(parents=True)
            real.write_text("struct ReadinessWaiter {}\n")
            link.symlink_to(Path("../../../UITests/ReadinessWaiter.swift"))
            copy = Path(tmp, "Tests/Copy/ReadinessWaiter.swift")
            copy.parent.mkdir(parents=True)
            copy.write_text("struct ReadinessWaiter {}\n")
            paths = [str(p.relative_to(tmp)) for p in (real, link, copy)]
            files = swift_sources(Path(tmp), paths)
        self.assertNotIn("Packages/Sources/Readiness/ReadinessWaiter.swift", files)
        self.assertEqual([["Tests/Copy/ReadinessWaiter.swift", "UITests/ReadinessWaiter.swift"]],
                         duplicate_groups(files))


KIT = "swift/indooro-EinkaeuferFinal/Packages/IndooroKit"
PORTABLE_ALLOWED = {"Foundation", "XCTest", "Testing", "simd", "CoreGraphics", "Dispatch", "FoundationNetworking"}
PORTABLE_CONDITIONAL = {"simd", "CoreGraphics"}  # exist on Apple only; must sit inside `#if canImport(...)`
IMPORT_RE = re.compile(r"^\s*(?:@\w+\s+)*import\s+(?:(?:struct|class|enum|protocol|func|var|let|typealias)\s+)?([A-Za-z_]\w*)")


def portable_target_names(manifest_text):
    """Target names between `let portableTargets` and the Apple-only marker of Package.swift."""
    start = manifest_text.index("let portableTargets")
    end = manifest_text.index("// MARK: Apple-only targets")
    return re.findall(r'name:\s*"([A-Za-z0-9_]+)"', manifest_text[start:end])


def forbidden_imports(source):
    """(line number, module) of imports a Linux build cannot resolve: a module outside the portable allow-list,
    or simd/CoreGraphics outside an `#if canImport(<module>)` block."""
    stack, found = [], []
    for number, line in enumerate(source.splitlines(), 1):
        stripped = line.strip()
        if stripped.startswith("#if"):
            stack.append(stripped)
        elif stripped.startswith("#endif"):
            if stack:
                stack.pop()
        elif stripped.startswith("#else") or stripped.startswith("#elseif"):
            if stack:
                stack[-1] = "#else-branch of " + stack[-1]
        match = IMPORT_RE.match(line)
        if not match:
            continue
        module = match.group(1)
        if module.startswith("Indooro"):
            continue
        guarded = any(f"canImport({module})" in c and not c.startswith("#else-branch") for c in stack)
        if module not in PORTABLE_ALLOWED or (module in PORTABLE_CONDITIONAL and not guarded):
            found.append((number, module))
    return found


class SwiftPortableTargetsHaveNoAppleOnlyImports(unittest.TestCase):
    """EP-01 port-navigation-core-to-linux: Forbidden import reintroduced.

    The Linux job fails on `import CoreGraphics` (or any Apple-only framework) in a portable target because the
    compiler cannot resolve the module. This test makes the same check without a Swift toolchain, so it also runs
    in the cheap scripts/ci job and names the file and line."""

    def portable_files(self):
        manifest = (ROOT / KIT / "Package.swift").read_text(encoding="utf-8")
        names = portable_target_names(manifest)
        files = []
        for name in names:
            for base in ("Sources", "Tests"):
                files += sorted((ROOT / KIT / base / name).rglob("*.swift"))
        return names, files

    def test_manifest_lists_the_portable_targets(self):
        names, _ = self.portable_files()
        for expected in ("IndooroModels", "IndooroNavigation", "IndooroUpsell", "IndooroReplay"):
            self.assertIn(expected, names)
        for apple_only in ("IndooroNetworking", "IndooroPersistence", "IndooroPositioning"):
            self.assertNotIn(apple_only, names)

    def test_no_portable_source_imports_an_apple_only_module(self):
        _, files = self.portable_files()
        self.assertGreater(len(files), 50)
        bad = []
        for path in files:
            for number, module in forbidden_imports(path.read_text(encoding="utf-8")):
                bad.append(f"{path.relative_to(ROOT)}:{number} import {module}")
        self.assertEqual([], bad)

    def test_unguarded_core_graphics_import_is_reported(self):
        self.assertEqual([(2, "CoreGraphics")], forbidden_imports("import Foundation\nimport CoreGraphics\n"))

    def test_other_apple_frameworks_are_reported_even_when_guarded_for_another_module(self):
        source = "#if canImport(simd)\nimport simd\nimport UIKit\n#endif\nimport CoreLocation\n"
        self.assertEqual([(3, "UIKit"), (5, "CoreLocation")], forbidden_imports(source))

    def test_guarded_imports_and_package_modules_pass(self):
        source = ("import Foundation\nimport IndooroModels\n#if canImport(CoreGraphics)\nimport CoreGraphics\n#endif\n"
                  "#if canImport(simd)\nimport simd\n#endif\n@testable import IndooroNavigation\nimport XCTest\n")
        self.assertEqual([], forbidden_imports(source))

    def test_import_in_the_else_branch_of_a_guard_is_reported(self):
        source = "#if canImport(CoreGraphics)\n#else\nimport CoreGraphics\n#endif\n"
        self.assertEqual([(3, "CoreGraphics")], forbidden_imports(source))


STUDY_PATHS = ["openspec/changes/compare-positioning-technologies-study",
               "openspec/changes/archive/*compare-positioning-technologies-study",
               "scripts/docs/check-technology-study.mjs", "scripts/docs/check-technology-study.test.mjs",
               "docs/engineering/research/positioning-technologies-comparison.md"]
DECISION_FILES = {"docs/engineering/ARCHITECTURE-DECISIONS.md", "docs/pilot-readiness/hardware/POSITIONING_DECISION.md"}
CODE_PREFIXES = ("swift/", "backend/", "admin-ui/", "tools/")
INTEGRATION_REF = "refs/remotes/origin/eng/integration"


def decision_touching(changed_files):
    """Paths a study commit must not touch: the two decision documents and the code trees."""
    return sorted(f for f in changed_files if f in DECISION_FILES or f.startswith(CODE_PREFIXES))


def git_lines(*args):
    out = subprocess.run(["git", "-C", str(ROOT), *args], check=True, capture_output=True).stdout
    return [line for line in out.decode("utf-8").splitlines() if line]


class StudyLeavesDecisionDocumentsAlone(unittest.TestCase):
    """EP-63 compare-positioning-technologies-study: Decision documents untouched.

    The scenario lists `git diff --name-only <base>...HEAD` of the change. The base is not known to a later checkout,
    so the same statement is checked per commit: no non-merge commit that touches the study, its checker or its
    OpenSpec change also touches a decision document or a path under swift/, backend/, admin-ui/ or tools/. Needs
    the history (the extra-tests job checks out with fetch-depth 0); a shallow checkout skips instead of passing."""

    def study_commits(self, ref="HEAD"):
        return git_lines("log", "--no-merges", "--format=%H", ref, "--", *STUDY_PATHS)

    def test_no_commit_of_the_study_touches_decision_documents_or_code(self):
        commits = self.study_commits()
        shallow = git_lines("rev-parse", "--is-shallow-repository") == ["true"]
        if shallow and len(commits) < 6:
            self.skipTest("shallow checkout: history of the study is incomplete")
        if len(commits) < 6:
            # main receives eng/integration as squash merges (release PRs #611, #614): the study's own commits are
            # folded into one release commit that also carries code. Their history stays on eng/integration, which a
            # full checkout (fetch-depth 0) fetches, so the same per-commit check runs there. A missing ref fails.
            commits = self.study_commits(INTEGRATION_REF)
        self.assertGreaterEqual(len(commits), 6, "the study's commit history is missing")
        offenders = {}
        for sha in commits:
            touched = decision_touching(git_lines("show", "--name-only", "--format=", sha))
            if touched:
                offenders[sha[:8]] = touched
        self.assertEqual({}, offenders)

    def test_decision_files_exist_so_the_check_is_not_vacuous(self):
        for name in DECISION_FILES:
            self.assertTrue((ROOT / name).is_file(), name)

    def test_the_filter_flags_both_documents_and_every_code_tree(self):
        sample = ["docs/engineering/ARCHITECTURE-DECISIONS.md", "docs/pilot-readiness/hardware/POSITIONING_DECISION.md",
                  "swift/a.swift", "backend/b.java", "admin-ui/c.ts", "tools/d.py"]
        self.assertEqual(sorted(sample), decision_touching(sample))

    def test_the_filter_passes_the_files_a_study_commit_may_touch(self):
        ok = ["docs/engineering/research/positioning-technologies-comparison.md", "docs/engineering/STATUS.md",
              "scripts/docs/check-technology-study.mjs", "openspec/changes/compare-positioning-technologies-study/tasks.md"]
        self.assertEqual([], decision_touching(ok))


BACKEND_TESTS = ROOT / "backend" / "indooro_server" / "src" / "test" / "java"


SPECIFIED_PROPERTY_CLASSES = ("LayoutDocumentValidatorPropertyTest.java", "LayoutReachabilityAnalyzerPropertyTest.java",
                              "PdfImportServicePropertyTest.java")


def property_test_problems(name, text):
    """Reasons a class would not be run by `mvn test -Dtest='*PropertyTest'` or would need a running service."""
    problems = []
    if not name.endswith("PropertyTest.java"):
        problems.append("name does not end in PropertyTest")
    if name in SPECIFIED_PROPERTY_CLASSES and not re.search(r"@(Property|Example)\b", text):
        problems.append("no jqwik @Property or @Example")
    for annotation in ("QuarkusTest", "QuarkusIntegrationTest", "Testcontainers", "TestProfile"):
        if re.search(r"@" + annotation + r"\b", text):
            problems.append("needs a running application or container (@" + annotation + ")")
    return problems


class PropertyClassesRunWithTheNormalTestGoal(unittest.TestCase):
    """EP-68 add-backend-property-tests: Property classes run with the normal test goal.

    `mvn test -Dtest='*PropertyTest'` runs only what surefire selects. This test checks the static preconditions:
    every *PropertyTest class is discoverable by the default surefire patterns, the three specified ones hold jqwik
    properties, none carries a Quarkus or container annotation (so no OpenSearch or PostgreSQL is needed), and the pom adds no surefire
    include or exclude that could hide it. The actual run is a build step, not a unit test."""

    def classes(self):
        return sorted(BACKEND_TESTS.rglob("*PropertyTest.java"))

    def test_at_least_the_three_specified_classes_exist(self):
        names = {p.name for p in self.classes()}
        for expected in SPECIFIED_PROPERTY_CLASSES:
            self.assertIn(expected, names)

    def test_every_class_is_plain_jqwik_without_a_running_service(self):
        problems = {p.name: property_test_problems(p.name, p.read_text(encoding="utf-8")) for p in self.classes()}
        self.assertEqual({}, {k: v for k, v in problems.items() if v})

    def test_surefire_has_no_include_or_exclude_and_no_skip(self):
        root = ET.parse(ROOT / "backend" / "indooro_server" / "pom.xml").getroot()
        for plugin in root.iterfind(".//m:build/m:plugins/m:plugin", POM_NS):
            if plugin.findtext("m:artifactId", namespaces=POM_NS) != "maven-surefire-plugin":
                continue
            self.assertEqual([], plugin.findall("m:configuration/m:includes", POM_NS))
            self.assertEqual([], plugin.findall("m:configuration/m:excludes", POM_NS))
            self.assertIsNone(plugin.find("m:configuration/m:skipTests", POM_NS))

    def test_jqwik_engine_is_on_the_test_classpath(self):
        root = ET.parse(ROOT / "backend" / "indooro_server" / "pom.xml").getroot()
        artifacts = {d.findtext("m:artifactId", namespaces=POM_NS) for d in root.iterfind("m:dependencies/m:dependency", POM_NS)
                     if d.findtext("m:scope", namespaces=POM_NS) == "test"}
        self.assertIn("jqwik", artifacts)

    def test_checker_flags_a_misnamed_quarkus_class_without_properties(self):
        problems = property_test_problems("PdfImportServicePropertyTest.java", "@QuarkusTest\nclass X {}")
        self.assertEqual(2, len(problems), problems)
        self.assertEqual(2, len(property_test_problems("LayoutThing.java", "@QuarkusTest\nclass LayoutThing {}")))


class SwiftCorePropertyTestsKeepManifestAndCountContract(unittest.TestCase):
    """EP-69 add-swift-core-property-and-fuzz-tests: Core-only manifest has no external package, Count guard."""

    PROPERTY_CLASSES = [
        "IndooroPropertyKitTests/PropertyRunnerTests", "IndooroModelsTests/UUIDNormalizerPropertyTests",
        "IndooroNavigationTests/RecordingMetadataPropertyTests", "IndooroNavigationTests/RecordingParserPropertyTests",
        "IndooroModelsTests/LayoutDecodingFuzzTests", "IndooroNavigationTests/SegmentProjectionPropertyTests",
        "IndooroNavigationTests/GraphRoutingPropertyTests", "IndooroNavigationTests/TourOrderPropertyTests",
        "IndooroNavigationTests/KalmanFilterPropertyTests", "IndooroNavigationTests/PoseFusionPropertyTests",
        "IndooroNavigationTests/PropertyRegressionTests",
    ]

    @staticmethod
    def manifest_problems(text):
        problems = []
        if not re.search(r"dependencies:\s*coreOnly\s*\?\s*\[\]\s*:", text):
            problems.append("package dependencies are not empty when coreOnly is active")
        m = re.search(r"let portableTargets: \[Target\] = \[(.*?)\n\]\n", text, re.S)
        if not m:
            return problems + ["portableTargets block not found"]
        block = m.group(1)
        if '.target(\n        name: "IndooroPropertyKit"' not in block:
            problems.append("IndooroPropertyKit is not a portable target")
        if 'name: "IndooroPropertyKitTests"' not in block:
            problems.append("IndooroPropertyKitTests is not a portable test target")
        for external in (".package(", ".product("):
            if external in block:
                problems.append("portable targets use an external package: " + external)
        return problems

    def test_core_only_manifest_lists_property_kit_and_has_no_external_package(self):
        text = (ROOT / KIT / "Package.swift").read_text()
        self.assertEqual([], self.manifest_problems(text))

    def test_manifest_check_flags_an_external_dependency(self):
        text = (ROOT / KIT / "Package.swift").read_text().replace(
            "dependencies: coreOnly ? [] :", "dependencies: coreOnly ? [.package(url: \"x\", from: \"1.0.0\")] :")
        self.assertIn("package dependencies are not empty when coreOnly is active", self.manifest_problems(text))

    def test_property_and_fuzz_classes_add_at_least_24_tests(self):
        total = 0
        for name in self.PROPERTY_CLASSES:
            path = ROOT / KIT / "Tests" / (name + ".swift")
            self.assertTrue(path.exists(), str(path))
            total += len(re.findall(r"^\s*func test\w+\(", path.read_text(), re.M))
        self.assertGreaterEqual(total, 24, "the change must add at least 24 executed tests")


GUIDANCE_SOURCES = ["GuidanceInstructions", "GuidanceText", "GuidanceAnnouncementScheduler", "GuidanceBannerState"]
GUIDED_FILES = ["NavigationSessionCore", "PositioningPipeline", "PoseFusionService", "IndoorGraph", "StabilizedNavigationConfig"]
GUIDED_SYMBOLS = ["NavigationSessionCore", "PositioningPipeline", "PoseFusionService", "IndoorGraph",
                  "StabilizedNavigationConfig", "PoseFusionConfig", "RouteStabilityConfig"]


def guidance_coupling(guidance_texts, guided_texts):
    """Names of guidance sources that mention a position/session symbol, and guided files that mention guidance."""
    problems = []
    for name, text in guidance_texts.items():
        for symbol in GUIDED_SYMBOLS:
            if re.search(r"\b" + symbol + r"\b", text):
                problems.append(f"{name} references {symbol}")
    for name, text in guided_texts.items():
        if re.search(r"\bGuidance\w*", text):
            problems.append(f"{name} references guidance")
    return problems


class GuidanceModelStaysApartFromPositioning(unittest.TestCase):
    """EP-40 add-guidance-instructions-model: Estimator and session code untouched (persistent form: no coupling either way)."""

    def read(self, names):
        base = ROOT / KIT / "Sources/IndooroNavigation"
        return {n: (base / (n + ".swift")).read_text() for n in names}

    def test_guidance_sources_do_not_touch_pipeline_session_estimator_graph_or_config(self):
        guidance = self.read(GUIDANCE_SOURCES)
        guided = self.read(GUIDED_FILES)
        self.assertEqual([], guidance_coupling(guidance, guided))

    def test_coupling_check_flags_both_directions(self):
        problems = guidance_coupling({"GuidanceText": "let s: NavigationSessionCore"},
                                     {"PoseFusionService": "GuidanceRoute.build()"})
        self.assertEqual(["GuidanceText references NavigationSessionCore", "PoseFusionService references guidance"], problems)


if __name__ == "__main__":
    unittest.main()
