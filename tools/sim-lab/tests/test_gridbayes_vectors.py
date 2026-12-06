"""The committed Swift cross-check vectors equal a fresh run of the research prototype (change add-grid-bayes-position-estimator).

If this fails, the prototype or the generator changed: regenerate with
`python -I tools/sim-lab/experiments/make_gridbayes_vectors.py --out <vector dir>`, then re-run the Swift tests
(`GridBayesCrossCheckTests`). SIMULATED data, no measurement.
"""
from __future__ import annotations

import importlib.util
import json
import math

import pytest

from conftest import REPO_ROOT, SIMLAB_ROOT

pytest.importorskip("scipy")

VECTOR_DIR = (REPO_ROOT / "swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Tests/IndooroNavigationTests/Resources/gridbayes-vectors")
EXPECTED_NAMES = {
    "corridor-clean", "corridor-noisy", "silence-5-epochs", "teleport-15m", "single-beacon", "no-beacon-heard",
    "wall-between", "shelf-mounted-beacon", "prediction-point-mass", "offset-plus-9", "two-beacon-corridor", "logphi-table",
}


def _load_generator():
    spec = importlib.util.spec_from_file_location("make_gridbayes_vectors", SIMLAB_ROOT / "experiments/make_gridbayes_vectors.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def _close(a, b, path, tol=1e-12):
    if isinstance(a, dict):
        assert isinstance(b, dict) and a.keys() == b.keys(), path
        for k in a:
            _close(a[k], b[k], f"{path}.{k}", tol)
    elif isinstance(a, list):
        assert isinstance(b, list) and len(a) == len(b), path
        for i, (x, y) in enumerate(zip(a, b)):
            _close(x, y, f"{path}[{i}]", tol)
    elif isinstance(a, float) or isinstance(b, float):
        if a is None or b is None:
            assert a == b, path
        elif math.isinf(a) or math.isinf(b):
            assert a == b, path
        else:
            assert abs(a - b) <= tol * max(1.0, abs(a)), f"{path}: {a} vs {b}"
    else:
        assert a == b, path


def test_vector_set_is_complete():
    assert {p.stem for p in VECTOR_DIR.glob("*.json")} == EXPECTED_NAMES


def test_committed_vectors_equal_a_fresh_run():
    generator = _load_generator()
    import numpy
    import scipy
    if (numpy.__version__, scipy.__version__) != (generator.PINNED["numpy"], generator.PINNED["scipy"]):
        pytest.skip(f"numpy {numpy.__version__} / scipy {scipy.__version__} differ from the pinned versions")
    fresh = generator.vectors()
    assert set(fresh) == EXPECTED_NAMES
    for name, doc in fresh.items():
        committed = json.loads((VECTOR_DIR / f"{name}.json").read_text(encoding="utf-8"))
        _close(json.loads(json.dumps(doc)), committed, name)


def test_spec_numbers():
    """Numbers quoted in the delta spec (task 1.4)."""
    load = lambda n: json.loads((VECTOR_DIR / f"{n}.json").read_text(encoding="utf-8"))  # noqa: E731
    corridor = load("two-beacon-corridor")["steps"][0]["expected"]
    assert corridor["confidence"] == pytest.approx(0.889, abs=0.005)
    assert corridor["offsetMeanDb"] == pytest.approx(0.51, abs=0.05)
    assert 6.0 < load("offset-plus-9")["steps"][0]["expected"]["offsetMeanDb"] < 9.0
    point = load("prediction-point-mass")
    cells = [tuple(c) for c in point["cells"]]
    marginal = dict(zip(cells, point["steps"][0]["expected"]["marginal"]))
    wanted = {(5, 1): 0.20, (4, 1): 0.08, (6, 1): 0.08, (3, 1): 0.04, (7, 1): 0.04, (5, 0): 0.12, (5, 2): 0.12,
              (4, 0): 0.08, (6, 0): 0.08, (4, 2): 0.08, (6, 2): 0.08}
    for cell, want in wanted.items():
        assert marginal[cell] == pytest.approx(want, abs=1e-12)
    assert sum(v for c, v in marginal.items() if c not in wanted) == pytest.approx(0.0, abs=1e-12)
