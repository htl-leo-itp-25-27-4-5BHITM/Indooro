"""Command line: exit codes, output confinement, describe, check, independence of the benchmark package (task 4.1)."""
from __future__ import annotations

import copy
import hashlib
import json
import subprocess
import sys

import pytest

from indooro_sim import cli
from indooro_sim.storegen import archetype as A

from .conftest import DEMO_LAYOUT, SAMPLES, read_json
from .test_validate import base


def run(*argv):
    return cli.main(["storegen", *argv])


def tree(path):
    return sorted(str(p.relative_to(path)) for p in path.rglob("*") if p.is_file())


def test_generate_writes_exactly_two_files(tmp_path, capsys):
    out = tmp_path / "o"
    assert run("generate", "--archetype", "supermarket", "--seed", "1", "--out", str(out)) == 0
    assert tree(out) == ["supermarket-seed1.layout.json", "supermarket-seed1.storegen.json"]
    stdout = capsys.readouterr().out
    assert "SYNTHETIC store layout: generated, not measured, not a real store" in stdout


def test_generate_twice_equal_hash(tmp_path):
    for d in ("a", "b"):
        assert run("generate", "--archetype", "supermarket", "--seed", "7", "--out", str(tmp_path / d)) == 0
    for name in ("supermarket-seed7.layout.json", "supermarket-seed7.storegen.json"):
        h = [hashlib.sha256((tmp_path / d / name).read_bytes()).hexdigest() for d in ("a", "b")]
        assert h[0] == h[1]


def test_unknown_archetype_lists_ids(tmp_path, capsys):
    assert run("generate", "--archetype", "unknown", "--seed", "1", "--out", str(tmp_path / "o")) == 2
    err = capsys.readouterr().err
    for aid in A.ARCHETYPE_IDS:
        assert aid in err
    assert not (tmp_path / "o").exists()


def test_unknown_key_in_archetype_file(tmp_path, capsys):
    f = tmp_path / "bad.json"
    f.write_text(json.dumps(read_json(SAMPLES / "invalid" / "unknown-key.json")))
    assert run("generate", "--archetype", str(f), "--seed", "1", "--out", str(tmp_path / "o")) == 2
    assert "shelfColor" in capsys.readouterr().err and not (tmp_path / "o").exists()


def test_archetype_file_path_works(tmp_path):
    f = tmp_path / "mine.json"
    f.write_text(json.dumps(read_json(SAMPLES / "valid" / "small-parallel.json")))
    assert run("generate", "--archetype", str(f), "--seed", "2", "--out", str(tmp_path / "o")) == 0
    assert (tmp_path / "o" / "sample-small-seed2.layout.json").is_file()


def test_no_fit_exits_3_and_writes_nothing(tmp_path, capsys):
    doc = A.load("convenience")
    doc["size"] = {"widthM": [4, 4], "heightM": [4, 4]}
    f = tmp_path / "tiny.json"
    f.write_text(json.dumps(doc))
    assert run("generate", "--archetype", str(f), "--seed", "1", "--out", str(tmp_path / "o")) == 3
    assert "E_STOREGEN_NO_FIT" in capsys.readouterr().err
    assert not (tmp_path / "o").exists() or tree(tmp_path / "o") == []


def test_negative_seed_and_argument_errors(tmp_path):
    assert run("generate", "--archetype", "supermarket", "--seed", "-1", "--out", str(tmp_path / "o")) == 2
    assert cli.main(["storegen", "generate", "--seed", "1"]) == 2     # argparse error
    assert run("family", "--archetype", "supermarket", "--count", "0", "--out", str(tmp_path / "o")) == 2


def test_family_writes_only_inside_out_and_is_repeatable(tmp_path):
    args = ["family", "--archetype", "supermarket", "--archetype", "discounter", "--count", "4", "--base-seed", "100"]
    assert run(*args, "--out", str(tmp_path / "A")) == 0
    assert run(*args, "--out", str(tmp_path / "B")) == 0
    names = tree(tmp_path / "A")
    assert names == tree(tmp_path / "B")
    assert sum(n.startswith("family-") for n in names) == 1 and len(names) == 4 * 2 + 1
    for n in names:
        assert (tmp_path / "A" / n).read_bytes() == (tmp_path / "B" / n).read_bytes()
    assert tree(tmp_path) == sorted(["A/" + n for n in names] + ["B/" + n for n in names])


def test_family_exhaustion_exit_4(tmp_path, capsys):
    assert run("family", "--archetype", "supermarket", "--count", "3", "--min-distance", "1.0", "--max-tries", "10",
               "--out", str(tmp_path / "o")) == 4
    assert "E_FAMILY_EXHAUSTED" in capsys.readouterr().err
    assert not (tmp_path / "o").exists()


def test_family_prints_label(tmp_path, capsys):
    run("family", "--archetype", "convenience", "--count", "2", "--out", str(tmp_path / "o"))
    assert "not measured" in capsys.readouterr().out


def test_describe_archetypes(capsys):
    assert run("describe", "archetypes") == 0
    rows = json.loads(capsys.readouterr().out)
    assert [r["id"] for r in rows] == sorted(A.ARCHETYPE_IDS)
    assert {r["id"]: r["origin"] for r in rows}["supermarket"] == "demo-layout"
    assert run("describe", "archetypes", "--markdown") == 0
    assert "| `supermarket` | demo-layout" in capsys.readouterr().out


def test_describe_limits_and_schema(capsys):
    assert run("describe", "limits") == 0
    out = json.loads(capsys.readouterr().out)
    assert any("not measured from any real store" in line for line in out["limits"])
    assert run("describe", "schema") == 0
    assert json.loads(capsys.readouterr().out)["title"] == "indooro-storegen-archetype/1"
    assert run("describe", "schema", "--schema", "family") == 0
    assert json.loads(capsys.readouterr().out)["title"] == "indooro-storegen-family/1"


def test_check_demo_layout_without_archetype(capsys):
    assert run("check", "--no-archetype", str(DEMO_LAYOUT)) == 0
    row = json.loads(capsys.readouterr().out)
    assert row["ok"] is True and row["fingerprint"]["shelfCount"] == 48 and row["archetype"] is None


def test_check_duplicate_category_exit_3(tmp_path, capsys):
    lay = base()
    lay["elements"][1]["category"] = "501/1"
    f = tmp_path / "dup.layout.json"
    f.write_text(json.dumps(lay))
    assert run("check", str(f)) == 3
    cap = capsys.readouterr()
    assert "E_BACKEND_RULE" in cap.err and "9100000001" in cap.err and "9100000002" in cap.err


def test_check_overlap_exit_3(tmp_path, capsys):
    lay = base()
    lay["elements"][1]["x"] = 4
    f = tmp_path / "ov.json"
    f.write_text(json.dumps(lay))
    assert run("check", str(f)) == 3
    assert "E_OVERLAP" in capsys.readouterr().err


def test_check_generated_files_use_the_sidecar_archetype(tmp_path, capsys):
    run("generate", "--archetype", "convenience", "--seed", "3", "--out", str(tmp_path))
    capsys.readouterr()
    assert run("check", str(tmp_path / "convenience-seed3.layout.json")) == 0
    assert json.loads(capsys.readouterr().out)["archetype"] == "convenience"
    # the same file fails against another archetype's ranges
    assert run("check", "--archetype", "large-store", str(tmp_path / "convenience-seed3.layout.json")) == 3


def test_check_unreadable_file_exit_2(tmp_path):
    assert run("check", str(tmp_path / "missing.json")) == 2


def test_works_without_the_benchmark_package(tmp_path):
    """A stub import hook makes `indooro_sim.bench` unimportable; storegen must not need it."""
    code = (
        "import sys\n"
        "class Block:\n"
        "    def find_spec(self, name, path=None, target=None):\n"
        "        if name == 'indooro_sim.bench' or name.startswith('indooro_sim.bench.'):\n"
        "            raise ImportError('blocked: ' + name)\n"
        "sys.meta_path.insert(0, Block())\n"
        "from indooro_sim import cli\n"
        "sys.exit(cli.main(['storegen', 'describe', 'archetypes']))\n"
    )
    r = subprocess.run([sys.executable, "-I", "-c", code], capture_output=True, text=True, timeout=60)
    assert r.returncode == 0, r.stderr
    assert "supermarket" in r.stdout


def test_no_module_imports_the_benchmark_package():
    import ast
    import pathlib
    root = pathlib.Path(__file__).resolve().parents[2] / "indooro_sim" / "storegen"
    for p in root.glob("*.py"):
        for node in ast.walk(ast.parse(p.read_text(encoding="utf-8"))):
            names = []
            if isinstance(node, ast.Import):
                names = [a.name for a in node.names]
            elif isinstance(node, ast.ImportFrom):
                names = [(node.module or "")] + [a.name for a in node.names]
            assert not any("bench" in n.split(".") for n in names), (p.name, names)
