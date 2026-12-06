"""Support for the dataset tests (not a conftest: tests/conftest.py is imported by name elsewhere).

Test modules that need the local HTTP server import `server` and `_no_network` from here. Only loopback connections are possible."""
from __future__ import annotations

import socket
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

import pytest

FIXTURES = Path(__file__).resolve().parent / "fixtures"
_REAL_SOCKET, _REAL_CONNECT = socket.socket, socket.create_connection


def _loopback(addr) -> bool:
    return isinstance(addr, tuple) and addr[0] in ("127.0.0.1", "localhost", "::1")


class _GuardedSocket(_REAL_SOCKET):
    def connect(self, address):
        if not _loopback(address):
            raise AssertionError(f"network access to a non-loopback host attempted: {address!r}")
        return super().connect(address)


@pytest.fixture(autouse=True)
def _no_network(monkeypatch):
    """Overrides the global guard of tests/conftest.py: only loopback connections are possible (local fixture server)."""
    def create(address, *a, **k):
        if not _loopback(address):
            raise AssertionError(f"network access to a non-loopback host attempted: {address!r}")
        return _REAL_CONNECT(address, *a, **k)
    monkeypatch.setattr(socket, "socket", _GuardedSocket)
    monkeypatch.setattr(socket, "create_connection", create)


class Server:
    """Tiny HTTP server: routes {path: (body, options)}; options: redirect=<url>, announce=<bytes>, ranges=True."""

    def __init__(self):
        self.routes = {}
        self.requests = []
        outer = self

        class H(BaseHTTPRequestHandler):
            def log_message(self, *a):
                pass

            def do_GET(self):
                outer.requests.append((self.path, self.headers.get("Range")))
                route = outer.routes.get(self.path)
                if route is None:
                    self.send_error(404)
                    return
                body, opt = route
                if opt.get("redirect"):
                    self.send_response(302)
                    self.send_header("Location", opt["redirect"])
                    self.end_headers()
                    return
                rng = self.headers.get("Range")
                if rng and opt.get("ranges", True):
                    a, _, b = rng.removeprefix("bytes=").partition("-")
                    start = int(a)
                    end = min(int(b) if b else len(body) - 1, len(body) - 1)
                    chunk = body[start:end + 1]
                    self.send_response(206)
                    self.send_header("Content-Range", f"bytes {start}-{end}/{len(body)}")
                    self.send_header("Content-Length", str(len(chunk)))
                    self.end_headers()
                    self.wfile.write(chunk)
                    return
                self.send_response(200)
                self.send_header("Content-Length", str(opt.get("announce", len(body))))
                self.end_headers()
                self.wfile.write(body)

        self.httpd = ThreadingHTTPServer(("127.0.0.1", 0), H)
        self.port = self.httpd.server_address[1]
        self.thread = threading.Thread(target=self.httpd.serve_forever, daemon=True)
        self.thread.start()

    def url(self, path: str) -> str:
        return f"http://127.0.0.1:{self.port}{path}"

    def close(self):
        self.httpd.shutdown()
        self.httpd.server_close()


@pytest.fixture
def server():
    s = Server()
    yield s
    s.close()


import json
import shutil


def copy_fixture(name: str, dest: Path) -> Path:
    """Copy fixtures/<name> to `dest`, dropping the `.fixture` suffix (the real dataset file names appear only in tmp dirs)."""
    src = FIXTURES / name
    for p in sorted(src.rglob("*")):
        if p.is_file():
            rel = p.relative_to(src).as_posix()
            out = dest / (rel[:-len(".fixture")] if rel.endswith(".fixture") else rel)
            out.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(p, out)
    return dest


def sealed_registry(tmp_path: Path, dataset_id: str, root: Path) -> Path:
    """A registry file in which `dataset_id` is pinned to the content of `root` (what a human does after the first download)."""
    from indooro_sim.datasets import extract as ex, registry
    reg = registry.load_registry()
    e = registry.get(dataset_id, reg)
    e["contentManifestSha256"] = ex.content_manifest(root)
    for d in e["downloads"]:
        d["sha256"] = "0" * 64 if d["kind"] == "archive" else d.get("sha256")
    lf = e["licence"]["archiveLicenceFile"]
    if lf:
        e["licence"]["archiveLicenceFileSha256"] = ex.file_sha256(root / lf)
    p = tmp_path / f"registry-{dataset_id}.json"
    p.write_text(json.dumps(reg), encoding="utf-8")
    return p
