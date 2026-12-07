"""The only module that knows the command line and the output of `indooro-replay` (design D3).

Verified against the merged `add-positioning-strategy-interface` (EP-05), `swift/.../TESTING.md`:
`indooro-replay <recording.jsonl> --layout L [--strategies a,b] [--out DIR] [--name N] [--warmup S]`; it writes
`<name>-comparison.json` (schema `indooro-position-comparison/2`) into `--out`; exit 0 done, 2 wrong call or unknown
strategy, 3 no epoch with truth (files are still written, which is the normal case for a blind recording).
`--version` prints one provenance line (record-replay-binary-provenance D3): the git tree id of the IndooroKit package the
binary was built from, `unstamped` for a plain `swift build`; a binary older than that change rejects the option (exit 2).
It reports no pipeline revision: the pipeline revision of a strategy is declared in `benchmark/estimator-defaults.json`.
The SHA-256 is recorded but not reproducible between builds, so it is never compared: `verify` compares the stamped tree id
with the checkout (policy warn, require, off).

Blind input (AD-6 rule 1): `strip_for_estimator` removes every `truth` line and the simulator's own parameters (the
`source` block of the session line is reduced to kind, generator, version and constants) before the recording reaches the binary.
"""
from __future__ import annotations

import hashlib
import json
import os
import re
import subprocess
import sys
from pathlib import Path
from typing import Dict, List, Optional, Sequence, Tuple

from .metrics import Tick

ENV_BIN = "INDOORO_REPLAY_BIN"
ENV_PROVENANCE = "INDOORO_REPLAY_PROVENANCE"
PROVENANCE_POLICIES = ("warn", "require", "off")
KIT_DIR = "swift/indooro-EinkaeuferFinal/Packages/IndooroKit"
REPO_ROOT = Path(__file__).resolve().parents[4]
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


def _read_version(binary: Path) -> Optional[str]:
    """First line of `--version`, None when the binary does not support it (old binary: exit 2) or cannot run."""
    try:
        r = subprocess.run([str(binary), "--version"], capture_output=True, text=True, timeout=60)
        first = (r.stdout or "").strip().splitlines()
        if r.returncode == 0 and first:
            return first[0].strip()
    except (OSError, subprocess.SubprocessError):
        pass
    return None


def identity(binary: Path) -> dict:
    """Binary identity for the result: `--version` output when the binary supports it, always the SHA-256.
    Exactly these three keys: the plan-evaluation schema forbids more (the provenance is added by `attach_provenance`)."""
    return {"binary": "indooro-replay", "version": _read_version(binary), "sha256": sha256_file(binary)}


# ---- provenance (record-replay-binary-provenance D1 to D5)

_HEX40 = r"[0-9a-f]{40}"
_VERSION_RE = re.compile(rf"^indooro-replay build tree=({_HEX40}|unstamped) commit=({_HEX40}|unknown) dirty=(true|false|unknown) "
                         r"swift=(\S+) platform=(linux|macos)$")


def parse_version(line: Optional[str]) -> Optional[dict]:
    """`--version` line of D3 as {tree, commit, dirty, swift, platform}; None for anything else (garbage, empty, old binary)."""
    m = _VERSION_RE.match((line or "").strip())
    if not m:
        return None
    return dict(zip(("tree", "commit", "dirty", "swift", "platform"), m.groups()))


def checkout_tree(repo_root: Path) -> Optional[str]:
    """Git tree id of the IndooroKit package in `repo_root` (works in a shallow clone), None without git or work tree."""
    try:
        r = subprocess.run(["git", "-C", str(repo_root), "rev-parse", f"HEAD:{KIT_DIR}"], capture_output=True, text=True, timeout=60)
    except (OSError, subprocess.SubprocessError):
        return None
    tree = (r.stdout or "").strip()
    return tree if r.returncode == 0 and re.fullmatch(_HEX40, tree) else None


def resolve_policy(option: Optional[str]) -> str:
    """`--replay-provenance`, else `$INDOORO_REPLAY_PROVENANCE`, else `warn`."""
    value = option or os.environ.get(ENV_PROVENANCE) or "warn"
    if value not in PROVENANCE_POLICIES:
        raise ReplayUsageError(f"invalid replay provenance policy {value!r}; allowed: {', '.join(PROVENANCE_POLICIES)}")
    return value


def check_provenance(identity: dict, repo_root: Path, policy: str) -> List[str]:
    """Problems of the binary against the checkout: `unstamped`, `tree mismatch`, `dirty=true`, `cannot determine checkout tree`.
    `off` checks nothing. The SHA-256 plays no part."""
    if policy == "off":
        return []
    stamp = parse_version(identity.get("version"))
    problems: List[str] = []
    if stamp is None or stamp["tree"] == "unstamped":
        problems.append("unstamped")
    here = checkout_tree(repo_root)
    if here is None:
        problems.append("cannot determine checkout tree")
    elif stamp is not None and stamp["tree"] != "unstamped" and stamp["tree"] != here:
        problems.append(f"tree mismatch: binary was built from tree {stamp['tree']}, the checkout has tree {here}")
    if stamp is not None and stamp["dirty"] == "true":
        problems.append("dirty=true: the binary was built from a work tree with uncommitted changes")
    return problems


def verify(binary: Path, policy_option: Optional[str] = None, repo_root: Path = REPO_ROOT) -> Optional[dict]:
    """Run the provenance check right after `discover`, before anything is generated.
    warn: each problem on stderr; require: ReplayUsageError (exit 2); off: no check. Returns the `replay.provenance` block, or
    None for a binary without a parsable `--version` line."""
    policy = resolve_policy(policy_option)
    ident = identity(binary)
    problems = check_provenance(ident, repo_root, policy)
    if problems and policy == "require":
        raise ReplayUsageError("replay binary provenance: " + "; ".join(problems) +
                               f" (policy require; build with scripts/ci/stamp-replay-build.sh, or use --replay-provenance warn)")
    for p in problems:
        print(f"warning: replay binary provenance: {p}", file=sys.stderr)
    stamp = parse_version(ident["version"])
    if stamp is None:
        return None
    return {**stamp, "checkoutTree": None if policy == "off" else checkout_tree(repo_root), "policy": policy, "problems": problems}


def add_option(parser) -> None:
    """`--replay-provenance` next to `--replay-bin` (default: $INDOORO_REPLAY_PROVENANCE, else warn)."""
    parser.add_argument("--replay-provenance", metavar="{warn,require,off}",
                        help=f"check the binary's `--version` tree against the checkout: warn (default), require (exit 2) or off; default ${ENV_PROVENANCE}")


def attach_provenance(ident: dict, provenance: Optional[dict]) -> dict:
    """`identity()` plus the optional `provenance` block (a new dict)."""
    return {**ident, "provenance": provenance}


def provenance_line(provenance: Optional[dict]) -> str:
    """One line for the Markdown, HTML and plan reports."""
    if provenance is None:
        return "replay provenance: not reported (binary without a `--version` stamp)"
    tree, problems, here = provenance["tree"], provenance.get("problems", []), provenance.get("checkoutTree")
    if tree == "unstamped":
        return "replay provenance: unstamped (binary built without scripts/ci/stamp-replay-build.sh)"
    if any(p.startswith("tree mismatch") for p in problems):
        return f"replay provenance: MISMATCH, binary tree {tree}, checkout tree {here}"
    if provenance.get("policy") == "off":
        return f"replay provenance: tree {tree} (not checked, policy off)"
    note = f", {'; '.join(problems)}" if problems else ""
    if tree == here:
        return f"replay provenance: tree {tree} matches checkout{note}"
    return f"replay provenance: tree {tree}, checkout tree {here or 'not determinable'}{note}"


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
