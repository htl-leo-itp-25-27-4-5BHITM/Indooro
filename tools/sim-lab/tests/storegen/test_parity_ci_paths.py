"""CI path filters keep both parity runners running when only one side changes (EP-94, design D6).

Line-based parsing on purpose: PyYAML is not a sim-lab dependency."""
from __future__ import annotations

import re
from typing import List

from .conftest import REPO_ROOT

WORKFLOWS = REPO_ROOT / ".github" / "workflows"
VALIDATOR = "backend/indooro_server/src/main/java/at/htl/service/LayoutDocumentValidator.java"
JAVA_TEST = "backend/indooro_server/src/test/java/at/htl/service/LayoutDocumentParityTest.java"


def _entries(lines: List[str], start: int) -> List[str]:
    """List items (`- 'x'`) following the key at line `start`, up to the first line that is not an item."""
    out = []
    for line in lines[start + 1:]:
        m = re.match(r"^\s*-\s*['\"]?([^'\"#]+?)['\"]?\s*(#.*)?$", line)
        if not m:
            break
        out.append(m.group(1))
    return out


def _block_paths(lines: List[str], event: str) -> List[str]:
    """`paths:` list of the top-level `on:` event `event` (`push` or `pull_request`)."""
    for i, line in enumerate(lines):
        if re.match(rf"^  {event}:\s*$", line):
            for j in range(i + 1, len(lines)):
                if re.match(r"^  \S", lines[j]) or re.match(r"^\S", lines[j]):
                    break
                if re.match(r"^    paths:\s*$", lines[j]):
                    return _entries(lines, j)
    raise AssertionError(f"no paths list for {event}")


def test_sim_lab_workflow_runs_when_only_the_java_side_changes():
    lines = (WORKFLOWS / "sim-lab.yaml").read_text("utf-8").splitlines()
    for event in ("push", "pull_request"):
        paths = _block_paths(lines, event)
        assert VALIDATOR in paths, f"sim-lab.yaml {event}.paths lacks {VALIDATOR}"
        assert JAVA_TEST in paths, f"sim-lab.yaml {event}.paths lacks {JAVA_TEST}"


def test_backend_filter_runs_when_only_the_fixtures_change():
    lines = (WORKFLOWS / "ci.yaml").read_text("utf-8").splitlines()
    start = next(i for i, line in enumerate(lines) if re.match(r"^\s+backend:\s*$", line))
    paths = _entries(lines, start)
    assert "tools/sim-lab/storegen/parity/**" in paths
    assert "tools/sim-lab/storegen/fixtures/**" in paths
    assert "tools/sim-lab/**" not in paths
