"""One generated store as bytes: layout file, manifest `indooro-storegen-manifest/1`, hashes (design D6)."""
from __future__ import annotations

import hashlib
from dataclasses import dataclass
from pathlib import Path
from typing import Dict, List

from . import GENERATOR_NAME, LABEL, STOREGEN_VERSION, archetype as A, fingerprint, validate as V
from .build import dumps


@dataclass
class Store:
    archetype_id: str
    seed: int
    layout: dict
    layout_text: str
    manifest: dict
    manifest_text: str
    fingerprint: Dict[str, float]
    archetype_sha256: str
    layout_sha256: str

    @property
    def stem(self) -> str:
        return f"{self.archetype_id}-seed{self.seed}"

    @property
    def layout_name(self) -> str:
        return self.stem + ".layout.json"

    @property
    def manifest_name(self) -> str:
        return self.stem + ".storegen.json"


def make_store(arch: dict, seed: int) -> Store:
    """Generates and validates one store. Raises StoreGenError (E_STOREGEN_NO_FIT) when no draw is valid."""
    gen = V.generate(arch, seed)
    layout_text = dumps(gen.layout)
    layout_sha = hashlib.sha256(layout_text.encode("utf-8")).hexdigest()
    arch_sha = A.sha256(arch)
    fp = fingerprint.compute(gen.layout, gen.model)
    manifest = {
        "schema": "indooro-storegen-manifest/1",
        "origin": "synthetic",
        "label": LABEL,
        "generator": {"name": GENERATOR_NAME, "version": STOREGEN_VERSION},
        "archetype": {"id": arch["id"], "sha256": arch_sha},
        "seed": seed,
        "resolved": gen.resolved,
        "layoutSha256": layout_sha,
        "fingerprint": fp,
        "findings": [],
        "draws": gen.draws,
    }
    return Store(arch["id"], seed, gen.layout, layout_text, manifest, dumps(manifest), fp, arch_sha, layout_sha)


def write_store(store: Store, out_dir: Path) -> List[Path]:
    out_dir.mkdir(parents=True, exist_ok=True)
    paths = [out_dir / store.layout_name, out_dir / store.manifest_name]
    paths[0].write_bytes(store.layout_text.encode("utf-8"))
    paths[1].write_bytes(store.manifest_text.encode("utf-8"))
    return paths
