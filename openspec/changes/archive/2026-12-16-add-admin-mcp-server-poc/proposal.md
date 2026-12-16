## Why

Sprint goal: plan an MCP server through which AI agents use functions of the admin platform. Store set-up work today means reading several admin pages and combining them by hand: which products have no shelf, which beacons are registered but not placed, what blocks the pilot. All facts are available from protected REST endpoints, but no AI client can use them.

## What Changes

- **Sprint deliverable (planning):** architecture, security model, tool catalogue and rollout stages in `design.md`.
- **Additional experiment (implementation):** a separate Quarkus module `mcp/indooro-mcp` that exposes a small set of MCP tools and calls the existing REST API as a signed-in staff user.
  - Read tools: `list_stores`, `check_store_readiness`, `search_store_products`, `analyze_store_layout`, `check_beacon_configuration`, `find_unroutable_products`.
  - One gated tool, off by default: `prepare_product_import` creates an import session (validation plan). It never applies it.
- The proof of concept works only against a backend on the loopback interface.
- No SQL, file system or shell tool. No tool that publishes, releases, archives, deletes or applies.

## Capabilities

### New Capabilities

- `admin-mcp-access`: access of AI clients to admin functions through MCP.

### Modified Capabilities

- None.

## Impact

- New: `mcp/indooro-mcp` (own `pom.xml`, own tests), CI job, entry in `.github/test-inventory.json`, agent page pointer in `AGENTS.md`.
- Backend, database, contract, Kubernetes: unchanged.
- Not in this change: deployment, remote HTTP endpoint, OAuth client registration, write tools beyond import preparation.
