"""Safe extraction (spec: Downloads are restricted, verified and safe to extract). Archives are built in the test."""
from __future__ import annotations

import io
import stat
import zipfile

import pytest

from indooro_sim.datasets import DatasetError, extract as ex


def make_zip(path, members, symlink=None):
    with zipfile.ZipFile(path, "w") as zf:
        for name, data in members.items():
            zf.writestr(name, data)
        if symlink:
            zi = zipfile.ZipInfo(symlink[0])
            zi.external_attr = (stat.S_IFLNK | 0o777) << 16
            zf.writestr(zi, symlink[1])
    return path


def test_zip_slip_is_refused_and_nothing_is_written(tmp_path):
    """Scenario: member ../../evil.csv."""
    z = make_zip(tmp_path / "a.zip", {"ok.csv": "1", "../../evil.csv": "x"})
    target = tmp_path / "t" / "deep"
    with pytest.raises(DatasetError) as e:
        ex.extract_archive(z, target)
    assert e.value.exit_code == 3 and e.value.code == "E_UNSAFE_ARCHIVE"
    assert not (tmp_path / "evil.csv").exists() and not (tmp_path / "t" / "evil.csv").exists()
    assert not any(p.is_file() for p in target.rglob("*")), "refused archives leave no file behind"


@pytest.mark.parametrize("name", ["/abs.csv", "\\win.csv", "C:/x.csv", "a/../../b.csv"])
def test_absolute_and_dotdot_names_are_refused(tmp_path, name):
    with zipfile.ZipFile(io.BytesIO(), "w") as zf:
        zf.writestr(zipfile.ZipInfo(name), "x")
        with pytest.raises(DatasetError) as e:
            ex.select(zf, None, tmp_path)
    assert e.value.exit_code == 3


def test_symlink_member_is_refused(tmp_path):
    z = make_zip(tmp_path / "a.zip", {"ok.csv": "1"}, symlink=("link", "/etc/passwd"))
    with pytest.raises(DatasetError, match="symbolic link"):
        ex.extract_archive(z, tmp_path / "t")


def test_member_count_and_total_size_caps(tmp_path):
    z = make_zip(tmp_path / "a.zip", {f"f{i}.csv": "1" for i in range(5)})
    with pytest.raises(DatasetError, match="members"):
        ex.extract_archive(z, tmp_path / "t1", max_members=4)
    z2 = make_zip(tmp_path / "b.zip", {"big.csv": "x" * 1000})
    with pytest.raises(DatasetError, match="bytes"):
        ex.extract_archive(z2, tmp_path / "t2", max_total=999)


def test_plain_archive_extracts_and_hashes(tmp_path):
    z = make_zip(tmp_path / "a.zip", {"d/x.csv": "1,2\n", "y.txt": "hello"})
    hashes = ex.extract_archive(z, tmp_path / "t")
    assert (tmp_path / "t" / "d" / "x.csv").read_text() == "1,2\n" and set(hashes) == {"d/x.csv", "y.txt"}
    assert ex.content_manifest(tmp_path / "t") == ex.content_manifest(tmp_path / "t")


def test_content_manifest_ignores_the_download_dir_and_sees_changes(tmp_path):
    (tmp_path / "a.csv").write_text("1")
    m1 = ex.content_manifest(tmp_path)
    (tmp_path / "_download").mkdir()
    (tmp_path / "_download" / "z.zip").write_bytes(b"zz")
    assert ex.content_manifest(tmp_path) == m1
    (tmp_path / "a.csv").write_text("2")
    assert ex.content_manifest(tmp_path) != m1
