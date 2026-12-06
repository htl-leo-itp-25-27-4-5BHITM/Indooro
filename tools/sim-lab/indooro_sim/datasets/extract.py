"""Safe zip extraction (design D2). Archive contents are data only: nothing is executed or imported.

All member names are checked before the first byte is written, so a refused archive leaves the target untouched.
"""
from __future__ import annotations

import hashlib
import os
import stat
import zipfile
from pathlib import Path, PurePosixPath
from typing import Iterable, List, Optional

from . import DatasetError, EXIT_INTEGRITY

MAX_MEMBERS = 5000
MAX_TOTAL_BYTES = 3 * 1024 ** 3
CHUNK = 1 << 16


def check_member(info: zipfile.ZipInfo, target: Path) -> Path:
    """Destination path of a member, or DatasetError E_UNSAFE_ARCHIVE (exit 3)."""
    name = info.filename
    bad = None
    if not name or "\x00" in name:
        bad = "empty or NUL name"
    elif name.startswith("/") or name.startswith("\\") or (len(name) > 1 and name[1] == ":"):
        bad = "absolute name"
    elif ".." in PurePosixPath(name.replace("\\", "/")).parts:
        bad = "`..` segment"
    elif stat.S_ISLNK(info.external_attr >> 16):
        bad = "symbolic link"
    if bad:
        raise DatasetError("E_UNSAFE_ARCHIVE", f"member {name!r} refused: {bad}", EXIT_INTEGRITY)
    dest = (target / name).resolve()
    root = target.resolve()
    if dest != root and root not in dest.parents:
        raise DatasetError("E_UNSAFE_ARCHIVE", f"member {name!r} would leave the target directory", EXIT_INTEGRITY)
    return dest


def select(zf: zipfile.ZipFile, prefixes: Optional[Iterable[str]], target: Path,
           max_members: int = MAX_MEMBERS, max_total: int = MAX_TOTAL_BYTES) -> List[zipfile.ZipInfo]:
    """Members to extract (all, or those whose name starts with a prefix), after every safety check."""
    infos = zf.infolist()
    if len(infos) > max_members and prefixes is None:
        raise DatasetError("E_UNSAFE_ARCHIVE", f"archive has {len(infos)} members (cap {max_members})", EXIT_INTEGRITY)
    pre = tuple(prefixes) if prefixes is not None else None
    chosen = [i for i in infos if pre is None or i.filename.startswith(pre)]
    if len(chosen) > max_members:
        raise DatasetError("E_UNSAFE_ARCHIVE", f"{len(chosen)} members selected (cap {max_members})", EXIT_INTEGRITY)
    for i in chosen:
        check_member(i, target)
    total = sum(i.file_size for i in chosen)
    if total > max_total:
        raise DatasetError("E_UNSAFE_ARCHIVE", f"{total} bytes selected (cap {max_total})", EXIT_INTEGRITY)
    return chosen


def extract(zf: zipfile.ZipFile, target: Path, prefixes: Optional[Iterable[str]] = None,
            max_members: int = MAX_MEMBERS, max_total: int = MAX_TOTAL_BYTES) -> dict:
    """Extract the selected members below `target`; returns {relative name: sha256}. CRC-32 is verified while reading."""
    target.mkdir(parents=True, exist_ok=True)
    chosen = select(zf, prefixes, target, max_members, max_total)
    hashes = {}
    written: List[Path] = []
    try:
        for info in chosen:
            if info.is_dir():
                check_member(info, target).mkdir(parents=True, exist_ok=True)
                continue
            dest = check_member(info, target)
            dest.parent.mkdir(parents=True, exist_ok=True)
            h = hashlib.sha256()
            size = 0
            with zf.open(info) as src, open(dest, "wb") as out:
                written.append(dest)
                while True:
                    block = src.read(CHUNK)
                    if not block:
                        break
                    size += len(block)
                    if size > info.file_size:
                        raise DatasetError("E_UNSAFE_ARCHIVE", f"member {info.filename!r} larger than its directory entry", EXIT_INTEGRITY)
                    h.update(block)
                    out.write(block)
            hashes[info.filename] = h.hexdigest()
    except zipfile.BadZipFile as e:  # CRC-32 mismatch
        for p in written:
            p.unlink(missing_ok=True)
        raise DatasetError("E_CRC", f"member failed its CRC-32 check: {e}", EXIT_INTEGRITY)
    except DatasetError:
        for p in written:
            p.unlink(missing_ok=True)
        raise
    return hashes


def extract_archive(path: Path, target: Path, **kw) -> dict:
    try:
        with zipfile.ZipFile(path) as zf:
            return extract(zf, target, None, **kw)
    except zipfile.BadZipFile as e:
        raise DatasetError("E_UNSAFE_ARCHIVE", f"not a readable zip archive: {e}", EXIT_INTEGRITY)


def file_sha256(path: Path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(CHUNK), b""):
            h.update(block)
    return h.hexdigest()


def content_manifest(root: Path) -> str:
    """SHA-256 over sorted `relative path TAB sha256` lines of every file below `root` (excluding `_download/`)."""
    lines = []
    for p in sorted(root.rglob("*")):
        rel = p.relative_to(root).as_posix()
        if p.is_file() and not rel.startswith("_download/"):
            lines.append(f"{rel}\t{file_sha256(p)}\n")
    return hashlib.sha256("".join(lines).encode("utf-8")).hexdigest()
