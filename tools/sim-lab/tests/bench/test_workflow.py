"""`.github/workflows/benchmark.yaml` (design D11): triggers, jobs, exit-code behaviour. Text checks, no YAML dependency."""
from __future__ import annotations

import re
from pathlib import Path

WORKFLOW = Path(__file__).resolve().parents[4] / ".github" / "workflows" / "benchmark.yaml"


def text() -> str:
    return WORKFLOW.read_text(encoding="utf-8")


def pull_request_paths() -> list:
    block = text().split("pull_request:", 1)[1].split("schedule:", 1)[0]
    return re.findall(r"^\s+- '([^']+)'", block, re.M)


def test_path_filters_are_the_specified_ones():
    paths = pull_request_paths()
    for needed in ("swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/**", "swift/indooro-EinkaeuferFinal/Positioning/**",
                   "tools/sim-lab/**", "recording/**", "spatial/**"):
        assert needed in paths
    assert not any(p.startswith("admin-ui") for p in paths)          # a pull request that only changes admin-ui/ does not trigger


def test_triggers_and_jobs():
    t = text()
    assert "schedule:" in t and "workflow_dispatch:" in t and "run-benchmark" in t and "labeled" in t
    for job in ("replay-binary:", "smoke:", "scoring:"):
        assert re.search(rf"^  {job}", t, re.M)
    assert "--static-swift-stdlib" in t and "swift:6.2-noble" in t
    assert "simlab benchmark run --suite smoke" in t and "simlab benchmark check" in t and "baseline-revision-check" in t
    assert "simlab benchmark run --suite scoring" in t and "simlab benchmark audit --suite scoring" in t
    assert t.count("actions/upload-artifact@v4") >= 3 and "concurrency:" in t


def test_no_step_swallows_a_failing_exit_code():
    t = text()
    assert "continue-on-error" not in t and "|| true" not in t
