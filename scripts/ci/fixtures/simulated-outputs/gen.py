#!/usr/bin/env python3
"""Tiny fake generator for test_check_simulated_outputs.py (standard library only).

Writes {out}/a.json (a fixed dict, label SIMULIERT), {out}/b.txt and {out}/c.png (2x2 grey image).
Nothing here is a measurement; it only gives the checker something deterministic to regenerate.
"""
import argparse
import json
import os
import struct
import zlib

LABEL = "SIMULIERT (Modell, keine eigene Messung)"


def png_bytes(value):
    """A 2x2 8-bit grey PNG whose pixel (1, 1) has the given value; all other pixels are 0."""
    rows = b"".join(b"\x00" + bytes([0, value if y == 1 else 0]) for y in range(2))

    def chunk(kind, data):
        body = kind + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)

    header = struct.pack(">IIBBBBB", 2, 2, 8, 0, 0, 0, 0)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b"")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--p1m", type=float, default=-66.0)
    ap.add_argument("--label", default=LABEL)
    ap.add_argument("--pixel", type=int, default=200)
    args = ap.parse_args()
    os.makedirs(args.out, exist_ok=True)
    doc = {"label": args.label, "seed": 7, "params": {"p1m_dbm": args.p1m, "n": 2.0}, "rows": [{"x": 1}, {"x": 2}]}
    with open(os.path.join(args.out, "a.json"), "w", encoding="utf-8") as handle:
        json.dump(doc, handle, indent=1)
        handle.write("\n")
    with open(os.path.join(args.out, "b.txt"), "w", encoding="utf-8") as handle:
        handle.write("line one\nline two\nline three\n")
    with open(os.path.join(args.out, "c.png"), "wb") as handle:
        handle.write(png_bytes(args.pixel))


if __name__ == "__main__":
    main()
