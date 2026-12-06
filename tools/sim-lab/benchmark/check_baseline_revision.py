#!/usr/bin/env python3
"""CI step `baseline-revision-check`: a change to baseline.json needs a higher `revision` and a non-empty `changeReason`.

Usage: check_baseline_revision.py [--base-ref origin/main] [--file tools/sim-lab/benchmark/baseline.json]
Exit 0 ok (file unchanged, new, or properly revised), 1 a silent edit, 2 usage or read error.
Standard library only.
"""
import argparse
import json
import subprocess
import sys


def main(argv=None) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--base-ref", default="origin/main")
    ap.add_argument("--file", default="tools/sim-lab/benchmark/baseline.json")
    ap.add_argument("--repo", default=".")
    a = ap.parse_args(argv)
    try:
        current = json.load(open(f"{a.repo}/{a.file}", encoding="utf-8"))
    except (OSError, ValueError) as e:
        print(f"cannot read {a.file}: {e}", file=sys.stderr)
        return 2
    r = subprocess.run(["git", "-C", a.repo, "show", f"{a.base_ref}:{a.file}"], capture_output=True, text=True)
    if r.returncode != 0:
        print(f"baseline-revision-check: {a.file} does not exist in {a.base_ref}: new file, ok")
        return 0
    try:
        base = json.loads(r.stdout)
    except ValueError as e:
        print(f"cannot parse {a.file} in {a.base_ref}: {e}", file=sys.stderr)
        return 2
    if current == base:
        print("baseline-revision-check: baseline.json unchanged, ok")
        return 0
    if int(current.get("revision", 0)) <= int(base.get("revision", 0)):
        print(f"baseline-revision-check FAILED: baseline.json changed but revision {current.get('revision')} is not higher "
              f"than {base.get('revision')} in {a.base_ref}. Use `simlab benchmark baseline --from RESULT --reason TEXT`.", file=sys.stderr)
        return 1
    if not str(current.get("changeReason", "")).strip():
        print("baseline-revision-check FAILED: changeReason is empty", file=sys.stderr)
        return 1
    print(f"baseline-revision-check: revision {base.get('revision')} -> {current['revision']}, ok")
    return 0


if __name__ == "__main__":
    sys.exit(main())
