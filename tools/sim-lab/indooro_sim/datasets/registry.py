"""Dataset registry (design D1): `tools/sim-lab/datasets/registry.json` and the generated `docs/DATASETS.md`."""
from __future__ import annotations

import json
from pathlib import Path
from typing import Any, Dict, List, Optional

from . import DatasetError, EXIT_INVALID

SIMLAB_ROOT = Path(__file__).resolve().parents[2]
REGISTRY_PATH = SIMLAB_ROOT / "datasets" / "registry.json"
SCHEMA_PATH = SIMLAB_ROOT / "datasets" / "schema" / "indooro-dataset-registry-1.schema.json"
DOC_PATH = SIMLAB_ROOT / "docs" / "DATASETS.md"
SCOPE = ("uji-ble-db", "pascacio-ble-range", "uci-ibeacon-waldo")


def load_registry(path: Optional[Path] = None) -> Dict[str, Any]:
    try:
        doc = json.loads(Path(path or REGISTRY_PATH).read_text(encoding="utf-8"))
    except (OSError, ValueError) as e:
        raise DatasetError("E_REGISTRY", f"cannot read registry: {e}", EXIT_INVALID)
    if doc.get("schema") != "indooro-dataset-registry/1" or not isinstance(doc.get("datasets"), list):
        raise DatasetError("E_REGISTRY", "not an indooro-dataset-registry/1 document", EXIT_INVALID)
    return doc


def get(dataset_id: str, registry: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
    """The registry entry, or E_DATASET_NOT_IN_SCOPE (exit 2) for any id that is not listed."""
    reg = registry if registry is not None else load_registry()
    for entry in reg["datasets"]:
        if entry["id"] == dataset_id:
            return entry
    raise DatasetError("E_DATASET_NOT_IN_SCOPE", f"dataset {dataset_id!r} is not in the registry "
                       f"({', '.join(e['id'] for e in reg['datasets'])})", EXIT_INVALID)


def ids(registry: Optional[Dict[str, Any]] = None) -> List[str]:
    return [e["id"] for e in (registry or load_registry())["datasets"]]


def as_json(registry: Optional[Dict[str, Any]] = None) -> List[Dict[str, Any]]:
    return list((registry or load_registry())["datasets"])


def pins_missing(entry: Dict[str, Any]) -> List[str]:
    """Names of checksum pins that are still null (fetch and verify refuse with E_CHECKSUM_UNPINNED)."""
    missing = [f"downloads[{i}].sha256" for i, d in enumerate(entry["downloads"]) if d["kind"] == "archive" and not d.get("sha256")]
    if not entry.get("contentManifestSha256"):
        missing.append("contentManifestSha256")
    lic = entry["licence"]
    if lic.get("archiveLicenceFile") and not lic.get("archiveLicenceFileSha256"):
        missing.append("licence.archiveLicenceFileSha256")
    return missing


def _size(n: int) -> str:
    return f"{n / 1e9:.2f} GB" if n >= 1e9 else f"{n / 1e3:.0f} KB"


def _pin(entry: Dict[str, Any]) -> str:
    miss = pins_missing(entry)
    return "pinned" if not miss else "not pinned (fetch blocked: `E_CHECKSUM_UNPINNED`)"


def markdown(registry: Optional[Dict[str, Any]] = None) -> str:
    """The text of docs/DATASETS.md. Generated; `tests/datasets/test_registry_doc.py` fails on drift."""
    reg = registry or load_registry()
    out = ["# External BLE datasets (generated)", "",
           "Generated from `tools/sim-lab/datasets/registry.json` by `simlab dataset list --format markdown`. Do not edit by hand.",
           "", "All data listed here is **EXTERNAL**: recorded by third parties, never a measurement by the Indooro team. Datasets are",
           "downloaded by `simlab dataset fetch` into `research-data/external/<id>/` (git-ignored) and are never committed. Every report",
           "and figure derived from them must print the citation and the licence.", "",
           "Checksums are trust-on-first-use: the SHA-256 pins come from the first controlled download (cross-checked with the MD5 that",
           "Zenodo publishes where one exists; UCI publishes none). They detect later changes, not a bad first download.", "",
           "## Licence table", "", "| id | licence | size | DOI | checksums | licence verified in |", "|---|---|---|---|---|---|"]
    for e in reg["datasets"]:
        out.append(f"| `{e['id']}` | {e['licence']['id']} | {_size(e['approxBytes'])} | {e['doi']} | {_pin(e)} | {e['verifiedIn']} |")
    for e in reg["datasets"]:
        caps = ", ".join(f"{k}={'yes' if v else 'no'}" for k, v in e["capabilities"].items())
        out += ["", f"## `{e['id']}`", "", f"- Title: {e['title']}", f"- Authors: {', '.join(e['authors'])} ({e['year']})",
                f"- Citation: {e['citation']}", f"- Record: {e['recordUrl']}",
                f"- Licence: {e['licence']['id']}. {e['licence']['note']}",
                f"- Receiver: {e['receiver']}", f"- Transmitters: {e['beaconHardware']}", f"- Environment: {e['environment']}",
                f"- Motion: {e['motion']}", f"- Ground truth: {e['groundTruth']}", f"- Source type in recordings: `{e['sourceType']}` (never `ranging`)",
                f"- Capabilities: {caps}", "- Mapping limits:"]
        out += [f"  - {m}" for m in e["mappingLimits"]]
    out.append("")
    return "\n".join(out)
