"""Integration with the real Swift `indooro-replay` (CI smoke job). Skipped unless INDOORO_REPLAY_BIN is set."""
from __future__ import annotations

import json
import os

import pytest

from indooro_sim.bench import BENCH_ROOT, replay_adapter as R

from .conftest import make_corpus, run_cli

pytestmark = pytest.mark.skipif(not os.environ.get("INDOORO_REPLAY_BIN"), reason="INDOORO_REPLAY_BIN is not set")


def test_real_binary_reports_its_strategies_and_reports_its_version_line():
    binary = R.discover()
    assert {"trilateration", "weightedCentroid"} <= set(R.known_strategies(binary))
    ident = R.identity(binary)
    assert len(ident["sha256"]) == 64
    # an artifact built before record-replay-binary-provenance has no --version (None); a new one prints the D3 line
    assert ident["version"] is None or R.parse_version(ident["version"]) is not None


def test_real_binary_smoke_run_is_blind_valid_and_deterministic(tmp_path):
    corpus = make_corpus(tmp_path / "c", scenarios=("straight", "pause"), seeds=(1, 2), strategies=("trilateration", "weightedCentroid"))
    for name in ("a", "b"):
        assert run_cli("benchmark", "run", "--suite", "smoke", "--corpus", corpus, "--out", tmp_path / name, "--work", tmp_path / "w",
                       "--resamples", 100) == 0
    a = (tmp_path / "a" / "result.json").read_bytes()
    assert a == (tmp_path / "b" / "result.json").read_bytes()
    doc = json.loads(a)
    blind = next(c for c in doc["audit"]["checks"] if c["id"] == "blind-input")
    assert blind["passed"] and blind["details"]["truthLinesPassed"] == 0
    cell = next(c for c in doc["cells"] if c["strategy"] == "trilateration" and c["scenario"] == "pause")
    assert cell["runs"][0]["metrics"]["epochs"] > 0 and cell["summary"]["failureRate"]["value"] is not None
    assert doc["replay"]["sha256"] == R.identity(R.discover())["sha256"]


def test_real_binary_unknown_strategy_exit_2(tmp_path):
    corpus = make_corpus(tmp_path / "c")
    assert run_cli("benchmark", "run", "--suite", "smoke", "--corpus", corpus, "--strategy", "doesNotExist", "--out", tmp_path / "o",
                   "--work", tmp_path / "w") == 2


def test_committed_baseline_accepts_a_fresh_smoke_run(tmp_path):
    """What the CI smoke job does: the committed corpus through the real binary, then `check` against baseline.json."""
    if not (BENCH_ROOT / "baseline.json").is_file():
        pytest.skip("no committed baseline yet")
    assert run_cli("benchmark", "run", "--suite", "smoke", "--out", tmp_path / "o", "--work", tmp_path / "w", "--jobs", 2) == 0
    assert run_cli("benchmark", "check", "--result", tmp_path / "o" / "result.json") == 0
