## 1. Level and tokens

- [x] 1.1 `INDOORO_MCP_WRITE_LEVEL` in `Settings`, tool filter `WriteGate`, fail-closed check in every write tool.
- [x] 1.2 `ConfirmTokens` (bound, 10 minutes, single use) and `WriteLog` (one stderr line per write); unit tests for level filtering, binding, expiry, single use.

## 2. Edit tools

- [x] 2.1 Backend client: PUT, PATCH, DELETE, 2xx answers, error codes for 409 and 422.
- [x] 2.2 Store, product, beacon, category, offer, import tools and `get_layout` / `save_layout_version` with tests against the fake backend.

## 3. Full tools

- [x] 3.1 Two-step tools: release, withdraw, archive store; activate, restore layout version; delete product; archive beacon; roll back import; withdraw offer; apply import (level edit).

## 4. Proof

- [x] 4.1 Write smoke against the local stack (`TEST-` store, cleanup by archiving).
- [x] 4.2 Run with a fresh `claude -p`, level `full`, German request; transcript saved, backend state checked through REST.

## 5. Documentation

- [x] 5.1 `README.md` (levels, two-step, try it, honest limits, remote plan), `claude-mcp.example.json`, `docs/agents/tools.md` section 10, `docs/agents/STATE.md`.
