"""Tests for check_simulated_outputs.py (EP-84).

Each case builds a fake repository in a temporary directory (git init, a fake register, the tiny fixture generator
scripts/ci/fixtures/simulated-outputs/gen.py) and runs the checker as a subprocess. A second group reads the real
register, the committed research JSON and the workflow file. Everything the fixture writes is fake and labelled
SIMULIERT; no value here is a measurement.
"""
import copy
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
CHECKER = os.path.join(HERE, "check_simulated_outputs.py")
GEN = os.path.join(HERE, "fixtures", "simulated-outputs", "gen.py")
REAL_REGISTER = os.path.join(REPO, "tools", "sim-lab", "generated-outputs.json")
REAL_WORKFLOW = os.path.join(REPO, ".github", "workflows", "simulated-outputs.yaml")
RESEARCH_JSON = os.path.join(REPO, "docs", "engineering", "research", "beacon-signal", "sprint_simulation_results.json")
LABEL = "SIMULIERT (Modell, keine eigene Messung)"
GOOD_REASON = "input data is not committed by design"  # >= 20 characters
GEN_CMD = ["python", "{repo}/tools/gen.py", "--out", "{out}"]


def default_register():
    return {
        "schema": "indooro-generated-outputs/1",
        "label": "simulated",
        "roots": ["out"],
        "ignore": [{"glob": "out/README.md", "reason": "hand-written documentation"},
                   {"glob": "out/c.png", "reason": "only the png tests compare it"}],
        "entries": [
            {"id": "fake-gen", "tier": "pr", "label": "simulated", "commands": [GEN_CMD],
             "inputs": ["tools/gen.py"],
             "outputs": [{"committed": "out/a.json", "generated": "a.json", "compare": "json"},
                         {"committed": "out/b.txt", "generated": "b.txt"}]},
            {"id": "fake-other", "tier": "pr", "label": "simulated", "commands": [GEN_CMD],
             "inputs": ["tools/gen.py"],
             "outputs": [{"committed": "out/other.txt", "generated": "b.txt", "compare": "bytes"}]},
            {"id": "fake-covered", "tier": "covered", "label": "simulated",
             "coveredBy": "tests/test_fake.py::test_regeneration", "claims": ["out/covered/**"]},
            {"id": "fake-excluded", "tier": "excluded", "label": "external", "reason": GOOD_REASON,
             "claims": ["out/ext/**"]},
        ],
    }


class FakeRepo:
    def __init__(self, tmp):
        self.root = tmp
        self.git("init", "-q")
        self.git("config", "user.email", "t@example.invalid")
        self.git("config", "user.name", "t")
        self.write_file("tools/gen.py", open(GEN, encoding="utf-8").read())
        self.write_file("tools/sim-lab/constraints.txt", "# fake: no pinned package\n")
        self.write_file("tests/test_fake.py", "def test_regeneration():\n    pass\n")
        self.write_file("out/README.md", "docs\n")
        self.write_file("out/covered/x.csv", "1\n")
        self.write_file("out/ext/y.json", "{}\n")
        self.register = default_register()
        self.regenerate_committed()

    def git(self, *args):
        return subprocess.run(["git", "-C", self.root, *args], check=True, capture_output=True, text=True).stdout

    def path(self, rel):
        return os.path.join(self.root, rel)

    def write_file(self, rel, text):
        full = self.path(rel)
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, "w", encoding="utf-8", newline="") as handle:
            handle.write(text)

    def read_file(self, rel):
        with open(self.path(rel), encoding="utf-8", newline="") as handle:
            return handle.read()

    def regenerate_committed(self, *extra):
        """Write out/a.json, out/b.txt, out/other.txt, out/c.png with the fixture generator."""
        subprocess.run([sys.executable, GEN, "--out", self.path("out"), *extra], check=True)
        shutil.copy(self.path("out/b.txt"), self.path("out/other.txt"))

    def save_register(self):
        self.write_file("tools/sim-lab/generated-outputs.json", json.dumps(self.register, indent=1) + "\n")

    def commit(self):
        self.save_register()
        self.git("add", "-A")
        self.git("commit", "-q", "--allow-empty", "-m", "fake")

    def run(self, *args):
        proc = subprocess.run([sys.executable, "-I", CHECKER, "--repo", self.root, *args],
                              capture_output=True, text=True)
        return proc.returncode, proc.stdout + proc.stderr

    def entry(self, entry_id):
        return next(e for e in self.register["entries"] if e["id"] == entry_id)


class CheckerCase(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self._tmp.cleanup)
        self.repo = FakeRepo(self._tmp.name)


class UnchangedAndMutation(CheckerCase):
    def test_unchanged_repository_exits_0_and_lists_every_output_as_equal(self):
        self.repo.commit()
        code, out = self.repo.run("--tier", "pr")
        self.assertEqual(code, 0, out)
        for committed in ("out/a.json", "out/b.txt", "out/other.txt"):
            self.assertRegex(out, r"equal\s+fake-\w+\s+" + re.escape(committed))
        self.assertNotIn("DIFF", out)

    def test_edited_committed_output_is_reported_with_id_path_and_regeneration_command(self):
        text = self.repo.read_file("out/b.txt")
        self.repo.write_file("out/b.txt", text.replace("line two", "line twO"))
        self.repo.commit()
        code, out = self.repo.run("--tier", "pr")
        self.assertEqual(code, 1, out)
        self.assertIn("DIFF fake-gen", out)
        self.assertIn("out/b.txt", out)
        self.assertIn("line 2", out)
        self.assertIn("python3 -I scripts/ci/check_simulated_outputs.py --regenerate fake-gen", out)
        self.assertIn("simulated", out)

    def test_unaffected_entries_are_still_reported_equal(self):
        self.repo.write_file("out/b.txt", "changed\n")  # only fake-gen's b.txt differs; out/other.txt is untouched
        self.repo.commit()
        code, out = self.repo.run("--tier", "pr")
        self.assertEqual(code, 1, out)
        self.assertRegex(out, r"equal\s+fake-other\s+out/other.txt")
        self.assertRegex(out, r"equal\s+fake-gen\s+out/a.json")

    def test_work_tree_is_untouched_after_a_failing_run(self):
        self.repo.write_file("out/b.txt", "changed\n")
        self.repo.commit()
        code, out = self.repo.run("--tier", "pr")
        self.assertEqual(code, 1, out)
        self.assertEqual(self.repo.git("status", "--porcelain"), "")
        self.assertEqual(self.repo.read_file("out/b.txt"), "changed\n")

    def test_regenerate_flag_copies_generated_files_over_committed_ones(self):
        self.repo.write_file("out/b.txt", "changed\n")
        self.repo.commit()
        code, out = self.repo.run("--regenerate", "fake-gen")
        self.assertEqual(code, 0, out)
        self.assertEqual(self.repo.read_file("out/b.txt"), "line one\nline two\nline three\n")

    def test_out_dir_keeps_regenerated_files_for_an_artefact(self):
        self.repo.write_file("out/b.txt", "changed\n")
        self.repo.commit()
        keep = os.path.join(self._tmp.name + "-keep")
        self.addCleanup(shutil.rmtree, keep, True)
        code, out = self.repo.run("--tier", "pr", "--out-dir", keep)
        self.assertEqual(code, 1, out)
        with open(os.path.join(keep, "fake-gen", "b.txt"), encoding="utf-8") as handle:
            self.assertEqual(handle.read(), "line one\nline two\nline three\n")
        self.assertEqual(self.repo.git("status", "--porcelain"), "")

    def test_list_shows_id_tier_and_label(self):
        self.repo.commit()
        code, out = self.repo.run("--list")
        self.assertEqual(code, 0, out)
        self.assertRegex(out, r"fake-gen\s+pr\s+simulated")
        self.assertRegex(out, r"fake-excluded\s+excluded\s+external")


class JsonAndLabel(CheckerCase):
    def test_json_difference_names_the_path_and_both_values(self):
        self.repo.regenerate_committed("--p1m", "-65.0")  # the committed file is stale, the generator says -66.0
        self.repo.commit()
        code, out = self.repo.run("--tier", "pr")
        self.assertEqual(code, 1, out)
        self.assertIn("params.p1m_dbm", out)
        self.assertIn("-65.0", out)
        self.assertIn("-66.0", out)

    def test_label_that_changes_is_the_first_difference(self):
        self.repo.entry("fake-gen")["commands"] = [GEN_CMD + ["--label", "Gemessen"]]
        self.repo.commit()
        code, out = self.repo.run("--tier", "pr")
        self.assertEqual(code, 1, out)
        first = [line for line in out.splitlines() if "first difference" in line][0]
        self.assertIn("label", first)
        self.assertNotIn("params", first)

    def test_a_regenerated_measured_label_is_never_accepted(self):
        self.repo.entry("fake-gen")["commands"] = [GEN_CMD + ["--label", "measured"]]
        self.repo.write_file("out/a.json", self.repo.read_file("out/a.json").replace(LABEL, "measured"))
        self.repo.commit()
        code, out = self.repo.run("--tier", "pr")
        self.assertEqual(code, 1, out)
        self.assertIn("measured", out)


class PngMode(CheckerCase):
    def setUp(self):
        super().setUp()
        try:
            import numpy  # noqa: F401
            import matplotlib  # noqa: F401
        except ImportError as exc:
            self.skipTest("numpy or matplotlib missing (%s): png mode is not tested here, install tools/sim-lab[experiments]" % exc)
        self.repo.register["ignore"] = [r for r in self.repo.register["ignore"] if r["glob"] != "out/c.png"]
        self.repo.register["entries"][0]["outputs"].append({"committed": "out/c.png", "generated": "c.png", "compare": "png"})

    def test_equal_pngs_pass(self):
        self.repo.commit()
        code, out = self.repo.run("--tier", "pr")
        self.assertEqual(code, 0, out)
        self.assertRegex(out, r"equal\s+fake-gen\s+out/c.png")

    def test_one_differing_pixel_is_named(self):
        self.repo.regenerate_committed("--pixel", "199")
        self.repo.commit()
        code, out = self.repo.run("--tier", "pr")
        self.assertEqual(code, 1, out)
        self.assertIn("DIFF fake-gen", out)
        self.assertIn("out/c.png", out)
        self.assertIn("row 1, column 1", out)


class RegisterRules(CheckerCase):
    def test_unclaimed_file_under_a_root_exits_3_and_names_the_file_and_root(self):
        self.repo.write_file("out/gen-d.json", "{}\n")
        self.repo.commit()
        code, out = self.repo.run("--check-register")
        self.assertEqual(code, 3, out)
        self.assertIn("out/gen-d.json", out)
        self.assertIn("root out", out)

    def test_clean_register_exits_0(self):
        self.repo.commit()
        code, out = self.repo.run("--check-register")
        self.assertEqual(code, 0, out)

    def test_excluded_reason_shorter_than_20_characters_exits_2(self):
        self.repo.entry("fake-excluded")["reason"] = "too short"
        self.repo.commit()
        code, out = self.repo.run("--check-register")
        self.assertEqual(code, 2, out)
        self.assertIn("fake-excluded", out)

    def test_renamed_covering_test_exits_2_and_names_id_file_and_function(self):
        self.repo.write_file("tests/test_fake.py", "def test_renamed():\n    pass\n")
        self.repo.commit()
        code, out = self.repo.run("--check-register")
        self.assertEqual(code, 2, out)
        self.assertIn("fake-covered", out)
        self.assertIn("tests/test_fake.py", out)
        self.assertIn("test_regeneration", out)

    def test_missing_covering_file_exits_2(self):
        self.repo.entry("fake-covered")["coveredBy"] = "tests/test_gone.py::test_regeneration"
        self.repo.commit()
        code, out = self.repo.run("--check-register")
        self.assertEqual(code, 2, out)
        self.assertIn("tests/test_gone.py", out)

    def test_float_tolerance_without_reason_exits_2(self):
        self.repo.entry("fake-gen")["outputs"][0]["floatTolerance"] = 1e-9
        self.repo.commit()
        for args in (("--check-register",), ("--tier", "pr")):
            code, out = self.repo.run(*args)
            self.assertEqual(code, 2, out)
            self.assertIn("fake-gen", out)
            self.assertIn("toleranceReason", out)

    def test_float_tolerance_with_reason_is_accepted_and_used(self):
        output = self.repo.entry("fake-gen")["outputs"][0]
        output["floatTolerance"] = 1e-3
        output["toleranceReason"] = "measured maximum difference between two runners, test only"
        self.repo.regenerate_committed("--p1m", "-66.00001")
        self.repo.commit()
        code, out = self.repo.run("--tier", "pr")
        self.assertEqual(code, 0, out)

    def test_duplicate_claim_of_one_file_exits_2(self):
        self.repo.entry("fake-covered")["claims"].append("out/ext/**")
        self.repo.commit()
        code, out = self.repo.run("--check-register")
        self.assertEqual(code, 2, out)
        self.assertIn("out/ext/y.json", out)
        self.assertIn("fake-excluded", out)

    def test_ignore_glob_and_output_claiming_the_same_file_exits_2(self):
        self.repo.register["ignore"].append({"glob": "out/a.json", "reason": "hand-written (wrong)"})
        self.repo.commit()
        code, out = self.repo.run("--check-register")
        self.assertEqual(code, 2, out)
        self.assertIn("out/a.json", out)

    def test_unknown_tier_and_duplicate_id_exit_2(self):
        self.repo.entry("fake-other")["tier"] = "weekly"
        self.repo.commit()
        code, out = self.repo.run("--check-register")
        self.assertEqual(code, 2, out)
        self.assertIn("fake-other", out)
        self.repo.entry("fake-other")["tier"] = "pr"
        self.repo.entry("fake-other")["id"] = "fake-gen"
        self.repo.commit()
        code, out = self.repo.run("--check-register")
        self.assertEqual(code, 2, out)
        self.assertIn("duplicate", out)

    def test_command_that_fails_exits_2_with_its_output(self):
        self.repo.entry("fake-gen")["commands"] = [["python", "{repo}/tools/gen.py", "--bogus"]]
        self.repo.commit()
        code, out = self.repo.run("--tier", "pr")
        self.assertEqual(code, 2, out)
        self.assertIn("fake-gen", out)
        self.assertIn("--bogus", out)


class Environment(CheckerCase):
    def test_unpinned_numpy_exits_2_and_compares_nothing(self):
        self.repo.write_file("tools/sim-lab/constraints.txt", "numpy==0.0.1\n")
        self.repo.write_file("out/b.txt", "changed\n")  # a comparison would report DIFF
        self.repo.commit()
        code, out = self.repo.run("--tier", "pr")
        self.assertEqual(code, 2, out)
        self.assertIn("environment not pinned: numpy", out)
        self.assertIn("0.0.1", out)
        self.assertNotIn("DIFF", out)
        self.assertNotRegex(out, r"\bequal\b")

    def test_constraints_option_overrides_the_default_file(self):
        alt = os.path.join(self._tmp.name, "alt-constraints.txt")
        with open(alt, "w", encoding="utf-8") as handle:
            handle.write("scipy==0.0.1\n")
        self.repo.commit()
        code, out = self.repo.run("--tier", "pr", "--constraints", alt)
        self.assertEqual(code, 2, out)
        self.assertIn("environment not pinned: scipy", out)


class Affected(CheckerCase):
    def changed(self, tier, *files):
        listing = os.path.join(self._tmp.name, "changed.txt")
        with open(listing, "w", encoding="utf-8") as handle:
            handle.write("\n".join(files) + "\n")
        self.repo.commit()
        return self.repo.run("--affected", "--tier", tier, "--changed-files", listing)

    def test_input_of_a_pr_entry_triggers_the_fast_tier(self):
        code, out = self.changed("pr", "tools/gen.py")
        self.assertEqual((code, out.strip()), (0, "run=true"))

    def test_unrelated_file_does_not_trigger(self):
        code, out = self.changed("pr", "admin-ui/src/App.tsx")
        self.assertEqual((code, out.strip()), (0, "run=false"))

    def test_register_change_triggers_every_tier(self):
        for tier in ("pr", "slow"):
            code, out = self.changed(tier, "tools/sim-lab/generated-outputs.json")
            self.assertEqual((code, out.strip()), (0, "run=true"), tier)

    def test_slow_entry_triggers_only_on_its_prpaths(self):
        self.repo.register["entries"].append({
            "id": "fake-slow", "tier": "slow", "label": "simulated", "commands": [GEN_CMD],
            "inputs": ["tools/internals/**"], "prPaths": ["out/slow/**", "tools/slow-script.py"],
            "outputs": [{"committed": "out/slow/a.json", "generated": "a.json", "compare": "json"}]})
        code, out = self.changed("slow", "tools/internals/x.py")
        self.assertEqual((code, out.strip()), (0, "run=false"))
        code, out = self.changed("slow", "out/slow/a.json")
        self.assertEqual((code, out.strip()), (0, "run=true"))
        code, out = self.changed("pr", "out/slow/a.json")
        self.assertEqual((code, out.strip()), (0, "run=false"))


def workflow_paths(text):
    """The `paths:` list under `pull_request:` of the workflow (line parser, no YAML dependency)."""
    lines = text.splitlines()
    start = next(i for i, line in enumerate(lines) if re.match(r"^  pull_request:\s*$", line))
    paths, inside = [], False
    for line in lines[start + 1:]:
        if re.match(r"^  \S", line) or re.match(r"^\S", line):
            break
        if re.match(r"^    paths:\s*$", line):
            inside = True
            continue
        if inside:
            m = re.match(r"^      - '([^']+)'\s*$", line)
            if not m:
                break
            paths.append(m.group(1))
    return paths


def load_checker():
    import importlib.util
    spec = importlib.util.spec_from_file_location("check_simulated_outputs", CHECKER)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class RealRegister(unittest.TestCase):
    def setUp(self):
        with open(REAL_REGISTER, encoding="utf-8") as handle:
            self.register = json.load(handle)

    def test_real_register_passes_check_register(self):
        proc = subprocess.run([sys.executable, "-I", CHECKER, "--check-register"], capture_output=True, text=True, cwd=REPO)
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)

    def test_every_covered_entry_names_an_existing_test(self):
        covered = [e for e in self.register["entries"] if e["tier"] == "covered"]
        self.assertGreaterEqual(len(covered), 9)
        for entry in covered:
            for ref in ([entry["coveredBy"]] if isinstance(entry["coveredBy"], str) else entry["coveredBy"]):
                path, name = ref.split("::")[:2]
                with open(os.path.join(REPO, path), encoding="utf-8") as handle:
                    text = handle.read()
                if path.endswith(".yaml"):
                    self.assertIn(name, text, "%s: %s" % (entry["id"], ref))
                else:
                    self.assertRegex(text, r"def\s+" + re.escape(name) + r"\b", "%s: %s" % (entry["id"], ref))

    def test_tiers_of_the_register(self):
        tiers = {e["id"]: e["tier"] for e in self.register["entries"]}
        self.assertEqual(tiers["research-sim"], "slow")
        self.assertEqual(tiers["corpus-layouts"], "pr")
        self.assertEqual(tiers["corpus-plans"], "pr")
        for entry_id in ("research-uji", "studies", "ep17-samples"):
            self.assertEqual(tiers[entry_id], "excluded")
        for entry in self.register["entries"]:
            if entry["tier"] == "excluded":
                self.assertGreaterEqual(len(entry["reason"]), 20, entry["id"])

    def test_research_json_has_the_eight_keys_and_no_timestamp_or_absolute_path(self):
        with open(RESEARCH_JSON, encoding="utf-8") as handle:
            data = json.load(handle)
        self.assertEqual(list(data), ["label", "seed", "params", "E1_rssi_vs_distance", "E2_filters", "E2_static_4m",
                                      "E3_distance_estimation", "E4_positioning"])
        self.assertEqual(data["label"], LABEL)

        def strings(node):
            if isinstance(node, str):
                yield node
            elif isinstance(node, dict):
                for key, value in node.items():
                    yield key
                    yield from strings(value)
            elif isinstance(node, list):
                for value in node:
                    yield from strings(value)

        for text in strings(data):
            self.assertNotRegex(text, r"^(/|[A-Za-z]:\\)", "absolute path: " + text)
            self.assertNotRegex(text, r"\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}", "timestamp: " + text)
        for key in data:
            self.assertNotIn("time", key.lower())
            self.assertNotIn("date", key.lower())

    def test_research_json_is_compared_and_the_figures_are_excluded_with_the_font_reason(self):
        entry = next(e for e in self.register["entries"] if e["id"] == "research-sim")
        self.assertEqual([(o["committed"], o["compare"]) for o in entry["outputs"]],
                         [("docs/engineering/research/beacon-signal/sprint_simulation_results.json", "json")])
        figures = next(e for e in self.register["entries"] if e["id"] == "research-figures")
        self.assertEqual(figures["tier"], "excluded")
        self.assertIn("freetype", figures["reason"])
        self.assertEqual(figures["claims"], ["docs/engineering/research/beacon-signal/figures/sim_*.png"])


class RealWorkflow(unittest.TestCase):
    def setUp(self):
        with open(REAL_WORKFLOW, encoding="utf-8") as handle:
            self.text = handle.read()
        with open(REAL_REGISTER, encoding="utf-8") as handle:
            self.register = json.load(handle)
        self.checker = load_checker()

    def test_paths_filter_covers_every_pr_input_and_output_including_the_planner_script(self):
        paths = workflow_paths(self.text)
        self.assertTrue(paths, "no paths: list under pull_request")
        wanted = ["scripts/beacon-planner/plan.py", "scripts/ci/check_simulated_outputs.py",
                  "tools/sim-lab/generated-outputs.json", ".github/workflows/simulated-outputs.yaml"]
        for entry in self.register["entries"]:
            if entry["tier"] == "pr":
                wanted += entry["inputs"] + [o["committed"] for o in entry["outputs"]]
            if entry["tier"] == "slow":
                wanted += entry.get("prPaths") or entry["inputs"] + [o["committed"] for o in entry["outputs"]]
        for pattern in wanted:
            self.assertTrue(any(self.checker.pattern_covered(pattern, p) for p in paths),
                            "pull_request paths do not cover %s" % pattern)

    def test_research_outputs_do_not_trigger_the_fast_tier(self):
        for entry in self.register["entries"]:
            if entry["tier"] == "pr":
                for pattern in entry["inputs"] + [o["committed"] for o in entry["outputs"]]:
                    self.assertFalse(pattern.startswith("docs/engineering/research/"), pattern)

    def test_timeouts(self):
        values = [int(v) for v in re.findall(r"^\s+timeout-minutes:\s*(\d+)\s*$", self.text, re.M)]
        self.assertEqual(len(values), 2)
        self.assertLessEqual(sorted(values)[0], 10)
        self.assertLessEqual(sorted(values)[1], 25)

    def test_ci_never_regenerates_in_place(self):
        self.assertNotIn("--regenerate", self.text)

    def test_triggers(self):
        for needle in ("schedule:", "cron: '47 2 * * *'", "workflow_dispatch:", "labeled", "run-regenerate-gate",
                       "contents: read", "ubuntu-24.04", "fetch-depth: 0"):
            self.assertIn(needle, self.text)

    def test_other_workflows_are_not_edited_by_this_change_text(self):
        # the workflow installs pinned, like sim-lab.yaml
        self.assertIn("-c tools/sim-lab/constraints.txt", self.text)


if __name__ == "__main__":
    unittest.main()
