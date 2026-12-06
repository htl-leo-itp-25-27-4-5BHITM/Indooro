"""Fetch and verify with a local HTTP server and archives built in the test (no external host is ever contacted)."""
from __future__ import annotations

import copy
import hashlib
import io
import json
import zipfile
from pathlib import Path

import pytest

from dataset_support import _no_network, server  # noqa: F401  (fixtures: loopback only)
from indooro_sim.datasets import DatasetError, extract as ex, fetch as fe, registry


def zip_bytes(members: dict) -> bytes:
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w", zipfile.ZIP_DEFLATED) as zf:
        for n, d in members.items():
            zf.writestr(n, d)
    return buf.getvalue()


def policy():
    return fe.Policy(allowed_hosts=("127.0.0.1",), schemes=("http",))


def pinned_entry(url: str, body: bytes, members: dict, kind="archive", extra=None):
    """A registry-shaped entry for a synthetic archive; pins are computed from the test's own bytes."""
    entry = copy.deepcopy(registry.get("uji-ble-db"))
    entry["approxBytes"] = len(body)
    entry["downloads"] = [{"url": url, "kind": kind, "file": "synthetic.zip", "bytes": len(body),
                           "sha256": hashlib.sha256(body).hexdigest(), "md5": hashlib.md5(body).hexdigest(), **(extra or {})}]
    return entry


def seal(entry, root: Path):
    """Pin the content manifest and the licence file the way a human does after the first controlled download."""
    entry["contentManifestSha256"] = ex.content_manifest(root)
    lf = entry["licence"]["archiveLicenceFile"]
    entry["licence"]["archiveLicenceFileSha256"] = ex.file_sha256(root / lf)
    return entry


MEMBERS = {"Readme.txt": "licence text (synthetic test fixture)", "data/rss/lib_rss.csv": "1,2\n"}


def make(server, members=MEMBERS, **opt):
    body = zip_bytes(members)
    server.routes["/a.zip"] = (body, opt)
    return pinned_entry(server.url("/a.zip"), body, members), body


def test_fetch_downloads_extracts_and_verifies(server, tmp_path):
    entry, body = make(server)
    root = tmp_path / "uji-ble-db"
    # first controlled download: unpinned content manifest, archive pins known
    entry["contentManifestSha256"] = None
    entry["licence"]["archiveLicenceFileSha256"] = None
    with pytest.raises(DatasetError) as e:
        fe.fetch(entry, root, policy=policy())
    assert e.value.code == "E_CHECKSUM_UNPINNED" and e.value.exit_code == 3
    proposal = fe.fetch(entry, root, policy=policy(), first_download=True)
    assert proposal["contentManifestSha256"] and proposal["archiveLicenceFileSha256"] and proposal["downloads"][0]["bytes"] == len(body)
    seal(entry, root)
    info = fe.verify(entry, root)
    assert info["pinned"] and info["warnings"] == []
    assert (root / "data" / "rss" / "lib_rss.csv").read_text() == "1,2\n"


def test_checksum_mismatch_deletes_the_file_and_extracts_nothing(server, tmp_path):
    """Scenario: SHA-256 differs from the registry."""
    entry, body = make(server)
    entry["downloads"][0]["sha256"] = "0" * 64
    root = tmp_path / "t"
    with pytest.raises(DatasetError) as e:
        fe.download_file(entry["downloads"][0]["url"], root / "a.zip", expected_bytes=len(body), sha256="0" * 64, md5=None, policy=policy())
    assert e.value.exit_code == 3 and e.value.code == "E_CHECKSUM_MISMATCH"
    assert not (root / "a.zip").exists() and not (root / "a.zip.part").exists()


def test_md5_mismatch_is_also_refused(server, tmp_path):
    entry, body = make(server)
    d = entry["downloads"][0]
    with pytest.raises(DatasetError) as e:
        fe.download_file(d["url"], tmp_path / "a.zip", expected_bytes=len(body), sha256=d["sha256"], md5="1" * 32, policy=policy())
    assert e.value.code == "E_CHECKSUM_MISMATCH"


def test_oversized_download_is_aborted(server, tmp_path):
    entry, body = make(server, announce=len(zip_bytes(MEMBERS)) * 5)
    d = entry["downloads"][0]
    with pytest.raises(DatasetError) as e:
        fe.download_file(d["url"], tmp_path / "a.zip", expected_bytes=len(body), sha256=d["sha256"], md5=None, policy=policy())
    assert e.value.code == "E_TOO_LARGE" and e.value.exit_code == 3
    assert not (tmp_path / "a.zip").exists()


def test_redirect_to_a_foreign_host_is_refused_without_requesting_it(server, tmp_path):
    """Scenario: redirect to http://example.org/data.zip (the socket guard would fail the test on any request)."""
    server.routes["/r.zip"] = (b"", {"redirect": "http://example.org/data.zip"})
    with pytest.raises(DatasetError) as e:
        fe.download_file(server.url("/r.zip"), tmp_path / "a.zip", expected_bytes=10, sha256="0" * 64, md5=None, policy=policy())
    assert e.value.code == "E_HOST_NOT_ALLOWED" and e.value.exit_code == 3


def test_default_policy_allows_only_https_on_the_two_hosts():
    p = fe.Policy()
    p.check("https://zenodo.org/api/records/1/files/x/content")
    p.check("https://archive.ics.uci.edu/static/public/435/x.zip")
    for bad in ("http://zenodo.org/x", "https://example.org/x", "https://zenodo.org.evil.example/x", "https://u:p@zenodo.org/x", "ftp://zenodo.org/x"):
        with pytest.raises(DatasetError) as e:
            p.check(bad)
        assert e.value.exit_code == 3


def test_target_must_be_empty_unless_resume(server, tmp_path):
    entry, _ = make(server)
    root = tmp_path / "t"
    root.mkdir()
    (root / "old.txt").write_text("x")
    with pytest.raises(DatasetError) as e:
        fe.fetch(entry, root, policy=policy(), first_download=True)
    assert e.value.code == "E_TARGET_NOT_EMPTY" and e.value.exit_code == 2


def test_resume_continues_a_partial_file_with_a_range_request(server, tmp_path):
    entry, body = make(server)
    d = entry["downloads"][0]
    dest = tmp_path / "a.zip"
    (tmp_path / "a.zip.part").write_bytes(body[:20])
    got = fe.download_file(d["url"], dest, expected_bytes=len(body), sha256=d["sha256"], md5=d["md5"], policy=policy(), resume=True)
    assert got["sha256"] == d["sha256"] and dest.read_bytes() == body
    assert server.requests[-1][1] == "bytes=20-"


def test_unpinned_download_is_refused(server, tmp_path):
    entry, _ = make(server)
    with pytest.raises(DatasetError) as e:
        fe.download_file(entry["downloads"][0]["url"], tmp_path / "a.zip", expected_bytes=None, sha256=None, md5=None, policy=policy())
    assert e.value.code == "E_CHECKSUM_UNPINNED"


def test_verify_detects_changed_licence_file_changed_data_and_missing_pins(server, tmp_path):
    entry, _ = make(server)
    root = tmp_path / "uji-ble-db"
    fe.fetch(entry, root, policy=policy(), first_download=True)
    seal(entry, root)
    fe.verify(entry, root)
    (root / "Readme.txt").write_text("changed licence")
    with pytest.raises(DatasetError) as e:
        fe.verify(entry, root)
    assert e.value.exit_code == 3 and e.value.code == "E_LICENCE_CHANGED" and "licence file" in str(e.value)
    (root / "Readme.txt").write_text(MEMBERS["Readme.txt"])
    (root / "data" / "rss" / "lib_rss.csv").write_text("9,9\n")
    with pytest.raises(DatasetError) as e:
        fe.verify(entry, root)
    assert e.value.code == "E_CHECKSUM_MISMATCH"
    (root / "data" / "rss" / "lib_rss.csv").write_text("1,2\n")
    (root / "_download" / "synthetic.zip").write_bytes(b"tampered")
    with pytest.raises(DatasetError) as e:
        fe.verify(entry, root)
    assert e.value.code == "E_CHECKSUM_MISMATCH"
    (root / "_download" / "synthetic.zip").unlink()
    unpinned = copy.deepcopy(entry)
    unpinned["contentManifestSha256"] = None
    with pytest.raises(DatasetError) as e:
        fe.verify(unpinned, root)
    assert e.value.code == "E_CHECKSUM_UNPINNED"
    assert "W_CHECKSUM_UNPINNED" in fe.verify(unpinned, root, allow_unpinned=True)["warnings"][0]


def test_verify_of_a_missing_directory_exits_2(tmp_path):
    with pytest.raises(DatasetError) as e:
        fe.verify(registry.get("uji-ble-db"), tmp_path / "nothing")
    assert e.value.exit_code == 2 and e.value.code == "E_NOT_FETCHED"


PASCACIO_MEMBERS = {
    "Processed-Data/Subset-A/Office/Config01/ReceiverDev01/MeasurementsBLE.csv": "1,0.0,-70,8,1,1,0\n" * 50,
    "Processed-Data/Subset-A/Office/Config01/ReceiverDev02/MeasurementsBLE.csv": "1,0.0,-71,8,1,1,0\n" * 50,
    "Processed-Data/Subset-B/Other/data.csv": "x" * 5000,
    "Code/Readme.txt": "licence text (synthetic test fixture)",
    "Code/script.m": "% never executed",
    "Raw-Data/big.bin": "y" * 200000,
}


def test_partial_pascacio_extraction_reads_only_wanted_members_by_range(server, tmp_path):
    """Scenario: zip with range support; only Subset-A members and the licence file are written, CRC-32 checked."""
    body = zip_bytes(PASCACIO_MEMBERS)
    server.routes["/p.zip"] = (body, {})
    dl = {"url": server.url("/p.zip"), "kind": "zip-range", "file": "p.zip", "members": ["Processed-Data/Subset-A/", "Code/Readme.txt"],
          "bytes": None, "sha256": None, "md5": None}
    root = tmp_path / "pascacio-ble-range"
    hashes = fe.fetch_range_members(dl, root, policy())
    written = sorted(p.relative_to(root).as_posix() for p in root.rglob("*") if p.is_file())
    assert written == ["Code/Readme.txt", "Processed-Data/Subset-A/Office/Config01/ReceiverDev01/MeasurementsBLE.csv",
                       "Processed-Data/Subset-A/Office/Config01/ReceiverDev02/MeasurementsBLE.csv"]
    assert set(hashes) == set(written)
    assert all(rng is not None for _, rng in server.requests), "the archive was never requested without a Range header"
    assert sum(1 for _ in server.requests) < 20


def test_pascacio_crc_mismatch_is_refused(server, tmp_path):
    # stored (not deflated) members, so that flipping a payload byte breaks the CRC-32 and nothing else
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w", zipfile.ZIP_STORED) as zf:
        zf.writestr("Processed-Data/Subset-A/a/MeasurementsBLE.csv", "Q" * 400)
        zf.writestr("Code/Readme.txt", "licence")
    body = bytearray(buf.getvalue())
    body[body.find(b"Q" * 50) + 3] ^= 0x01
    server.routes["/p.zip"] = (bytes(body), {})
    dl = {"url": server.url("/p.zip"), "kind": "zip-range", "file": "p.zip", "members": ["Processed-Data/Subset-A/", "Code/Readme.txt"]}
    with pytest.raises(DatasetError) as e:
        fe.fetch_range_members(dl, tmp_path / "t", policy())
    assert e.value.code == "E_CRC" and e.value.exit_code == 3
    assert not (tmp_path / "t" / "Processed-Data" / "Subset-A" / "a" / "MeasurementsBLE.csv").exists()


def test_server_without_range_support_is_refused(server, tmp_path):
    server.routes["/p.zip"] = (zip_bytes(PASCACIO_MEMBERS), {"ranges": False})
    dl = {"url": server.url("/p.zip"), "kind": "zip-range", "file": "p.zip", "members": ["Code/"]}
    with pytest.raises(DatasetError) as e:
        fe.fetch_range_members(dl, tmp_path / "t", policy())
    assert e.value.code == "E_RANGE_UNSUPPORTED"
