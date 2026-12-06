"""One adapter per dataset: `convert(entry, root) -> Result`. Parsing is strict and read-only; nothing is executed."""
from __future__ import annotations

from . import pascacio, uci, uji

ADAPTERS = {"uji-ble-db": uji.convert, "pascacio-ble-range": pascacio.convert, "uci-ibeacon-waldo": uci.convert}
