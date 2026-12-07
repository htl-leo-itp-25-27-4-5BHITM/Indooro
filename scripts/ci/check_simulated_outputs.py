#!/usr/bin/env python3
"""Regenerate simulated outputs and compare them with the committed files (EP-84, standard library only).

The register tools/sim-lab/generated-outputs.json lists every generator that writes committed files. Tiers:
  pr        regenerated and compared on pull requests (fast)
  slow      regenerated and compared nightly and on research changes (about 11 minutes)
  covered   an existing test (or workflow step) regenerates and compares; the checker only verifies that it exists
  excluded  cannot be regenerated in CI; the entry carries a reason of at least 20 characters

Usage (repository root):
  check_simulated_outputs.py --tier pr|slow|all   regenerate into a temporary directory and compare
  check_simulated_outputs.py --check-register     validate the register, the covering tests and completeness
  check_simulated_outputs.py --list               print the register
  check_simulated_outputs.py --affected --tier T --base REF | --changed-files FILE   print run=true|false
  check_simulated_outputs.py --regenerate ID      human use only: copy generated files over the committed ones

Exit codes: 0 equal, 1 at least one difference, 2 unusable (bad register, command failed, environment not pinned,
covering test missing), 3 a committed file under a root that no entry claims.
Everything compared here is simulated or external; the checker never writes into the work tree except with
--regenerate, which the CI workflow does not use.
"""
import argparse
import json
import math
import os
import re
import shutil
import subprocess
import sys
import tempfile

SCHEMA = "indooro-generated-outputs/1"
TIERS = ("pr", "slow", "covered", "excluded")
COMPARE_MODES = ("bytes", "json", "png")
LABELS = ("simulated", "external")
PINNED_PACKAGES = ("numpy", "scipy", "matplotlib", "pandas")
MIN_REASON = 20
DEFAULT_REGISTER = "tools/sim-lab/generated-outputs.json"
DEFAULT_CONSTRAINTS = "tools/sim-lab/constraints.txt"
SELF_PATHS = ("scripts/ci/check_simulated_outputs.py", DEFAULT_REGISTER, ".github/workflows/simulated-outputs.yaml")
REGENERATE = "python3 -I scripts/ci/check_simulated_outputs.py --regenerate %s"


class Unusable(Exception):
    """Exit code 2."""


# ---------------------------------------------------------------- globs

def glob_regex(pattern):
    """`**` matches anything including `/`, `*` and `?` stay inside one path segment."""
    out, i = [], 0
    while i < len(pattern):
        c = pattern[i]
        if pattern.startswith("**/", i):
            out.append("(?:.*/)?")
            i += 3
        elif pattern.startswith("**", i):
            out.append(".*")
            i += 2
        elif c == "*":
            out.append("[^/]*")
            i += 1
        elif c == "?":
            out.append("[^/]")
            i += 1
        else:
            out.append(re.escape(c))
            i += 1
    return re.compile("^" + "".join(out) + "$")


def glob_match(pattern, path):
    return glob_regex(pattern).match(path) is not None


def pattern_covered(pattern, filter_pattern):
    """True when every file matched by `pattern` is matched by the path filter `filter_pattern`."""
    if pattern == filter_pattern or glob_match(filter_pattern, pattern):
        return True
    if filter_pattern.endswith("/**"):
        return pattern.startswith(filter_pattern[:-2])
    return False


# ---------------------------------------------------------------- register

def load_register(path):
    try:
        with open(path, encoding="utf-8") as handle:
            register = json.load(handle)
    except (OSError, ValueError) as exc:
        raise Unusable("register %s cannot be read: %s" % (path, exc))
    return register


def validate_register(register):
    """Return a list of problems (empty when the register is usable)."""
    problems = []
    if not isinstance(register, dict) or register.get("schema") != SCHEMA:
        return ["register schema is not %s" % SCHEMA]
    if register.get("label") not in LABELS:
        problems.append("register label must be one of %s" % ", ".join(LABELS))
    roots = register.get("roots", [])
    if not isinstance(roots, list) or not all(isinstance(r, str) for r in roots):
        problems.append("roots must be a list of directories")
    for rule in register.get("ignore", []):
        if not isinstance(rule, dict) or not rule.get("glob") or len(rule.get("reason", "")) < 1:
            problems.append("ignore entry %r needs glob and reason" % (rule,))
    seen = set()
    entries = register.get("entries")
    if not isinstance(entries, list) or not entries:
        return problems + ["register has no entries"]
    for entry in entries:
        eid = entry.get("id") if isinstance(entry, dict) else None
        if not eid or not isinstance(eid, str):
            problems.append("entry without id: %r" % (entry,))
            continue
        if eid in seen:
            problems.append("duplicate entry id %s" % eid)
        seen.add(eid)
        tier = entry.get("tier")
        if tier not in TIERS:
            problems.append("entry %s: tier %r is not one of %s" % (eid, tier, ", ".join(TIERS)))
            continue
        if entry.get("label") not in LABELS:
            problems.append("entry %s: label must be one of %s" % (eid, ", ".join(LABELS)))
        if tier in ("pr", "slow"):
            commands = entry.get("commands")
            if not (isinstance(commands, list) and commands and all(
                    isinstance(c, list) and c and all(isinstance(a, str) for a in c) for c in commands)):
                problems.append("entry %s: commands must be a non-empty list of argv lists" % eid)
            outputs = entry.get("outputs")
            if not (isinstance(outputs, list) and outputs):
                problems.append("entry %s: outputs must be a non-empty list" % eid)
                outputs = []
            for out in outputs:
                if not (isinstance(out, dict) and out.get("committed") and out.get("generated")):
                    problems.append("entry %s: every output needs committed and generated" % eid)
                    continue
                mode = out.get("compare", "bytes")
                if mode not in COMPARE_MODES:
                    problems.append("entry %s: compare mode %r is not one of %s" % (eid, mode, ", ".join(COMPARE_MODES)))
                if "floatTolerance" in out:
                    if not out.get("toleranceReason"):
                        problems.append("entry %s: floatTolerance on %s needs a toleranceReason" % (eid, out["committed"]))
                    if mode != "json":
                        problems.append("entry %s: floatTolerance is only allowed in compare mode json" % eid)
        elif tier == "covered":
            refs = entry.get("coveredBy")
            refs = [refs] if isinstance(refs, str) else refs
            if not (isinstance(refs, list) and refs and all(isinstance(r, str) and "::" in r for r in refs)):
                problems.append("entry %s: coveredBy must be path::test_name" % eid)
            if not entry.get("claims"):
                problems.append("entry %s: covered needs a claims list" % eid)
        else:
            if len(entry.get("reason", "")) < MIN_REASON:
                problems.append("entry %s: excluded needs a reason of at least %d characters" % (eid, MIN_REASON))
            if not entry.get("claims"):
                problems.append("entry %s: excluded needs a claims list" % eid)
    return problems


def covering_problems(register, repo):
    problems = []
    for entry in register["entries"]:
        if entry["tier"] != "covered":
            continue
        refs = entry["coveredBy"]
        for ref in ([refs] if isinstance(refs, str) else refs):
            path, name = ref.split("::")[0], ref.split("::")[1]
            full = os.path.join(repo, path)
            try:
                with open(full, encoding="utf-8") as handle:
                    text = handle.read()
            except OSError:
                problems.append("entry %s: covering file %s does not exist" % (entry["id"], path))
                continue
            # a workflow step is named by a literal text of its command, a test file by `def <name>`
            found = name in text if path.endswith((".yaml", ".yml")) else re.search(r"\bdef\s+%s\b" % re.escape(name), text)
            if not found:
                problems.append("entry %s: covering test %s is missing in %s" % (entry["id"], name, path))
    return problems


def claim_patterns(register):
    """(owner, pattern) pairs: outputs of pr and slow entries, claims of covered and excluded, ignore globs."""
    claims = []
    for entry in register["entries"]:
        if entry["tier"] in ("pr", "slow"):
            claims += [(entry["id"], o["committed"]) for o in entry["outputs"]]
        else:
            claims += [(entry["id"], c) for c in entry.get("claims", [])]
    claims += [("ignore", rule["glob"]) for rule in register.get("ignore", [])]
    return claims


def tracked_files(repo):
    out = subprocess.run(["git", "-C", repo, "ls-files", "-z"], check=True, capture_output=True).stdout
    return sorted(p for p in out.decode("utf-8").split("\0") if p)


def completeness(register, repo):
    """Return (duplicate problems, unclaimed problems)."""
    claims = claim_patterns(register)
    regexes = [(owner, pattern, glob_regex(pattern)) for owner, pattern in claims]
    duplicates, unclaimed = [], []
    seen_outputs = {}
    for entry in register["entries"]:
        if entry["tier"] in ("pr", "slow"):
            for out in entry["outputs"]:
                seen_outputs.setdefault(out["committed"], []).append(entry["id"])
    for path, owners in sorted(seen_outputs.items()):
        if len(owners) > 1:
            duplicates.append("%s is declared as output by %s" % (path, " and ".join(owners)))
    roots = register.get("roots", [])
    for path in tracked_files(repo):
        root = next((r for r in roots if path == r or path.startswith(r.rstrip("/") + "/")), None)
        if root is None:
            continue
        owners = sorted({owner for owner, _, rx in regexes if rx.match(path)})
        if not owners:
            unclaimed.append("%s lies under root %s and no register entry or ignore rule claims it; add it as output of a "
                             "pr/slow entry, to the claims of a covered or excluded entry (with reason), or to ignore"
                             % (path, root))
        elif len(owners) > 1:
            duplicates.append("%s is claimed more than once: %s" % (path, ", ".join(owners)))
    return duplicates, unclaimed


# ---------------------------------------------------------------- environment

def parse_constraints(path):
    pins = {}
    try:
        with open(path, encoding="utf-8") as handle:
            for line in handle:
                m = re.match(r"^\s*([A-Za-z0-9_.-]+)==([^\s#;]+)", line)
                if m:
                    pins[m.group(1).lower().replace("_", "-")] = m.group(2)
    except OSError as exc:
        raise Unusable("constraints file %s cannot be read: %s" % (path, exc))
    return pins


def installed_version(package):
    try:
        from importlib import metadata
        return metadata.version(package)
    except Exception:
        return None


def check_environment(constraints_path):
    pins = parse_constraints(constraints_path)
    for package in PINNED_PACKAGES:
        if package not in pins:
            continue
        have = installed_version(package)
        if have != pins[package]:
            raise Unusable("environment not pinned: %s %s != %s (install with pip install -c %s ...)" % (
                package, have if have else "not installed", pins[package], DEFAULT_CONSTRAINTS))


def runs_python(entry):
    return any(os.path.basename(c[0]).startswith("python") or c[0] == "simlab" for c in entry["commands"])


# ---------------------------------------------------------------- commands

def resolve_argv(argv, out, repo):
    args = [a.replace("{out}", out).replace("{repo}", repo) for a in argv]
    if os.path.basename(args[0]) in ("python", "python3"):
        args[0] = sys.executable
    elif args[0] == "simlab":
        args = [sys.executable, "-m", "indooro_sim.cli"] + args[1:]
    return args


def run_entry(entry, repo, out_root):
    """Run the commands of one entry into out_root/<id>; return the directory."""
    out = os.path.join(out_root, entry["id"])
    os.makedirs(out, exist_ok=True)
    env = dict(os.environ, PYTHONDONTWRITEBYTECODE="1")
    for argv in entry["commands"]:
        args = resolve_argv(argv, out, repo)
        proc = subprocess.run(args, cwd=repo, env=env, capture_output=True, text=True)
        if proc.returncode != 0:
            tail = (proc.stderr or proc.stdout).strip().splitlines()[-10:]
            raise Unusable("entry %s: command failed with exit %d: %s\n  %s" % (
                entry["id"], proc.returncode, " ".join(argv), "\n  ".join(tail)))
    return out


# ---------------------------------------------------------------- compare

def first_byte_difference(a, b):
    n = min(len(a), len(b))
    offset = next((i for i in range(n) if a[i] != b[i]), n)
    line = a.count(b"\n", 0, offset) + 1
    if offset == n and len(a) == len(b):
        return None
    return "byte offset %d (line %d): committed %s, regenerated %s; sizes %d and %d bytes" % (
        offset, line, a[offset:offset + 1] if offset < len(a) else "end of file",
        b[offset:offset + 1] if offset < len(b) else "end of file", len(a), len(b))


def number(value):
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def json_difference(a, b, path, tolerance):
    if number(a) and number(b):
        if isinstance(a, float) and isinstance(b, float) and math.isnan(a) and math.isnan(b):
            return None
        if type(a) is not type(b) and tolerance is None:
            return "%s: committed %r, regenerated %r (int against float)" % (path, a, b)
        if a == b:
            return None
        if tolerance is not None and abs(a - b) <= tolerance * max(abs(a), abs(b)):
            return None
        return "%s: committed %r, regenerated %r" % (path, a, b)
    if isinstance(a, dict) and isinstance(b, dict):
        for key in a:
            if key in b:
                found = json_difference(a[key], b[key], "%s.%s" % (path, key) if path else key, tolerance)
                if found:
                    return found
        for key in a:
            if key not in b:
                return "%s: key only in committed file (value %r)" % ("%s.%s" % (path, key) if path else key, a[key])
        for key in b:
            if key not in a:
                return "%s: key only in regenerated output (value %r)" % ("%s.%s" % (path, key) if path else key, b[key])
        return None
    if isinstance(a, list) and isinstance(b, list):
        for i, (x, y) in enumerate(zip(a, b)):
            found = json_difference(x, y, "%s[%d]" % (path, i), tolerance)
            if found:
                return found
        if len(a) != len(b):
            return "%s: committed list has %d items, regenerated %d" % (path, len(a), len(b))
        return None
    if type(a) is not type(b) or a != b:
        return "%s: committed %r, regenerated %r" % (path or "(root)", a, b)
    return None


def compare_json(committed, generated, tolerance):
    try:
        a, b = json.loads(committed.decode("utf-8")), json.loads(generated.decode("utf-8"))
    except ValueError as exc:
        return "not valid JSON: %s" % exc
    if isinstance(a, dict) and isinstance(b, dict):
        for key in ("label", "origin"):
            if key in a or key in b:
                if b.get(key) == "measured" or str(b.get(key, "")).lower().startswith("gemessen"):
                    return "%s: regenerated output claims %r, simulated outputs are never labelled measured" % (key, b.get(key))
                if a.get(key) != b.get(key):
                    return "%s: committed %r, regenerated %r" % (key, a.get(key), b.get(key))
    return json_difference(a, b, "", tolerance)


def compare_png(committed_path, generated_path):
    try:
        import numpy as np
        import matplotlib.image as mpimg
    except ImportError as exc:
        raise Unusable("png compare needs numpy and matplotlib (%s); install tools/sim-lab[experiments]" % exc)
    a, b = mpimg.imread(committed_path), mpimg.imread(generated_path)
    if a.shape != b.shape:
        return "image size: committed %s, regenerated %s" % (a.shape, b.shape)
    if np.array_equal(a, b):
        return None
    diff = np.argwhere(a != b)
    row, col = (int(diff[0][0]), int(diff[0][1]))
    return "first differing pixel at row %d, column %d: committed %s, regenerated %s (%d values differ)" % (
        row, col, a[row, col].tolist(), b[row, col].tolist(), len(diff))


def compare_output(output, repo, generated_dir):
    """Return None when equal, else the first difference as text."""
    committed = os.path.join(repo, output["committed"])
    generated = os.path.join(generated_dir, output["generated"])
    if not os.path.isfile(generated):
        raise Unusable("generated file %s was not produced by the command" % output["generated"])
    if not os.path.isfile(committed):
        return "committed file does not exist"
    mode = output.get("compare", "bytes")
    if mode == "png":
        return compare_png(committed, generated)
    with open(committed, "rb") as handle:
        a = handle.read()
    with open(generated, "rb") as handle:
        b = handle.read()
    if mode == "json":
        return compare_json(a, b, output.get("floatTolerance"))
    return first_byte_difference(a, b)


# ---------------------------------------------------------------- actions

def selected(register, tier):
    wanted = ("pr", "slow") if tier == "all" else (tier,)
    return [e for e in register["entries"] if e["tier"] in wanted]


def action_tier(register, repo, tier, constraints, out_dir):
    entries = selected(register, tier)
    if any(runs_python(e) for e in entries):
        check_environment(constraints)
    root = out_dir or tempfile.mkdtemp(prefix="simulated-outputs-")
    differing = 0
    try:
        for entry in entries:
            generated_dir = run_entry(entry, repo, root)
            for output in entry["outputs"]:
                found = compare_output(output, repo, generated_dir)
                if found is None:
                    print("equal  %s  %s" % (entry["id"], output["committed"]))
                    continue
                differing += 1
                print("DIFF %s: %s differs from regenerated output" % (entry["id"], output["committed"]))
                print("  first difference: %s" % found)
                print("  regenerate: %s" % (REGENERATE % entry["id"]))
                print("  This output is %s. If the change is intended, commit the regenerated file in a reviewed commit." %
                      entry.get("label", "simulated"))
    finally:
        if not out_dir:
            shutil.rmtree(root, ignore_errors=True)
    if differing:
        print("%d output(s) differ" % differing)
        return 1
    print("OK: %d entries, all compared outputs equal" % len(entries))
    return 0


def action_check_register(register, repo):
    problems = covering_problems(register, repo)
    if problems:
        print("\n".join("register: " + p for p in problems))
        return 2
    duplicates, unclaimed = completeness(register, repo)
    if duplicates:
        print("\n".join("register: " + p for p in duplicates))
        return 2
    if unclaimed:
        print("\n".join("unclaimed: " + p for p in unclaimed))
        return 3
    print("OK: register is complete (%d entries, roots: %s)" % (len(register["entries"]), ", ".join(register.get("roots", []))))
    return 0


def action_list(register):
    for entry in register["entries"]:
        runtime = entry.get("runtimeSeconds", {})
        seconds = "%ss" % runtime["value"] if isinstance(runtime, dict) and runtime.get("value") is not None else "-"
        print("%-24s %-9s %-10s %s" % (entry["id"], entry["tier"], entry["label"], seconds))
    return 0


def trigger_patterns(register, tier):
    patterns = list(SELF_PATHS)
    for entry in selected(register, tier):
        patterns += entry.get("prPaths") or (entry.get("inputs", []) + [o["committed"] for o in entry["outputs"]])
    return patterns


def action_affected(register, repo, tier, base, changed_file):
    if changed_file:
        with open(changed_file, encoding="utf-8") as handle:
            changed = [line.strip() for line in handle if line.strip()]
    else:
        proc = subprocess.run(["git", "-C", repo, "diff", "--name-only", "%s...HEAD" % base], capture_output=True, text=True)
        if proc.returncode != 0:
            raise Unusable("git diff against %s failed: %s" % (base, proc.stderr.strip()))
        changed = [line for line in proc.stdout.splitlines() if line]
    patterns = [glob_regex(p) for p in trigger_patterns(register, tier)]
    hit = any(rx.match(path) for path in changed for rx in patterns)
    print("run=%s" % ("true" if hit else "false"))
    return 0


def action_regenerate(register, repo, entry_id, constraints):
    entry = next((e for e in register["entries"] if e["id"] == entry_id and e["tier"] in ("pr", "slow")), None)
    if entry is None:
        raise Unusable("--regenerate: no pr or slow entry %s" % entry_id)
    if runs_python(entry):
        check_environment(constraints)
    root = tempfile.mkdtemp(prefix="simulated-outputs-")
    try:
        generated_dir = run_entry(entry, repo, root)
        for output in entry["outputs"]:
            target = os.path.join(repo, output["committed"])
            os.makedirs(os.path.dirname(target), exist_ok=True)
            shutil.copyfile(os.path.join(generated_dir, output["generated"]), target)
            print("rewrote %s (simulated output; review the diff before committing)" % output["committed"])
    finally:
        shutil.rmtree(root, ignore_errors=True)
    return 0


def main(argv=None):
    here = os.path.dirname(os.path.abspath(__file__))
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--repo", default=os.path.dirname(os.path.dirname(here)))
    ap.add_argument("--register")
    ap.add_argument("--constraints")
    ap.add_argument("--tier", choices=("pr", "slow", "all"))
    ap.add_argument("--list", action="store_true")
    ap.add_argument("--check-register", action="store_true")
    ap.add_argument("--regenerate", metavar="ID")
    ap.add_argument("--affected", action="store_true")
    ap.add_argument("--base", default="origin/eng/integration")
    ap.add_argument("--changed-files")
    ap.add_argument("--out-dir", help="keep regenerated files here (one folder per entry), for a CI artefact")
    args = ap.parse_args(argv)
    repo = os.path.abspath(args.repo)
    register_path = args.register or os.path.join(repo, DEFAULT_REGISTER)
    constraints = args.constraints or os.path.join(repo, DEFAULT_CONSTRAINTS)
    try:
        register = load_register(register_path)
        problems = validate_register(register)
        if problems:
            print("\n".join("register: " + p for p in problems))
            return 2
        if args.list:
            return action_list(register)
        if args.check_register:
            return action_check_register(register, repo)
        if args.affected:
            return action_affected(register, repo, args.tier or "pr", args.base, args.changed_files)
        if args.regenerate:
            return action_regenerate(register, repo, args.regenerate, constraints)
        if args.tier:
            return action_tier(register, repo, args.tier, constraints, args.out_dir)
        ap.print_usage(sys.stderr)
        return 2
    except Unusable as exc:
        print("ERROR: %s" % exc)
        return 2


if __name__ == "__main__":
    sys.exit(main())
