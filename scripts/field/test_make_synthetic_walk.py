"""Tests fuer make_synthetic_walk.py: die Ausgabe ist byte-identisch zu den eingecheckten Swift-Fixtures."""

import contextlib
import io
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import make_synthetic_walk as msw  # noqa: E402


class WalkGeneratorTests(unittest.TestCase):
    def test_output_is_byte_identical_to_the_committed_fixtures(self):
        # Golden test of EP-25 (task 1.3): the generator output must not change when it adopts the channel profile.
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp)
            with contextlib.redirect_stdout(io.StringIO()):
                self.assertEqual(msw.main(["--out-dir", str(out)]), 0)
            for name in (msw.RECORDING_NAME, msw.LAYOUT_NAME):
                committed = (msw.DEFAULT_OUT_DIR / name).read_bytes()
                self.assertEqual((out / name).read_bytes(), committed, name)


if __name__ == "__main__":
    unittest.main()
