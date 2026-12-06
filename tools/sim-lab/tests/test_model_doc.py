"""docs/MODEL.md: parameter table and limits section must match the generated text; required content present."""
from __future__ import annotations

import difflib
import re

from conftest import SIMLAB_ROOT
from indooro_sim import limits, params, scenario

MODEL = (SIMLAB_ROOT / "docs" / "MODEL.md").read_text(encoding="utf-8")
README = (SIMLAB_ROOT / "README.md").read_text(encoding="utf-8")

REQUIRED_LIMIT_ITEMS = ["ray tracing", "per-material propagation", "shelf attenuation", "per-channel (37/38/39)",
                        "Apple's real accuracy and aggregation algorithm", "iPhone-model offsets", "phone orientation",
                        "carrying position", "crowd dynamics beyond an AR(1) term", "interference", "moving metal",
                        "battery and temperature drift", "real shopper behaviour", "multi-floor", "clock error",
                        "iOS scan throttling"]


def table_in_doc() -> str:
    m = re.search(r"<!-- params:begin -->\n(.*?)<!-- params:end -->", MODEL, re.S)
    assert m, "markers params:begin / params:end missing in MODEL.md"
    return m.group(1)


def test_parameter_table_matches_registry():
    want, got = params.markdown_table(), table_in_doc()
    diff = "\n".join(difflib.unified_diff(got.splitlines(), want.splitlines(), "MODEL.md", "generated", lineterm=""))
    assert got == want, "docs/MODEL.md is out of date; regenerate with `simlab describe params --markdown`:\n" + diff


def test_every_parameter_is_in_the_table():
    for name in params.PARAMS:
        assert f"| `{name}` |" in table_in_doc()


def _limits_section() -> str:
    i = MODEL.index("## " + limits.TITLE)
    j = MODEL.find("\n## ", i + 3)
    return MODEL[i:j if j > 0 else None]


def test_limits_section_present_and_complete():
    section = _limits_section()
    for item in REQUIRED_LIMIT_ITEMS:
        assert item.lower() in section.lower(), f"limits section lacks: {item}"


def test_limits_section_equals_cli_output():
    assert _limits_section().strip() == limits.markdown().strip()


def test_catalogue_in_doc():
    for sid in scenario.catalogue_ids():
        assert f"| `{sid}` |" in MODEL


def test_readme_and_model_state_simulated():
    for text in (README, MODEL):
        assert "simulated" in text.lower()
    assert "not an accuracy claim" in README.lower() or "never an accuracy claim" in README.lower()
