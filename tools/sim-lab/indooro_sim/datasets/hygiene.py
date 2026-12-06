"""Git hygiene for external data: no dataset file and nothing below `research-data/` may be tracked."""
from __future__ import annotations

import fnmatch
import subprocess
from pathlib import Path
from typing import Iterable, List

PATTERNS = ("*.zip", "lib_rss.csv", "MeasurementsBLE.csv", "iBeacon_RSSI_*.csv")
# Pre-existing tracked archives that are not datasets (9 KB, a backend source bundle). Adding a path here needs a review.
ALLOWED = frozenset({"backend/indooro_server/src/main/java/at/code.zip"})
IGNORE_PROBE = "research-data/external/x"


def tracked_files(repo: Path) -> List[str]:
    out = subprocess.run(["git", "-C", str(repo), "ls-files", "-z"], check=True, capture_output=True).stdout
    return [p for p in out.decode("utf-8").split("\0") if p]


def violations(paths: Iterable[str]) -> List[str]:
    bad = []
    for p in paths:
        if p in ALLOWED:
            continue
        name = p.rsplit("/", 1)[-1]
        if p.startswith("research-data/") or any(fnmatch.fnmatchcase(name, pat) for pat in PATTERNS):
            bad.append(p)
    return bad


def is_ignored(repo: Path, rel: str) -> bool:
    return subprocess.run(["git", "-C", str(repo), "check-ignore", "-q", rel], capture_output=True).returncode == 0
