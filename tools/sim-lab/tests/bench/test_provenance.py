"""Replay binary provenance (record-replay-binary-provenance D3 to D5): `--version` parsing, the check and the policies."""
from __future__ import annotations

import json
import shutil
import subprocess
from pathlib import Path

import jsonschema
import pytest

from indooro_sim.bench import BENCH_ROOT, replay_adapter as R

TREE_A, TREE_B = "a" * 40, "b" * 40
COMMIT = "c" * 40


def version_line(tree=TREE_A, commit=COMMIT, dirty="false", swift="6.2.0", platform="linux") -> str:
    return f"indooro-replay build tree={tree} commit={commit} dirty={dirty} swift={swift} platform={platform}"


def ident(line):
    return {"binary": "indooro-replay", "version": line, "sha256": "0" * 64}


@pytest.fixture(autouse=True)
def _no_ci_policy(monkeypatch):
    monkeypatch.delenv("INDOORO_REPLAY_PROVENANCE", raising=False)      # CI sets it on the simlab steps only (task 1.4a)


# ---- parse_version

def test_parse_version_stamped():
    assert R.parse_version(version_line()) == {"tree": TREE_A, "commit": COMMIT, "dirty": "false", "swift": "6.2.0", "platform": "linux"}


def test_parse_version_unstamped_build():
    line = "indooro-replay build tree=unstamped commit=unknown dirty=unknown swift=unknown platform=macos"
    assert R.parse_version(line) == {"tree": "unstamped", "commit": "unknown", "dirty": "unknown", "swift": "unknown", "platform": "macos"}


@pytest.mark.parametrize("line", [None, "", "   ", "hello", "indooro-replay 1.0",
                                  "indooro-replay build tree=xyz commit=unknown dirty=false swift=6.2.0 platform=linux",
                                  "indooro-replay build tree=" + TREE_A + " commit=unknown dirty=maybe swift=6.2.0 platform=linux",
                                  "indooro-replay build tree=" + TREE_A + " commit=unknown dirty=false swift=6.2.0 platform=windows",
                                  version_line() + " extra=1"])
def test_parse_version_garbage_and_empty(line):
    assert R.parse_version(line) is None


# ---- checkout_tree

def test_checkout_tree_of_this_repository_is_a_40_hex_id():
    tree = R.checkout_tree(R.REPO_ROOT)
    assert tree is not None and len(tree) == 40 and set(tree) <= set("0123456789abcdef")


def test_checkout_tree_without_git_is_none(tmp_path):
    assert R.checkout_tree(tmp_path) is None


# ---- check_provenance

@pytest.fixture
def checkout(monkeypatch):
    monkeypatch.setattr(R, "checkout_tree", lambda root: TREE_A)


def test_match_has_no_problems(checkout):
    assert R.check_provenance(ident(version_line()), Path("."), "require") == []


def test_mismatch_names_both_trees(checkout):
    problems = R.check_provenance(ident(version_line(tree=TREE_B)), Path("."), "warn")
    assert len(problems) == 1 and problems[0].startswith("tree mismatch") and TREE_A in problems[0] and TREE_B in problems[0]


def test_unstamped_binary(checkout):
    assert R.check_provenance(ident("indooro-replay build tree=unstamped commit=unknown dirty=unknown swift=unknown platform=linux"),
                              Path("."), "warn") == ["unstamped"]


def test_old_binary_without_version_is_unstamped(checkout):
    assert R.check_provenance(ident(None), Path("."), "warn") == ["unstamped"]
    assert R.check_provenance(ident("garbage"), Path("."), "warn") == ["unstamped"]


def test_dirty_binary(checkout):
    problems = R.check_provenance(ident(version_line(dirty="true")), Path("."), "warn")
    assert len(problems) == 1 and "dirty=true" in problems[0]


def test_no_git_is_a_problem(monkeypatch):
    monkeypatch.setattr(R, "checkout_tree", lambda root: None)
    assert R.check_provenance(ident(version_line()), Path("."), "warn") == ["cannot determine checkout tree"]


def test_policy_off_skips_the_check(monkeypatch):
    monkeypatch.setattr(R, "checkout_tree", lambda root: TREE_B)
    assert R.check_provenance(ident(version_line()), Path("."), "off") == []


# ---- policy

def test_policy_defaults_to_warn_then_env_then_option(monkeypatch):
    assert R.resolve_policy(None) == "warn"
    monkeypatch.setenv("INDOORO_REPLAY_PROVENANCE", "require")
    assert R.resolve_policy(None) == "require"
    assert R.resolve_policy("off") == "off"


def test_invalid_policy_names_the_allowed_values(monkeypatch):
    monkeypatch.setenv("INDOORO_REPLAY_PROVENANCE", "strict")
    with pytest.raises(R.ReplayUsageError) as e:
        R.resolve_policy(None)
    for word in ("warn", "require", "off", "strict"):
        assert word in str(e.value)
    with pytest.raises(R.ReplayUsageError):
        R.resolve_policy("strict")
    assert R.PROVENANCE_POLICIES == ("warn", "require", "off")


def test_verify_warn_prints_and_records(tmp_path, stub_bin, monkeypatch, capsys, checkout):
    monkeypatch.setenv("STUB_VERSION_LINE", version_line(tree=TREE_B))
    prov = R.verify(Path(stub_bin), "warn")
    assert "warning: replay binary provenance: tree mismatch" in capsys.readouterr().err
    assert prov["tree"] == TREE_B and prov["checkoutTree"] == TREE_A and prov["policy"] == "warn" and len(prov["problems"]) == 1


def test_verify_require_raises_before_anything_else(stub_bin, monkeypatch, checkout):
    monkeypatch.setenv("STUB_VERSION_LINE", version_line(tree=TREE_B))
    with pytest.raises(R.ReplayUsageError) as e:
        R.verify(Path(stub_bin), "require")
    assert TREE_A in str(e.value) and TREE_B in str(e.value)


def test_verify_match_under_require(stub_bin, monkeypatch, checkout):
    monkeypatch.setenv("STUB_VERSION_LINE", version_line())
    prov = R.verify(Path(stub_bin), "require")
    assert prov["problems"] == [] and prov["dirty"] == "false" and prov["platform"] == "linux"


def test_verify_old_binary(stub_bin, monkeypatch, capsys, checkout):
    monkeypatch.delenv("STUB_VERSION_LINE", raising=False)
    assert R.verify(Path(stub_bin), "warn") is None
    assert "unstamped" in capsys.readouterr().err
    with pytest.raises(R.ReplayUsageError) as e:
        R.verify(Path(stub_bin), "require")
    assert "unstamped" in str(e.value)


def test_verify_off_records_without_checking(stub_bin, monkeypatch, capsys, checkout):
    monkeypatch.setenv("STUB_VERSION_LINE", version_line(tree=TREE_B, dirty="true"))
    prov = R.verify(Path(stub_bin), "off")
    assert capsys.readouterr().err == "" and prov["problems"] == [] and prov["policy"] == "off" and prov["tree"] == TREE_B


def test_identity_keeps_its_three_keys_and_the_raw_line(stub_bin, monkeypatch):
    monkeypatch.setenv("STUB_VERSION_LINE", version_line())
    i = R.identity(Path(stub_bin))
    assert set(i) == {"binary", "version", "sha256"} and i["version"] == version_line()
    assert R.attach_provenance(i, {"tree": TREE_A})["provenance"] == {"tree": TREE_A} and "provenance" not in i


def test_report_line_wording():
    assert "unstamped" in R.provenance_line({"tree": "unstamped", "problems": ["unstamped"]})
    assert "MISMATCH" in R.provenance_line({"tree": TREE_B, "checkoutTree": TREE_A, "problems": ["tree mismatch: x"]})
    assert "matches checkout" in R.provenance_line({"tree": TREE_A, "checkoutTree": TREE_A, "problems": []})
    assert "not reported" in R.provenance_line(None)


# ---- real git checkout

@pytest.mark.skipif(shutil.which("git") is None, reason="git not installed")
def test_checkout_tree_matches_git(tmp_path):
    repo = tmp_path / "r"
    pkg = repo / "swift" / "indooro-EinkaeuferFinal" / "Packages" / "IndooroKit"
    pkg.mkdir(parents=True)
    (pkg / "a.txt").write_text("x")
    env = {"GIT_AUTHOR_NAME": "t", "GIT_AUTHOR_EMAIL": "t@t", "GIT_COMMITTER_NAME": "t", "GIT_COMMITTER_EMAIL": "t@t", "PATH": "/usr/bin:/bin"}
    for cmd in (["init", "-q"], ["add", "."], ["-c", "commit.gpgsign=false", "commit", "-qm", "x"]):
        subprocess.run(["git", "-C", str(repo), *cmd], check=True, env=env, capture_output=True)
    want = subprocess.run(["git", "-C", str(repo), "rev-parse", "HEAD:swift/indooro-EinkaeuferFinal/Packages/IndooroKit"],
                          check=True, capture_output=True, text=True).stdout.strip()
    assert R.checkout_tree(repo) == want
