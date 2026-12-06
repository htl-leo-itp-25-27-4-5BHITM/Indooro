"""The only module that knows the command line and the output of `indooro-replay` (design D3).

Verified against the merged `add-positioning-strategy-interface` (EP-05), `swift/.../TESTING.md`:
`indooro-replay <recording.jsonl> --layout L [--strategies a,b] [--out DIR] [--name N] [--warmup S]`; it writes
`<name>-comparison.json` (schema `indooro-position-comparison/2`) into `--out`; exit 0 done, 2 wrong call or unknown
strategy, 3 no epoch with truth (files are still written, which is the normal case for a blind recording).
It has no `--version` and reports no pipeline revision: the binary identity is its SHA-256 and the pipeline revision of
a strategy is declared in `benchmark/estimator-defaults.json`.

Blind input (AD-6 rule 1): `strip_for_estimator` removes every `truth` line and the simulator's own parameters (the
`source` block of the session line is reduced to kind, generator, version and constants) before the recording reaches the binary.
"""
from __future__ import annotations

import hashlib
import json
import os
import re
import subprocess
from pathlib import Path
from typing import Dict, List, Optional, Sequence, Tuple

from .metrics import Tick

ENV_BIN = "INDOORO_REPLAY_BIN"
SCHEMA = "indooro-position-comparison/2"
TIMEOUT_S = 600


class ReplayError(RuntimeError):
    """Replay failure, unparseable output or a strategy missing in the output (exit 3, names the recording)."""


class ReplayUsageError(ValueError):
    """No usable binary or unknown strategy (exit 2)."""


def discover(binary: Optional[str] = None) -> Path:
    path = binary or os.environ.get(ENV_BIN)
    if not path:
        raise ReplayUsageError(f"no replay binary: pass --replay-bin or set {ENV_BIN}")
    p = Path(path)
    if not (p.is_file() and os.access(p, os.X_OK)):
        raise ReplayUsageError(f"replay binary not executable: {p}")
    return p


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def identity(binary: Path) -> dict:
    """Binary identity for the result: `--version` output when the binary supports it, always the SHA-256."""
    version = None
    try:
        r = subprocess.run([str(binary), "--version"], capture_output=True, text=True, timeout=60)
        first = (r.stdout or "").strip().splitlines()
        if r.returncode == 0 and first:
            version = first[0].strip()
    except (OSError, subprocess.SubprocessError):
        pass
    return {"binary": "indooro-replay", "version": version, "sha256": sha256_file(binary)}


def known_strategies(binary: Path) -> List[str]:
    """Strategy ids from `--help` ("known: a, b, c")."""
    try:
        r = subprocess.run([str(binary), "--help"], capture_output=True, text=True, timeout=60)
    except (OSError, subprocess.SubprocessError) as e:
        raise ReplayUsageError(f"cannot run {binary}: {e}") from e
    m = re.search(r"known:\s*([A-Za-z0-9_, ]+)", r.stdout + r.stderr)
    if not m:
        raise ReplayUsageError("cannot read the known strategy ids from `--help`")
    return [s.strip() for s in m.group(1).split(",") if s.strip()]


# The replay's parser requires seed, scenarioId and parameterHash in a simulator `source` block (NavigationReplay.swift),
# so they are replaced by constants: the simulator's own values never reach the estimator.
_SOURCE_KEEP = ("kind", "generator", "version")
_SOURCE_BLIND = {"seed": 0, "scenarioId": "blind", "parameterHash": "blind"}


def strip_for_estimator(recording_text: str) -> Tuple[str, int]:
    """(text without truth lines and simulator parameters, number of truth lines removed).

    A `source` of kind `dataset` (external data, `import-external-ble-datasets`) is kept as it is: the replay requires its
    provenance keys (`datasetId`, `licence`, `citation`, `converter`), and it holds no simulator parameter and no truth."""
    out, removed = [], 0
    for line in recording_text.splitlines():
        if not line.strip():
            continue
        doc = json.loads(line)
        if doc.get("type") == "truth":
            removed += 1
            continue
        if doc.get("type") == "session" and isinstance(doc.get("source"), dict) and doc["source"].get("kind") != "dataset":
            doc["source"] = {**{k: v for k, v in doc["source"].items() if k in _SOURCE_KEEP}, **_SOURCE_BLIND}
        out.append(json.dumps(doc, sort_keys=True, separators=(",", ":")))
    return "\n".join(out) + "\n", removed


def count_truth_lines(text: str) -> int:
    return sum(1 for l in text.splitlines() if l.strip() and json.loads(l).get("type") == "truth")


def parse_comparison(doc: dict, strategies: Sequence[str], recording_id: str) -> Dict[str, List[Tick]]:
    if doc.get("schema") != SCHEMA:
        raise ReplayError(f"{recording_id}: unexpected schema {doc.get('schema')!r}, wanted {SCHEMA}")
    ticks: Dict[str, List[Tick]] = {s: [] for s in strategies}
    try:
        for row in doc["epochs"]:
            for sid in strategies:
                est = row["estimates"].get(sid)
                if est is None:
                    continue
                pos = est.get("position")
                ticks[sid].append(Tick(
                    t=float(row["t"]), x=None if pos is None else float(pos["x"]), y=None if pos is None else float(pos["y"]),
                    valid=pos is not None, spread_m=est.get("spreadMeters"), confidence=est.get("confidence"),
                    aisle_id=est.get("aisleID"), aisle_prob=est.get("aisleProbability")))
    except (KeyError, TypeError, ValueError) as e:
        raise ReplayError(f"{recording_id}: unparseable replay output ({e})") from e
    listed = {s["id"] for s in doc.get("strategies", [])}
    for sid in strategies:
        if sid not in listed or not ticks[sid] and doc.get("epochs"):
            raise ReplayError(f"{recording_id}: strategy {sid} missing in the replay output")
    return ticks


def run(binary: Path, recording: Path, layout: Path, strategies: Sequence[str], out_dir: Path, name: str,
        recording_id: str) -> Tuple[Dict[str, List[Tick]], dict]:
    """Replay `recording` (already blind) through every strategy. Returns (ticks per strategy, parsed JSON)."""
    out_dir.mkdir(parents=True, exist_ok=True)
    cmd = [str(binary), str(recording), "--layout", str(layout), "--strategies", ",".join(strategies),
           "--out", str(out_dir), "--name", name]
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=TIMEOUT_S)
    except (OSError, subprocess.SubprocessError) as e:
        raise ReplayError(f"{recording_id}: replay could not run for {','.join(strategies)}: {e}") from e
    result_file = out_dir / f"{name}-comparison.json"
    if r.returncode not in (0, 3) or not result_file.is_file():
        tail = (r.stderr or r.stdout or "").strip().splitlines()[-3:]
        raise ReplayError(f"{recording_id}: replay failed for {','.join(strategies)} (exit {r.returncode}): {' | '.join(tail)}")
    try:
        doc = json.loads(result_file.read_text(encoding="utf-8"))
    except ValueError as e:
        raise ReplayError(f"{recording_id}: unparseable replay output ({e})") from e
    return parse_comparison(doc, strategies, recording_id), doc
