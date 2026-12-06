"""DATASETS.md is generated from the registry; a registry edit without regeneration fails here."""
from __future__ import annotations

import copy

from indooro_sim.datasets import registry


def test_datasets_md_equals_generated_text():
    assert registry.DOC_PATH.read_text(encoding="utf-8") == registry.markdown(), \
        "regenerate with: simlab dataset list --format markdown > tools/sim-lab/docs/DATASETS.md"


def test_registry_edit_is_detected_as_drift():
    edited = copy.deepcopy(registry.load_registry())
    edited["datasets"][0]["licence"]["note"] += " edited"
    assert registry.markdown(edited) != registry.DOC_PATH.read_text(encoding="utf-8")


def test_doc_states_the_trust_on_first_use_note_and_every_citation():
    text = registry.DOC_PATH.read_text(encoding="utf-8")
    assert "trust-on-first-use" in text
    for e in registry.as_json():
        assert e["citation"] in text and e["licence"]["id"] in text
