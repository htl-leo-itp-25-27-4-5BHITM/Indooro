"""Deterministic random streams (design D5).

`stream(seed, name, *key)` returns an independent numpy Generator for (seed, stream name, key). The key is a
sequence of ints or strings (strings, such as beacon ids, are mapped with CRC-32). Consequences: adding or
removing a beacon never changes the draws of another beacon; changing the walker does not change the shadow
fields (common random numbers across variants). No wall clock, no `random` module, no global numpy state.
"""
from __future__ import annotations

import zlib

import numpy as np

STREAM_ID = {"walker": 1, "shadow": 2, "unit": 3, "packets": 4, "failures": 5, "people": 6, "layout": 7,
             "element": 8, "motion": 9, "crowd": 10}


def key_int(part: int | str) -> int:
    if isinstance(part, bool):
        raise TypeError("bool is not a valid stream key")
    if isinstance(part, int):
        if part < 0:
            raise ValueError("stream key must be non-negative")
        return part
    if isinstance(part, str):
        return zlib.crc32(part.encode("utf-8"))
    raise TypeError(f"unsupported stream key {part!r}")


def stream(seed: int, name: str, *key: int | str) -> np.random.Generator:
    if seed < 0:
        raise ValueError("seed must be >= 0")
    ss = np.random.SeedSequence(entropy=int(seed), spawn_key=(STREAM_ID[name], *[key_int(k) for k in key]))
    return np.random.default_rng(ss)
