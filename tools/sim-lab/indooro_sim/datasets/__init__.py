"""External BLE datasets: registry, safe fetch, conversion to `indooro-recording/3` (origin `external`), calibration.

Everything derived from these datasets is EXTERNAL data, never `measured` and never produced by the Indooro team.
Dataset files live under `research-data/external/` (git-ignored) and are never committed. This package never executes
or imports anything contained in a dataset archive; it only reads CSV and text files.
"""
from __future__ import annotations

EXIT_OK, EXIT_INVALID, EXIT_INTEGRITY = 0, 2, 3


class DatasetError(Exception):
    """Error with a stable code (`E_...`) and a process exit code (2 invalid input, 3 integrity failure)."""

    def __init__(self, code: str, message: str, exit_code: int = EXIT_INVALID):
        super().__init__(f"{code}: {message}")
        self.code = code
        self.exit_code = exit_code
