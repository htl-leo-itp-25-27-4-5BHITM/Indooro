"""`simlab layoutgen` (design D5): determinism, geometry ranges, rejection of an unreachable shelf."""
from __future__ import annotations

import json

import pytest

from indooro_sim import cli, spatial
from indooro_sim.bench import layoutgen as L


def gen(seed=9001, aisles=6, aw=2, depth=(3, 5), cross=1, size=(44, 52), **kw):
    return L.generate_valid(seed, aisles, aw, depth, cross, size, **kw)


def test_same_arguments_give_byte_identical_files(tmp_path):
    args = ["layoutgen", "--seed", "9001", "--aisles", "6", "--size", "44x52"]
    assert cli.main(args + ["--out", str(tmp_path / "a.json")]) == 0
    assert cli.main(args + ["--out", str(tmp_path / "b.json")]) == 0
    assert (tmp_path / "a.json").read_bytes() == (tmp_path / "b.json").read_bytes()
    assert cli.main(["layoutgen", "--seed", "9002", "--aisles", "6", "--size", "44x52", "--out", str(tmp_path / "c.json")]) == 0
    assert (tmp_path / "a.json").read_bytes() != (tmp_path / "c.json").read_bytes()


def test_geometry_ranges_and_aisle_width():
    lay = gen()
    shelves = [e for e in lay["elements"] if e["type"] == "shelf"]
    assert shelves and all(3 <= e["width"] <= 5 for e in shelves)
    assert {e["type"] for e in lay["elements"]} == {"shelf", "checkout", "entrance"}
    assert lay["gridSize"] == {"width": 44, "height": 52}
    xs = sorted({(e["x"], e["x"] + e["width"]) for e in shelves})
    gaps = {b0 - a1 for (a0, a1), (b0, b1) in zip(xs, xs[1:])}
    assert gaps == {2}                                   # 2 m aisles between the shelf columns
    narrow = gen(9002, 7, 1.6, size=(42, 50))
    nx = sorted({(e["x"], e["x"] + e["width"]) for e in narrow["elements"] if e["type"] == "shelf"})
    assert {b0 - a1 for (a0, a1), (b0, b1) in zip(nx, nx[1:])} == {1}   # 1.6 m is floored to the 1 m raster


def test_cross_aisles_split_the_blocks():
    one = gen(cross=1)
    two = gen(cross=2)
    count = lambda lay: len([e for e in lay["elements"] if e["type"] == "shelf" and e["x"] == 1])
    assert count(two) == count(one) + 1


def test_result_is_valid_in_the_spatial_model():
    lay = gen()
    assert L.unreachable_shelves(lay) == []
    model = spatial.build(lay)
    assert model.cols == 44 and len(model.model["aisles"]) > 6


def test_enclosed_shelf_is_rejected_and_named(tmp_path, capsys):
    rc = cli.main(["layoutgen", "--seed", "1", "--aisles", "3", "--size", "30x40", "--enclose-shelf",
                   "--out", str(tmp_path / "x.json")])
    err = capsys.readouterr().err
    assert rc == 3 and "unreachable" in err and "Regal" in err
    assert not (tmp_path / "x.json").exists()


@pytest.mark.parametrize("bad", [["--size", "4x4"], ["--size", "abc"], ["--shelf-depth-m", "5-3"], ["--aisles", "0"]])
def test_invalid_parameters_exit_2(tmp_path, bad):
    assert cli.main(["layoutgen", "--seed", "1", "--out", str(tmp_path / "x.json")] + bad) == 2


def test_too_small_size_exit_2(tmp_path):
    assert cli.main(["layoutgen", "--seed", "1", "--aisles", "9", "--size", "20x40", "--out", str(tmp_path / "x.json")]) == 2
