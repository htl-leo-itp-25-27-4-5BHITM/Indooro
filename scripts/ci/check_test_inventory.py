#!/usr/bin/env python3
"""Check .github/test-inventory.json against the committed test files (standard library only).

Rules (each violation prints one line, exit code 1 on any violation):
1. every test file has exactly one longest matching prefix among suites and exempt entries;
2. every suite command occurs literally in its workflow file;
3. every prefix matches at least one test file as its longest prefix (no stale entry);
4. every exempt entry has a reason of at least 20 characters;
and a prefix may not be listed twice.
"""
import argparse
import json
import os
import re
import subprocess
import sys

TEST_FILE_PATTERNS = [
    re.compile(r"(^|/)test_[^/]*\.py$"),
    re.compile(r"\.(test|spec)\.(ts|tsx|js|mjs)$"),
    re.compile(r"src/test/java/.*(Test|IT)\.java$"),
    re.compile(r"[^/]*Tests\.swift$"),
]
MIN_REASON = 20


def is_test_file(path):
    return any(pattern.search(path) for pattern in TEST_FILE_PATTERNS)


def list_test_files(root):
    out = subprocess.run(["git", "-C", root, "ls-files", "-z"], check=True, capture_output=True).stdout
    paths = [p for p in out.decode("utf-8").split("\0") if p]
    return sorted(p for p in paths if is_test_file(p))


def check(root, inventory_path):
    violations = []
    try:
        with open(inventory_path, encoding="utf-8") as handle:
            inventory = json.load(handle)
    except (OSError, ValueError) as error:
        return ["inventory: cannot read %s: %s" % (inventory_path, error)]

    suites = inventory.get("suites", [])
    exempt = inventory.get("exempt", [])
    entries = []  # (prefix, kind, label)
    for entry in suites:
        entries.append((entry.get("prefix", ""), "suite", entry.get("id", "?")))
    for entry in exempt:
        entries.append((entry.get("prefix", ""), "exempt", entry.get("prefix", "?")))

    seen = set()
    for prefix, kind, label in entries:
        if not prefix:
            violations.append("%s '%s': empty prefix" % (kind, label))
        elif prefix in seen:
            violations.append("prefix '%s' is listed more than once" % prefix)
        seen.add(prefix)

    for entry in suites:
        sid, workflow, command = entry.get("id", "?"), entry.get("workflow", ""), entry.get("command", "")
        workflow_path = os.path.join(root, workflow)
        if not workflow or not os.path.isfile(workflow_path):
            violations.append("suite '%s': workflow file '%s' does not exist" % (sid, workflow))
            continue
        if not command:
            violations.append("suite '%s': empty command" % sid)
            continue
        with open(workflow_path, encoding="utf-8") as handle:
            if command not in handle.read():
                violations.append("suite '%s': command '%s' does not occur in workflow '%s'" % (sid, command, workflow))

    for entry in exempt:
        reason = (entry.get("reason") or "").strip()
        if len(reason) < MIN_REASON:
            violations.append("exempt '%s': reason must have at least %d characters" % (entry.get("prefix", "?"), MIN_REASON))

    used = set()
    prefixes = sorted(seen, key=len, reverse=True)
    for path in list_test_files(root):
        match = next((p for p in prefixes if p and path.startswith(p)), None)
        if match is None:
            violations.append("%s: no suite or exempt entry covers it" % path)
        else:
            used.add(match)
    for prefix in sorted(seen - used):
        if prefix:
            violations.append("prefix '%s' matches no test file (stale entry)" % prefix)
    return violations


def main(argv=None):
    here_root = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--root", default=here_root)
    parser.add_argument("--inventory", default=None)
    args = parser.parse_args(argv)
    inventory = args.inventory or os.path.join(args.root, ".github", "test-inventory.json")
    violations = check(args.root, inventory)
    for line in violations:
        print(line)
    if violations:
        print("%d violation(s)" % len(violations))
        return 1
    print("test inventory consistent")
    return 0


if __name__ == "__main__":
    sys.exit(main())
