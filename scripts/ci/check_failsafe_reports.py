#!/usr/bin/env python3
"""Check that the backend integration tests (*IT.java) really ran in the failsafe plugin (standard library only).

Rules (each violation prints one line, exit code 1 on any violation):
1. the failsafe report directory exists;
2. every *IT.java under src/test/java that is not named with --manual has a TEST-<package>.<Class>.xml report;
3. that report has tests > 0 and skipped == 0 (a missing attribute is an error);
4. a --manual name that matches no *IT.java file is an error (stale argument).
"""
import argparse
import sys
import xml.etree.ElementTree as ET
from pathlib import Path


def find_it_classes(module):
    root = Path(module) / "src" / "test" / "java"
    result = {}
    for path in sorted(root.rglob("*IT.java")):
        package = ".".join(path.parent.relative_to(root).parts)
        qualified = f"{package}.{path.stem}" if package else path.stem
        result[path.stem] = qualified
    return result


def int_attr(element, name):
    value = element.get(name)
    if value is None:
        return None
    try:
        return int(value)
    except ValueError:
        return None


def check(module, reports, manual):
    violations = []
    classes = find_it_classes(module)
    for name in manual:
        if name not in classes:
            violations.append(f"manual integration test {name} matches no *IT.java file (stale --manual argument)")
    reports_dir = Path(reports) if Path(reports).is_absolute() else Path(module) / reports
    if not reports_dir.is_dir():
        violations.append(f"failsafe report directory {reports_dir} is missing (failsafe did not run)")
        return violations
    for name, qualified in classes.items():
        if name in manual:
            continue
        report = reports_dir / f"TEST-{qualified}.xml"
        if not report.is_file():
            violations.append(f"{name}: no failsafe report {report.name}")
            continue
        try:
            suite = ET.parse(report).getroot()
        except ET.ParseError as error:
            violations.append(f"{name}: report {report.name} is not valid XML ({error})")
            continue
        tests = int_attr(suite, "tests")
        skipped = int_attr(suite, "skipped")
        if tests is None or skipped is None:
            violations.append(f"{name}: report {report.name} lacks a numeric tests or skipped attribute")
        elif tests == 0:
            violations.append(f"{name}: report has tests=0")
        elif skipped != 0:
            violations.append(f"{name}: {skipped} skipped test(s) of {tests}")
    return violations


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--module", default="backend/indooro_server")
    parser.add_argument("--reports", default="target/failsafe-reports")
    parser.add_argument("--manual", action="append", default=[], help="IT class that is run by hand (repeatable)")
    args = parser.parse_args(argv)
    violations = check(args.module, args.reports, set(args.manual))
    for line in violations:
        print(line)
    if violations:
        return 1
    print("All integration tests ran (no missing, empty or skipped report).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
