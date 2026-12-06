"""Datasets are never committed (spec: Datasets are downloaded by script, never committed)."""
from __future__ import annotations

import subprocess
from pathlib import Path

from indooro_sim.datasets import hygiene

REPO = Path(__file__).resolve().parents[4]


def test_no_tracked_dataset_file_in_this_repository():
    assert hygiene.violations(hygiene.tracked_files(REPO)) == []


def test_research_data_is_git_ignored():
    assert hygiene.is_ignored(REPO, "research-data/external/x")
    assert hygiene.is_ignored(REPO, "research-data/external/uji-ble-db/data/rss/lib_rss.csv")
    assert hygiene.is_ignored(REPO, "research-data/converted/uji-ble-db/p1-c3-M1.jsonl")


def test_patterns_are_detected_and_named():
    paths = ["README.md", "a/b/lib_rss.csv", "x/MeasurementsBLE.csv", "d/iBeacon_RSSI_Labeled.csv", "z/data.zip", "research-data/anything.txt",
             "tools/sim-lab/tests/datasets/fixtures/lib_rss_fixture.csv"]
    assert hygiene.violations(paths) == ["a/b/lib_rss.csv", "x/MeasurementsBLE.csv", "d/iBeacon_RSSI_Labeled.csv", "z/data.zip",
                                         "research-data/anything.txt"]


def test_tracked_dataset_file_fails_and_is_named(tmp_path):
    """Scenario: a file named lib_rss.csv added to the index."""
    subprocess.run(["git", "init", "-q", str(tmp_path)], check=True)
    (tmp_path / "lib_rss.csv").write_text("1\n")
    subprocess.run(["git", "-C", str(tmp_path), "add", "lib_rss.csv"], check=True)
    assert hygiene.violations(hygiene.tracked_files(tmp_path)) == ["lib_rss.csv"]


def test_only_the_known_non_dataset_archive_is_allowed():
    assert hygiene.violations(["backend/indooro_server/src/main/java/at/code.zip", "other/code.zip"]) == ["other/code.zip"]
