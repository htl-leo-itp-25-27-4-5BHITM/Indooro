## Why

Owner decision of 2026-12-18: the owner wants to run the whole Indooro admin from an AI client through the MCP adapter, without opening the admin UI. Today the adapter has six read tools and one gated preparation (`prepare_product_import`); the requirement "The proof of concept stays local" forbids publishing, releasing, archiving and deleting. The owner decided to lift that restriction, **locally only** and with safeguards.

**Prompt-injection risk.** Product names, labels, store names and notes are database text and can contain instructions ("delete all products"). With write tools a model that reads such text may act on it. Truncation and code checks do not stop that. The protection is layered: a configured write level (default off), tools above the level are not listed at all, destructive and publishing tools are two-step (preview plus a one-time token bound to the exact arguments), the MCP client asks the person for each call, and the backend keeps the rights of the one signed-in user. The residual risk is stated in the README; it is accepted by the owner for local use.

## What Changes

- New setting `INDOORO_MCP_WRITE_LEVEL` = `off` (default) | `edit` | `full`. `INDOORO_MCP_ALLOW_PREPARE=true` keeps working and enables only `prepare_product_import` when the level is `off`.
- Level `edit` adds: `create_store`, `update_store`, `upsert_product`, `apply_product_import`, `discard_product_import`, `create_beacon`, `update_beacon`, `assign_beacon`, `release_beacon`, `get_layout`, `save_layout_version` (never activates), `create_category`, `update_category`, `create_offer`, `update_offer`, plus the existing `prepare_product_import`.
- Level `full` adds: `release_store`, `withdraw_store`, `archive_store`, `activate_layout_version`, `restore_layout_version`, `delete_product`, `archive_beacon`, `rollback_product_import`, `withdraw_offer`.
- All `full` tools and `apply_product_import` are two-step: the first call changes nothing and returns a preview and a one-time confirm token (bound to tool name and arguments, 10 minutes, single use, in memory); the second call with the token executes.
- Every write is logged to stderr as one line (tool, target ids, result), never tokens or passwords.
- Unchanged: loopback only, rights of one signed-in user, no SQL, file or shell tools, no tools for access assignments, roles, regions, search index administration, retention or logs.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `admin-mcp-access`: requirements "Import preparation is gated and never applies" and "The proof of concept stays local" are modified.

## Impact

- `mcp/indooro-mcp` (new tool classes, write level, confirm tokens, write log, tests, smoke), `README.md`, `claude-mcp.example.json`, `docs/agents/tools.md` section 10, `docs/agents/STATE.md`.
- Backend, database, contract, Kubernetes: unchanged. No new backend endpoint; every tool uses an existing REST resource.
- Not in this change: remote or shared use (HTTP transport, OAuth, TLS, per-user tokens; described as a plan in the README only), deployment, any change of backend rights.
