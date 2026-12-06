"""Restricted, verified download (design D2). The only supported way to obtain dataset files.

https only, host allow-list, redirects checked before they are requested, size cap, streaming SHA-256 and MD5,
partial files deleted on a mismatch, Pascacio read by HTTP Range requests (zip central directory) so the 1.42 GB archive
is never downloaded. No test and no other module contacts the network.
"""
from __future__ import annotations

import hashlib
import io
import json
import re
import urllib.error
import urllib.request
import zipfile
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Dict, Optional, Tuple
from urllib.parse import urljoin, urlsplit

from . import DatasetError, EXIT_INTEGRITY, EXIT_INVALID, extract as ex, registry

ALLOWED_HOSTS = ("zenodo.org", "archive.ics.uci.edu")
MAX_REDIRECTS = 5
TIMEOUT_S = 60
BLOCK = 1 << 18


@dataclass(frozen=True)
class Policy:
    allowed_hosts: Tuple[str, ...] = ALLOWED_HOSTS
    schemes: Tuple[str, ...] = ("https",)   # tests use ("http",) with a loopback host
    size_slack: float = 0.01

    def check(self, url: str) -> None:
        u = urlsplit(url)
        if u.scheme not in self.schemes or u.hostname not in self.allowed_hosts or u.username or u.password:
            raise DatasetError("E_HOST_NOT_ALLOWED", f"refusing {u.scheme}://{u.hostname}: only https on "
                               f"{', '.join(self.allowed_hosts)} is allowed", EXIT_INTEGRITY)


class _NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *a, **k):  # redirects are followed by hand, after the policy check
        return None


_OPENER = urllib.request.build_opener(_NoRedirect)


def open_url(url: str, policy: Policy, headers: Optional[Dict[str, str]] = None):
    """GET with manual redirect handling: every Location is checked BEFORE it is requested."""
    for _ in range(MAX_REDIRECTS + 1):
        policy.check(url)
        req = urllib.request.Request(url, headers={"User-Agent": "indooro-sim-lab", **(headers or {})})
        try:
            resp = _OPENER.open(req, timeout=TIMEOUT_S)
        except urllib.error.HTTPError as e:
            if e.code in (301, 302, 303, 307, 308) and e.headers.get("Location"):
                url = urljoin(url, e.headers["Location"])
                continue
            raise DatasetError("E_HTTP", f"HTTP {e.code} for {urlsplit(url).hostname}", EXIT_INTEGRITY)
        except (urllib.error.URLError, OSError) as e:
            raise DatasetError("E_NETWORK", f"cannot reach {urlsplit(url).hostname}: {e}", EXIT_INTEGRITY)
        return resp
    raise DatasetError("E_HTTP", "too many redirects", EXIT_INTEGRITY)


def download_file(url: str, dest: Path, *, expected_bytes: Optional[int], sha256: Optional[str], md5: Optional[str],
                  policy: Policy, resume: bool = False) -> Dict[str, Any]:
    """Stream `url` to `dest`. Returns {bytes, sha256, md5}. Deletes the partial file and raises exit 3 on a mismatch."""
    if expected_bytes is None or sha256 is None:
        raise DatasetError("E_CHECKSUM_UNPINNED", f"no pinned size or SHA-256 for {dest.name}", EXIT_INTEGRITY)
    return _download(url, dest, expected_bytes, sha256, md5, policy, resume)


def _download(url, dest: Path, expected_bytes, sha256, md5, policy: Policy, resume: bool) -> Dict[str, Any]:
    cap = int(expected_bytes * (1 + policy.size_slack)) + 1
    part = dest.with_name(dest.name + ".part")
    dest.parent.mkdir(parents=True, exist_ok=True)
    h256, hmd5 = hashlib.sha256(), hashlib.md5(usedforsecurity=False)
    done = 0
    headers = {}
    if resume and part.exists():
        with open(part, "rb") as f:
            for block in iter(lambda: f.read(BLOCK), b""):
                h256.update(block); hmd5.update(block); done += len(block)
        if done:
            headers["Range"] = f"bytes={done}-"
    else:
        part.unlink(missing_ok=True)
    resp = open_url(url, policy, headers)
    if done and getattr(resp, "status", 200) != 206:   # server ignored the range: start over
        h256, hmd5, done = hashlib.sha256(), hashlib.md5(usedforsecurity=False), 0
        part.unlink(missing_ok=True)
    length = resp.headers.get("Content-Length")
    if length and done + int(length) > cap:
        resp.close()
        raise DatasetError("E_TOO_LARGE", f"{dest.name}: server announces {done + int(length)} bytes, cap {cap}", EXIT_INTEGRITY)
    try:
        with open(part, "ab" if done else "wb") as out:
            while True:
                block = resp.read(BLOCK)
                if not block:
                    break
                done += len(block)
                if done > cap:
                    raise DatasetError("E_TOO_LARGE", f"{dest.name}: more than {cap} bytes received", EXIT_INTEGRITY)
                h256.update(block); hmd5.update(block); out.write(block)
    except DatasetError:
        part.unlink(missing_ok=True)
        raise
    finally:
        resp.close()
    got = {"bytes": done, "sha256": h256.hexdigest(), "md5": hmd5.hexdigest()}
    if got["sha256"] != sha256 or (md5 and got["md5"] != md5) or (expected_bytes and done != expected_bytes):
        part.unlink(missing_ok=True)
        raise DatasetError("E_CHECKSUM_MISMATCH", f"{dest.name}: SHA-256, MD5 or size differs from the registry pin", EXIT_INTEGRITY)
    part.replace(dest)
    return got


class RangeFile(io.RawIOBase):
    """Read-only seekable file over HTTP Range requests (so `zipfile` can read the central directory)."""

    def __init__(self, url: str, policy: Policy):
        self.url, self.policy, self.pos = url, policy, 0
        self._cache: Tuple[int, bytes] = (0, b"")
        resp = open_url(url, policy, {"Range": "bytes=0-0"})
        try:
            if getattr(resp, "status", 200) != 206:
                raise DatasetError("E_RANGE_UNSUPPORTED", "server does not support Range requests", EXIT_INTEGRITY)
            m = re.fullmatch(r"bytes 0-0/(\d+)", resp.headers.get("Content-Range", ""))
            if not m:
                raise DatasetError("E_RANGE_UNSUPPORTED", "no usable Content-Range header", EXIT_INTEGRITY)
            self.size = int(m.group(1))
        finally:
            resp.close()
        self.requests = 1

    def seekable(self): return True
    def readable(self): return True
    def tell(self): return self.pos

    def seek(self, off, whence=io.SEEK_SET):
        self.pos = {io.SEEK_SET: off, io.SEEK_CUR: self.pos + off, io.SEEK_END: self.size + off}[whence]
        return self.pos

    def _fetch(self, start: int, n: int) -> bytes:
        end = min(self.size, start + max(n, BLOCK)) - 1
        resp = open_url(self.url, self.policy, {"Range": f"bytes={start}-{end}"})
        try:
            if getattr(resp, "status", 200) != 206:
                raise DatasetError("E_RANGE_UNSUPPORTED", "server ignored a Range request", EXIT_INTEGRITY)
            data = resp.read()
        finally:
            resp.close()
        self.requests += 1
        return data

    def read(self, n=-1):
        if n is None or n < 0:
            n = self.size - self.pos
        n = max(0, min(n, self.size - self.pos))
        if n == 0:
            return b""
        start, buf = self._cache
        if not (start <= self.pos and self.pos + n <= start + len(buf)):
            buf = self._fetch(self.pos, n)
            self._cache = (self.pos, buf)
            start = self.pos
        out = buf[self.pos - start:self.pos - start + n]
        self.pos += len(out)
        return out

    def readinto(self, b):
        data = self.read(len(b))
        b[:len(data)] = data
        return len(data)


def fetch_range_members(dl: Dict[str, Any], target: Path, policy: Policy) -> Dict[str, str]:
    """Pascacio: only members below `dl.members` prefixes are read and written; CRC-32 is checked per member."""
    rf = RangeFile(dl["url"], policy)
    try:
        with zipfile.ZipFile(rf) as zf:
            chosen = ex.select(zf, dl["members"], target)
            if not any(not i.is_dir() for i in chosen):
                raise DatasetError("E_NO_MEMBERS", "no member below the registered prefixes", EXIT_INTEGRITY)
            return ex.extract(zf, target, dl["members"])
    except zipfile.BadZipFile as e:
        raise DatasetError("E_UNSAFE_ARCHIVE", f"not a readable zip archive: {e}", EXIT_INTEGRITY)


def _licence_check(entry: Dict[str, Any], root: Path) -> None:
    lic = entry["licence"]
    f = lic.get("archiveLicenceFile")
    if not f:
        return
    p = root / f
    if not p.is_file():
        raise DatasetError("E_LICENCE_FILE", f"licence file {f} is missing", EXIT_INTEGRITY)
    if lic.get("archiveLicenceFileSha256") and ex.file_sha256(p) != lic["archiveLicenceFileSha256"]:
        raise DatasetError("E_LICENCE_CHANGED", f"the licence file {f} changed since it was pinned: re-read the licence "
                           "before using the data and update the registry in a reviewed change", EXIT_INTEGRITY)


def verify(entry: Dict[str, Any], root: Path, allow_unpinned: bool = False) -> Dict[str, Any]:
    """Recompute checksums and the licence-file hash against the registry. Raises exit 3 on any mismatch."""
    if not root.is_dir() or not any(root.iterdir()):
        raise DatasetError("E_NOT_FETCHED", f"no data in the dataset directory; run `simlab dataset fetch {entry['id']}`", EXIT_INVALID)
    warnings = []
    missing = registry.pins_missing(entry)
    if missing and not allow_unpinned:
        raise DatasetError("E_CHECKSUM_UNPINNED", f"{entry['id']}: registry pins missing ({', '.join(missing)}); a human must pin "
                           "them from a controlled download, or pass --allow-unpinned to use the data at your own risk", EXIT_INTEGRITY)
    if missing:
        warnings.append(f"W_CHECKSUM_UNPINNED: {', '.join(missing)}")
    _licence_check(entry, root)
    for dl in entry["downloads"]:
        arch = root / "_download" / dl["file"]
        if dl["kind"] == "archive" and dl.get("sha256") and arch.is_file() and ex.file_sha256(arch) != dl["sha256"]:
            raise DatasetError("E_CHECKSUM_MISMATCH", f"{dl['file']} differs from the registry SHA-256", EXIT_INTEGRITY)
    manifest = ex.content_manifest(root)
    if entry.get("contentManifestSha256") and manifest != entry["contentManifestSha256"]:
        raise DatasetError("E_CHECKSUM_MISMATCH", "the extracted files differ from the registry content manifest", EXIT_INTEGRITY)
    return {"id": entry["id"], "contentManifestSha256": manifest, "warnings": warnings, "pinned": not missing}


def fetch(entry: Dict[str, Any], root: Path, *, policy: Policy = Policy(), resume: bool = False,
          first_download: bool = False) -> Dict[str, Any]:
    """Download and extract one dataset into `root`. `first_download` allows an unpinned registry and returns the pins to enter."""
    if registry.pins_missing(entry) and not first_download:
        raise DatasetError("E_CHECKSUM_UNPINNED", f"{entry['id']}: registry pins missing; the first controlled download "
                           "(`fetch --first-download`) prints them for a reviewed registry edit", EXIT_INTEGRITY)
    if root.exists() and any(root.iterdir()) and not resume:
        raise DatasetError("E_TARGET_NOT_EMPTY", f"{root.name} is not empty; use --resume to continue", EXIT_INVALID)
    root.mkdir(parents=True, exist_ok=True)
    proposal: Dict[str, Any] = {"id": entry["id"], "downloads": []}
    for dl in entry["downloads"]:
        if dl["kind"] == "zip-range":
            ex_hashes = fetch_range_members(dl, root, policy)
            proposal["downloads"].append({"file": dl["file"], "members": len(ex_hashes)})
            continue
        arch = root / "_download" / dl["file"]
        if first_download and not dl.get("sha256"):
            expected = dl.get("bytes") or entry["approxBytes"]
            got = _download_unpinned(dl["url"], arch, expected, policy, resume)
        else:
            got = download_file(dl["url"], arch, expected_bytes=dl["bytes"], sha256=dl["sha256"], md5=dl.get("md5"), policy=policy, resume=resume)
        ex.extract_archive(arch, root)
        proposal["downloads"].append({"file": dl["file"], **got})
    proposal["contentManifestSha256"] = ex.content_manifest(root)
    lf = entry["licence"].get("archiveLicenceFile")
    if lf and (root / lf).is_file():
        proposal["archiveLicenceFileSha256"] = ex.file_sha256(root / lf)
    if not first_download:
        verify(entry, root)
    return proposal


def _download_unpinned(url, dest: Path, approx: int, policy: Policy, resume: bool) -> Dict[str, Any]:
    """First controlled download: size cap from the approximate registry size (x 10), nothing to compare yet."""
    p = Policy(policy.allowed_hosts, policy.schemes, size_slack=9.0)
    part = dest.with_name(dest.name + ".part")
    h256, hmd5, done = hashlib.sha256(), hashlib.md5(usedforsecurity=False), 0
    dest.parent.mkdir(parents=True, exist_ok=True)
    resp = open_url(url, p)
    cap = approx * 10
    try:
        with open(part, "wb") as out:
            for block in iter(lambda: resp.read(BLOCK), b""):
                done += len(block)
                if done > cap:
                    part.unlink(missing_ok=True)
                    raise DatasetError("E_TOO_LARGE", f"more than {cap} bytes received", EXIT_INTEGRITY)
                h256.update(block); hmd5.update(block); out.write(block)
    finally:
        resp.close()
    part.replace(dest)
    return {"bytes": done, "sha256": h256.hexdigest(), "md5": hmd5.hexdigest()}


def pins_text(proposal: Dict[str, Any]) -> str:
    return json.dumps(proposal, indent=1, sort_keys=True)
