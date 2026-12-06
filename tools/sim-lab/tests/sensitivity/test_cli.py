"""CLI surface (task 4.1): help, exit codes 0/2/3, list, validate on committed and invalid files."""
from __future__ import annotations

from pathlib import Path

import pytest

from indooro_sim import cli

from .conftest import run_cli, tiny_doc, write_study

STUDIES = Path(__file__).resolve().parents[2] / "studies"
IDS = {"density", "tx-power", "adv-interval", "noise", "overview", "density-x-txpower"}


def test_group_help_lists_the_four_subcommands(capsys):
    with pytest.raises(SystemExit):
        cli.build_parser().parse_args(["sensitivity", "--help"])
    out = capsys.readouterr().out
    for sub in ("list", "validate", "run", "report"):
        assert sub in out


def test_run_help_lists_the_options(capsys):
    with pytest.raises(SystemExit):
        cli.build_parser().parse_args(["sensitivity", "run", "--help"])
    out = capsys.readouterr().out
    for opt in ("--out", "--replay-bin", "--no-replay", "--strategy", "--jobs", "--max-runs", "--keep-going"):
        assert opt in out


def test_list_shows_the_committed_studies(capsys):
    assert cli.main(["sensitivity", "list"]) == 0
    out = capsys.readouterr().out
    assert IDS <= {line.split("\t")[0] for line in out.splitlines()}


def test_validate_committed_studies_exits_0(capsys):
    assert cli.main(["sensitivity", "validate", *map(str, sorted(STUDIES.glob("*.json")))]) == 0


def test_validate_every_invalid_sample_exits_2():
    for p in sorted((STUDIES / "schema" / "samples" / "invalid").glob("*.json")):
        assert cli.main(["sensitivity", "validate", str(p)]) == 2, p.name


def test_missing_subcommand_is_exit_2():
    assert cli.main(["sensitivity"]) == 2


def test_run_exit_codes(tmp_path, stub_bin):
    study = write_study(tmp_path, tiny_doc(seeds=[2001]))
    assert run_cli("sensitivity", "run", study, "--replay-bin", stub_bin, "--out", tmp_path / "o", "--work", tmp_path / "w", "--resamples", 50) == 0
    bad = write_study(tmp_path, tiny_doc(seeds=[5]), "bad.json")
    assert run_cli("sensitivity", "run", bad, "--no-replay", "--out", tmp_path / "o2") == 2
    assert not (tmp_path / "o2" / "result.json").exists()


def test_other_commands_still_work(capsys):
    assert cli.main(["describe", "scenarios"]) == 0
