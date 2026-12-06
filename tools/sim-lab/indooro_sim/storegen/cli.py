"""`simlab storegen generate|family|check|describe` (design D6).

Exit codes: 0 ok, 2 invalid input, 3 generation or validation failure, 4 family exhausted.
Writes only inside `--out`, never uses the network. Every store is synthetic: generated, not measured.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import List

from . import LABEL, archetype as A, fingerprint, validate as V
from .family import DEFAULT_MAX_TRIES, DEFAULT_MIN_DISTANCE, FamilyExhausted, build_family
from .store import make_store, write_store

EXIT_OK, EXIT_INVALID, EXIT_FAILED, EXIT_EXHAUSTED = 0, 2, 3, 4

LIMITS = (
    "Generated stores are plausible in structure only. They were not measured from any real store and are not a "
    "real store; every output is synthetic and labelled so.",
    "Rectangular outline only (no `boundary`; the iOS client ignores it).",
    "Integer metre geometry only: no 1.6 m aisles, no sub-metre shelf depth, no rotated or fractional elements.",
    "Aisle widths of 2 or 3 m only: the spatial model recognises an aisle only when both sides are at most 3 cells away.",
    "Element types shelf, checkout and entrance only: no pillars, pallets, promotion stands, separate coolers "
    "(a cooler wall is a shelf), no counters, no catalogue, no beacons.",
    "No real department structure or product placement, no store-specific flow rules such as a forced path "
    "along all aisles.",
    "Sizes, block lengths and counts are order-of-magnitude assumptions (only `supermarket` is anchored in the demo "
    "layout, and only for size, checkout count and entrance size); the plausibility review by a store operator is open.",
    "A generated store ranks estimators on shape variety. It never says how a real store behaves.",
)


def _err(msg: str) -> None:
    print(msg, file=sys.stderr)


def _load_archetype(ref: str) -> dict:
    return A.load(ref)


def _cmd_generate(a) -> int:
    try:
        arch = _load_archetype(a.archetype)
    except A.ArchetypeError as e:
        _err(f"error: {e}")
        return EXIT_INVALID
    if a.seed < 0:
        _err("error: --seed must be >= 0")
        return EXIT_INVALID
    print(LABEL)
    try:
        store = make_store(arch, a.seed)
    except V.StoreGenError as e:
        _err(f"error: {e}")
        for f in e.findings[:10]:
            _err(f"  {f}")
        return EXIT_FAILED
    for p in write_store(store, Path(a.out)):
        print(p.name)
    return EXIT_OK


def _cmd_family(a) -> int:
    if a.count < 1 or a.max_tries < 1 or a.base_seed < 0 or not 0.0 <= a.min_distance <= 1.0:
        _err("error: --count and --max-tries must be >= 1, --base-seed >= 0 and --min-distance within [0, 1]")
        return EXIT_INVALID
    try:
        archs = [_load_archetype(r) for r in a.archetype]
    except A.ArchetypeError as e:
        _err(f"error: {e}")
        return EXIT_INVALID
    ids = [x["id"] for x in archs]
    if len(set(ids)) != len(ids):
        _err("error: --archetype ids must be distinct")
        return EXIT_INVALID
    print(LABEL)
    try:
        fam = build_family(archs, a.count, a.base_seed, a.min_distance, a.max_tries)
    except FamilyExhausted as e:
        _err(f"error: {e}")
        m = e.result.manifest
        _err(f"  kept {len(m['kept'])}, skipped {len(m['skipped'])}; nothing was written")
        return EXIT_EXHAUSTED
    out = Path(a.out)
    for s in fam.stores:
        write_store(s, out)
    (out / fam.file_name).write_bytes(fam.manifest_text.encode("utf-8"))
    print(f"{fam.file_name}: {len(fam.stores)} stores, {len(fam.manifest['skipped'])} skipped")
    return EXIT_OK


def _sidecar_archetype(path: Path):
    side = path.with_name(path.name.replace(".layout.json", "") + ".storegen.json") if path.name.endswith(".layout.json") else None
    if side is None or not side.is_file():
        return None
    try:
        ref = json.loads(side.read_text(encoding="utf-8"))["archetype"]["id"]
        return A.load(ref)
    except (OSError, ValueError, KeyError, A.ArchetypeError):
        return None


def _cmd_check(a) -> int:
    if a.archetype and a.no_archetype:
        _err("error: --archetype and --no-archetype exclude each other")
        return EXIT_INVALID
    fixed = None
    if a.archetype:
        try:
            fixed = _load_archetype(a.archetype)
        except A.ArchetypeError as e:
            _err(f"error: {e}")
            return EXIT_INVALID
    status = EXIT_OK
    for name in a.files:
        path = Path(name)
        try:
            layout = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, ValueError) as e:
            _err(f"error: cannot read {path.name}: {e}")
            return EXIT_INVALID
        arch = fixed if fixed is not None else (None if a.no_archetype else _sidecar_archetype(path))
        findings = V.check(layout, arch)
        try:
            fp = fingerprint.compute(layout)
        except (KeyError, TypeError, ValueError):
            fp = None
        print(json.dumps({"file": path.name, "archetype": arch["id"] if arch else None, "ok": not findings,
                          "fingerprint": fp, "findings": [f.as_json() for f in findings]}, sort_keys=False))
        for f in findings:
            _err(f"{path.name}: {f}")
        if findings:
            status = EXIT_FAILED
    return status


def _cmd_describe(a) -> int:
    fmt = "markdown" if a.markdown else a.format
    if a.what == "archetypes":
        rows = []
        for aid in A.known_ids():
            d = A.load(aid)
            rows.append({"id": aid, "origin": d["origin"], "pattern": d["pattern"], "orientation": d["orientation"],
                         "sha256": A.sha256(d), "description": d["description"]})
        if fmt == "markdown":
            print("| id | origin | pattern | orientation | description |\n|---|---|---|---|---|")
            for r in rows:
                print(f"| `{r['id']}` | {r['origin']} | {r['pattern']} | {r['orientation']} | {r['description']} |")
        else:
            print(json.dumps(rows, indent=1))
    elif a.what == "limits":
        if fmt == "markdown":
            print("## What a generated store cannot represent\n")
            for line in LIMITS:
                print(f"- {line}")
        else:
            print(json.dumps({"label": LABEL, "limits": list(LIMITS)}, indent=1))
    else:
        print(json.dumps(A.load_schema(a.schema), indent=1))
    return EXIT_OK


def register(sub) -> None:
    """Adds the `storegen` group to the `simlab` parser (called once from indooro_sim/cli.py)."""
    sg = sub.add_parser("storegen", help="generate synthetic store layouts (all output is synthetic)")
    ss = sg.add_subparsers(dest="storegen_command", required=True)

    g = ss.add_parser("generate", help="one store from an archetype and a seed")
    g.add_argument("--archetype", required=True, help="archetype id or path to an archetype file")
    g.add_argument("--seed", type=int, required=True)
    g.add_argument("--out", required=True)
    g.set_defaults(fn=_cmd_generate)

    f = ss.add_parser("family", help="N structurally different stores of one or several archetypes")
    f.add_argument("--archetype", action="append", required=True, help="repeat for several archetypes")
    f.add_argument("--count", type=int, required=True)
    f.add_argument("--base-seed", type=int, default=1)
    f.add_argument("--min-distance", type=float, default=DEFAULT_MIN_DISTANCE)
    f.add_argument("--max-tries", type=int, default=DEFAULT_MAX_TRIES)
    f.add_argument("--out", required=True)
    f.set_defaults(fn=_cmd_family)

    c = ss.add_parser("check", help="validate layout files and print their structural fingerprint")
    c.add_argument("files", nargs="+")
    c.add_argument("--archetype", help="apply the format and range rules of this archetype")
    c.add_argument("--no-archetype", action="store_true",
                   help="generic check (backend rules, geometry, reachability, fingerprint); ignore the sidecar")
    c.set_defaults(fn=_cmd_check)

    d = ss.add_parser("describe", help="print archetypes, limits or schemas")
    d.add_argument("what", choices=["archetypes", "limits", "schema"])
    d.add_argument("--schema", choices=["archetype", "manifest", "family"], default="archetype")
    d.add_argument("--format", choices=["json", "markdown"], default="json")
    d.add_argument("--markdown", action="store_true")
    d.set_defaults(fn=_cmd_describe)
