"""Synthetic store generator (EP-58). Every store produced here is synthetic: generated, not measured, not a real store.

Independent of the benchmark package (`indooro_sim.bench`): nothing in this package imports it.
"""
from __future__ import annotations

STOREGEN_VERSION = "1.0.0"
GENERATOR_NAME = "indooro-sim-lab/storegen"
LABEL = "SYNTHETIC store layout: generated, not measured, not a real store"
SHOP_PREFIX = "SYNTHETISCH"
SHOP_SUFFIX = "(keine Messung)"
EXPORT_DATE = "2026-01-01T00:00:00.000Z"  # constant: the generator never reads the wall clock
