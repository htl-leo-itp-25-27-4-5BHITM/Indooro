"""`simlab benchmark html`: exit codes, atomic write, escaping of --title (task 4.3)."""
from __future__ import annotations

import copy

from indooro_sim import cli
from indooro_sim.bench.htmlreport import page

from .conftest import FIX, audit_failed, bad_schema, mixed, write

RESULT = FIX / "result-simulated.json"


def run(*args) -> int:
    return cli.main(["benchmark", "html", *[str(a) for a in args]])


def test_valid_result_twice_is_byte_identical(tmp_path, capsys):
    a, b = tmp_path / "a.html", tmp_path / "b.html"
    assert run("--result", RESULT, "--out", a) == 0 and run("--result", RESULT, "--out", b) == 0
    assert a.read_bytes() == b.read_bytes() and a.stat().st_size > 1000
    assert "written to" in capsys.readouterr().out
    assert not list(tmp_path.glob("*.tmp"))


def test_unknown_schema_exit_2_without_file(tmp_path, sim, capsys):
    out = tmp_path / "r.html"
    assert run("--result", write(tmp_path / "x.json", bad_schema(sim)), "--out", out) == 2
    assert "indooro-benchmark-result/2" in capsys.readouterr().err and not out.exists()


def test_mixed_origins_exit_2(tmp_path, sim, capsys):
    out = tmp_path / "r.html"
    assert run("--result", write(tmp_path / "x.json", mixed(sim)), "--out", out) == 2
    assert "mixed origins" in capsys.readouterr().err and not out.exists()


def test_unreadable_result_and_bad_run_json(tmp_path, capsys):
    out = tmp_path / "r.html"
    assert run("--result", tmp_path / "none.json", "--out", out) == 2
    (tmp_path / "run.json").write_text("{", encoding="utf-8")
    assert run("--result", RESULT, "--run-json", tmp_path / "run.json", "--out", out) == 2 and not out.exists()


def test_failed_audit_still_exit_0(tmp_path, sim):
    out = tmp_path / "r.html"
    assert run("--result", write(tmp_path / "x.json", audit_failed(sim)), "--out", out) == 0
    assert "AUDIT FAILED" in out.read_text(encoding="utf-8")


def test_with_replay_dir_and_run_json(tmp_path, kept):
    corpus, result_path, keep, _ = kept
    info = write(tmp_path / "run.json", {"schema": "indooro-benchmark-run/1", "wallSeconds": 1.5, "recordings": 6, "jobs": 1})
    out = tmp_path / "r.html"
    assert run("--result", result_path, "--replay-dir", keep, "--run-json", info, "--corpus", corpus, "--out", out) == 0
    html = out.read_text(encoding="utf-8")
    assert 'id="f2a-cdf"' in html and "1.5 s" in html


def test_inconsistent_replay_dir_exit_2(tmp_path, kept, capsys):
    corpus, result_path, keep, result = kept
    result = copy.deepcopy(result)
    result["cells"][0]["runs"][0]["metrics"]["failureRate"] = 0.9
    bad = write(tmp_path / "bad.json", result)
    out = tmp_path / "r.html"
    assert run("--result", bad, "--replay-dir", keep, "--corpus", corpus, "--out", out) == 2
    assert "smoke__demo-supermarket__" in capsys.readouterr().err and not out.exists()


def test_self_check_failure_exit_3_and_no_file(tmp_path, monkeypatch, capsys):
    monkeypatch.setattr(page.P, "check_provenance", lambda *a, **k: ["<table> without data-origin"])
    out = tmp_path / "r.html"
    assert run("--result", RESULT, "--out", out) == 3
    assert "self-check" in capsys.readouterr().err and not out.exists()


def test_title_is_escaped(tmp_path):
    out = tmp_path / "r.html"
    assert run("--result", RESULT, "--out", out, "--title", '<script>"x"</script>') == 0
    html = out.read_text(encoding="utf-8")
    assert "<script" not in html and "&lt;script&gt;" in html


def test_help_lists_html(capsys):
    assert cli.main(["benchmark", "html", "--help"]) == 0
    assert "--replay-dir" in capsys.readouterr().out
