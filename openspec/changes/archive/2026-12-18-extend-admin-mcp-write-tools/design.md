## Context

The adapter (`mcp/indooro-mcp`, stdio, loopback, one signed-in user) was built as a read-mostly proof of concept. The owner now wants write access for all routine admin work. Rights stay with the backend: the adapter adds no permission.

## Decisions

### D1 Write level

`INDOORO_MCP_WRITE_LEVEL` is `off` (default), `edit` or `full`; any other value stops the start with an error that names the variable. A `ToolFilter` removes every tool above the level from `tools/list`; each tool additionally checks the level when called (fail closed, also for calls to tools that were never listed). `INDOORO_MCP_ALLOW_PREPARE=true` with level `off` lists only `prepare_product_import`, as before.

### D2 Two-step for destructive, publishing and live-data tools

A call without `confirm_token` performs reads only and returns the preview: the current state of the target, what will change, and for `release_store` the readiness findings of the backend. It also returns a token and its expiry. A call with the token executes. The token is random (128 bit), kept in memory, valid 10 minutes, usable once, and bound to the tool name and the canonical arguments (resolved ids, sorted keys). At execution the adapter reads the target again and refuses with `PREVIEW_OUTDATED` when it differs from what the preview showed. Wrong, reused, expired or mismatching token: a tool error with a plain code (`CONFIRM_TOKEN_UNKNOWN`, `_USED`, `_EXPIRED`, `_MISMATCH`); nothing is executed. A mismatch burns the token. The model cannot mint a token; it only gets one from a preview, so this is a speed bump and a binding to what was shown, not authentication. The real approval is the client's per-call approval.

### D3 Tool to endpoint mapping

Every tool maps to one existing REST resource; none was skipped.

| Tool | Endpoint |
|---|---|
| `create_store`, `update_store` | `POST /api/stores`, `PUT /api/stores/{id}` (update reads the store and merges, the PUT needs the full request) |
| `release_store`, `withdraw_store`, `archive_store` | `PATCH /api/stores/{id}/release`, `/withdraw`, `/archive` |
| `upsert_product`, `delete_product` | `POST /api/admin/products`, `DELETE /api/admin/products/{id}?storeId=` |
| `prepare_product_import`, `apply_product_import`, `discard_product_import`, `rollback_product_import` | `POST`, `.../{id}/apply`, `DELETE .../{id}`, `.../{id}/rollback` under `/api/stores/{id}/catalog/import-sessions` |
| `create_beacon`, `update_beacon`, `assign_beacon`, `release_beacon`, `archive_beacon` | `POST /api/beacons`, `PUT /api/beacons/{id}`, `POST .../assign`, `POST .../release`, `PATCH .../archive` |
| `get_layout`, `save_layout_version`, `activate_layout_version`, `restore_layout_version` | `GET /api/stores/{id}/layout/current` and `/versions[/{layoutId}]`, `POST .../versions` (always `activate=false`), `POST .../versions/{layoutId}/activate`, `.../restore` |
| `create_category`, `update_category` | `POST /api/categories?createOnly=true`, `PUT /api/categories/{code}` (categories are global, admin only) |
| `create_offer`, `update_offer`, `withdraw_offer` | `POST`, `PUT .../{offerId}`, `POST .../{offerId}/withdraw` under `/api/stores/{id}/offers` |

Category codes are 1 to 999 (backend rule), enforced in the adapter with a clear message. `apply_product_import` always sends `removeMissing=false` and `confirmChanged` from the session summary, and waits up to 30 s because the backend applies in the background. The region of `create_store` is looked up with the read endpoint `GET /api/regions` inside the adapter; no region tool is offered.

### D4 What stays out

No tools for access assignments, roles, regions, search index administration, retention or logs; no SQL, file or shell tool. No bulk endpoints (`/bulk`, inventory import): one item per call keeps the preview meaningful.

### D5 Error handling and logging

Backend errors stay as today: status plus a plain error code, never backend text. Database text in results stays marked untrusted and cut. Every write (and every preview) prints one line to stderr: tool, phase, target ids, result status or code. Tokens, passwords and request bodies are never logged.

### D6 Local only

Loopback check at start is unchanged. Remote use is a plan in the README, not code.

## Risks

- A product name can ask the model to delete things. Mitigations: level, listing, two-step, client approval, user rights. Residual: with level `full` and auto-approved tools a successful injection can still do what the user may do. Mitigation advice: do not auto-approve `full` tools.
- `apply_product_import` changes live product data; it needs `confirmChanged` equal to the session's changed count, taken from the backend summary.
