#!/usr/bin/env python3
"""Guard for the port rules of the backend tests (standard library only).

Rules (each finding prints one line, exit code 1 on any finding, 2 on a usage error):
1. backend/indooro_server/mvnw has git mode 100755 (skipped outside a git work tree);
2. application.properties contains the line %test.quarkus.http.test-port=0;
3. no Java test source declares a fixed port constant (static final int *PORT* = <digits>) or uses the literals
   8081, 18761 or 18762, outside ALLOW_LIST (comments are stripped before matching).
"""
import argparse
import re
import subprocess
import sys
from collections import namedtuple
from pathlib import Path

MODULE = "backend/indooro_server"
MVNW = f"{MODULE}/mvnw"
PROPERTIES = f"{MODULE}/src/main/resources/application.properties"
TEST_SOURCES = f"{MODULE}/src/test/java"

Finding = namedtuple("Finding", "rule path message")

# path (relative to the repository root) -> reason why a fixed port is fine there
ALLOW_LIST = {
    f"{TEST_SOURCES}/at/htl/testsupport/TestPorts.java":
        "default 9201 of the single OpenSearch port rule (kept off 9200 on purpose)",
    f"{TEST_SOURCES}/at/htl/config/TestPortConfigTest.java":
        "asserts that the test port is NOT the old default 8081",
}

SKIP_REASON_MVNW = "mvnw mode check skipped: not a git work tree (or git unavailable)"

_PORT_CONSTANT = re.compile(r"\b(?:static\s+final|final\s+static)\s+int\s+\w*PORT\w*\s*=\s*\d+")
_PORT_LITERAL = re.compile(r"\b(?:8081|18761|18762)\b")
# string and char literals are matched first so that "http://host" is not mistaken for a // comment
_COMMENTS = re.compile(r'"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])*\'|(/\*.*?\*/|//[^\n]*)', re.S)

_PROPERTY_LINE = re.compile(r"^\s*%test\.quarkus\.http\.test-port\s*=\s*0\s*$", re.M)


def check_mvnw_mode(ls_files_output):
    """None when the mode cannot be read (not in git), else a list of findings."""
    line = ls_files_output.strip().splitlines()[0] if ls_files_output.strip() else ""
    if not line:
        return None
    mode = line.split()[0]
    if mode != "100755":
        return [Finding("mvnw-mode", MVNW, f"{MVNW} has git mode {mode}, expected 100755 "
                        f"(git update-index --chmod=+x {MVNW})")]
    return []


def check_test_port_property(properties_text):
    if _PROPERTY_LINE.search(properties_text):
        return []
    return [Finding("test-port-property", PROPERTIES, "line '%test.quarkus.http.test-port=0' is missing")]


def find_fixed_ports(java_sources, allow_list=ALLOW_LIST):
    findings = []
    for path, text in sorted(java_sources.items()):
        if path in allow_list:
            continue
        code = _COMMENTS.sub(lambda m: m.group(0) if m.group(1) is None else "", text)
        for match in _PORT_CONSTANT.finditer(code):
            findings.append(Finding("fixed-port", path, f"fixed port constant: {' '.join(match.group(0).split())}"))
        for match in _PORT_LITERAL.finditer(code):
            findings.append(Finding("fixed-port", path, f"fixed port literal {match.group(0)}"))
    return findings


def _git_ls_files(root):
    try:
        done = subprocess.run(["git", "-C", str(root), "ls-files", "-s", MVNW],
                              capture_output=True, text=True, check=False)
    except OSError:
        return ""
    return done.stdout if done.returncode == 0 else ""


def check_repository(root):
    root = Path(root)
    findings = []
    mode = check_mvnw_mode(_git_ls_files(root))
    notes = []
    if mode is None:
        notes.append(SKIP_REASON_MVNW)
    else:
        findings += mode
    props = root / PROPERTIES
    if props.is_file():
        findings += check_test_port_property(props.read_text(encoding="utf-8"))
    else:
        findings.append(Finding("test-port-property", PROPERTIES, "file not found"))
    sources_root = root / TEST_SOURCES
    sources = {}
    for java in sorted(sources_root.rglob("*.java")):
        sources[java.relative_to(root).as_posix()] = java.read_text(encoding="utf-8")
    findings += find_fixed_ports(sources)
    return findings, notes


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--root", default=".", help="repository root (default: current directory)")
    args = parser.parse_args(argv)
    root = Path(args.root)
    if not (root / MODULE).is_dir():
        print(f"usage error: {root / MODULE} is not a directory", file=sys.stderr)
        return 2
    findings, notes = check_repository(root)
    for note in notes:
        print(note)
    for f in findings:
        print(f"{f.rule}: {f.path}: {f.message}")
    if findings:
        return 1
    print("Backend test port rules hold (no finding).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
