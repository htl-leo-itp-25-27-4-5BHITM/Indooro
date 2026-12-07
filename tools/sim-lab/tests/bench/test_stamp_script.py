"""`scripts/ci/stamp-replay-build.sh` in a temporary git repository (delta spec: The stamp script describes the checkout)."""
from __future__ import annotations

import os
import re
import shutil
import subprocess
from pathlib import Path

import pytest

SCRIPT = Path(__file__).resolve().parents[4] / "scripts" / "ci" / "stamp-replay-build.sh"
KIT = "swift/indooro-EinkaeuferFinal/Packages/IndooroKit"
STAMP = f"{KIT}/Sources/IndooroReplayCLI/BuildStamp.swift"
DEFAULT_STAMP = (SCRIPT.parents[2] / STAMP).read_text()
GIT_ENV = {"GIT_AUTHOR_NAME": "t", "GIT_AUTHOR_EMAIL": "t@example.com", "GIT_COMMITTER_NAME": "t", "GIT_COMMITTER_EMAIL": "t@example.com",
           "GIT_CONFIG_GLOBAL": os.devnull, "GIT_CONFIG_SYSTEM": os.devnull}

pytestmark = pytest.mark.skipif(shutil.which("git") is None or shutil.which("sh") is None, reason="needs git and sh")


def git(repo, *args):
    r = subprocess.run(["git", "-C", str(repo), *args], capture_output=True, text=True, env={**os.environ, **GIT_ENV})
    assert r.returncode == 0, r.stderr
    return r.stdout.strip()


@pytest.fixture
def repo(tmp_path):
    root = tmp_path / "repo"
    (root / KIT / "Sources" / "IndooroReplayCLI").mkdir(parents=True)
    (root / KIT / "Sources" / "IndooroReplayCLI" / "BuildStamp.swift").write_text(DEFAULT_STAMP)
    (root / KIT / "Sources" / "Core.swift").write_text("let a = 1\n")
    (root / "scripts" / "ci").mkdir(parents=True)
    shutil.copy(SCRIPT, root / "scripts" / "ci" / "stamp-replay-build.sh")
    subprocess.run(["git", "init", "-q", str(root)], check=True, env={**os.environ, **GIT_ENV})
    git(root, "add", ".")
    git(root, "-c", "commit.gpgsign=false", "commit", "-qm", "init")
    return root


def run_script(root, extra_env=None):
    env = {**os.environ, **GIT_ENV, **(extra_env or {})}
    return subprocess.run(["sh", str(root / "scripts" / "ci" / "stamp-replay-build.sh")], cwd=root, capture_output=True, text=True, env=env)


def fields(root):
    text = (root / STAMP).read_text()
    return dict(re.findall(r'static let (\w+) = "([^"]*)"', text))


def test_script_exists_and_is_posix_sh():
    first = SCRIPT.read_text().splitlines()[0]
    assert first == "#!/bin/sh"


def test_clean_checkout_is_stamped_with_tree_and_commit(repo):
    r = run_script(repo)
    assert r.returncode == 0, r.stderr
    f = fields(repo)
    assert f["tree"] == git(repo, "rev-parse", f"HEAD:{KIT}") and f["commit"] == git(repo, "rev-parse", "HEAD")
    assert f["dirty"] == "false" and f["swift"]          # `unknown` when swift is absent, a version otherwise


def test_the_stamp_file_itself_never_makes_the_tree_dirty(repo):
    run_script(repo)                                   # BuildStamp.swift is now modified against the commit
    assert git(repo, "status", "--porcelain", "--", STAMP) != ""
    assert fields(repo)["dirty"] == "false"


def test_running_twice_is_idempotent(repo):
    run_script(repo)
    first = (repo / STAMP).read_bytes()
    run_script(repo)
    assert (repo / STAMP).read_bytes() == first and fields(repo)["dirty"] == "false"


def test_tracked_change_is_dirty(repo):
    (repo / KIT / "Sources" / "Core.swift").write_text("let a = 2\n")
    run_script(repo)
    f = fields(repo)
    assert f["dirty"] == "true" and f["tree"] == git(repo, "rev-parse", f"HEAD:{KIT}")


def test_untracked_file_is_dirty(repo):
    (repo / KIT / "Sources" / "New.swift").write_text("let b = 1\n")
    run_script(repo)
    assert fields(repo)["dirty"] == "true"


def test_change_outside_the_package_is_not_dirty(repo):
    (repo / "README.md").write_text("x")
    run_script(repo)
    assert fields(repo)["dirty"] == "false"


def test_ignored_files_are_not_dirty(repo):
    (repo / ".gitignore").write_text(".build/\n")
    git(repo, "add", ".gitignore")
    git(repo, "-c", "commit.gpgsign=false", "commit", "-qm", "ignore")
    (repo / KIT / ".build").mkdir()
    (repo / KIT / ".build" / "x").write_text("x")
    run_script(repo)
    assert fields(repo)["dirty"] == "false"


def test_without_git_everything_is_unknown_and_exit_is_0(tmp_path, repo):
    copy = tmp_path / "copy"
    shutil.copytree(repo, copy, ignore=shutil.ignore_patterns(".git"))
    r = run_script(copy, {"GIT_CEILING_DIRECTORIES": str(tmp_path)})
    assert r.returncode == 0, r.stderr
    f = fields(copy)
    assert (f["tree"], f["commit"], f["dirty"]) == ("unstamped", "unknown", "unknown")


def test_unstamped_output_equals_the_committed_default(tmp_path, repo):
    """The committed BuildStamp.swift is exactly what the script writes when it knows nothing (no drift between the two)."""
    copy = tmp_path / "copy"
    shutil.copytree(repo, copy, ignore=shutil.ignore_patterns(".git"))
    assert run_script(copy, {"GIT_CEILING_DIRECTORIES": str(tmp_path)}).returncode == 0
    swift_unknown = fields(copy)["swift"]
    text = (copy / STAMP).read_text()
    assert swift_unknown in ("unknown",) or shutil.which("swift")
    assert text.replace(f'"{swift_unknown}"', '"unknown"') == DEFAULT_STAMP
