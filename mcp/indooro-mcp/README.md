# indooro-mcp

Local proof of concept: MCP (stdio) access to read functions of the Indooro admin API, with the rights of one
signed-in staff user. Loopback addresses only. Design: `openspec/changes/add-admin-mcp-server-poc/design.md`.

## Start

Needs JDK 17 or newer (CI and local builds use 21) and the running local stack.

```bash
mvn -B package
```

```bash
java -jar target/indooro-mcp-0.1.0-SNAPSHOT-runner.jar
```

| Variable | Default |
|---|---|
| `INDOORO_MCP_BACKEND_URL` | `http://127.0.0.1:8080` |
| `INDOORO_MCP_KEYCLOAK_URL` | `http://127.0.0.1:8180` (use the host the backend trusts as issuer) |
| `INDOORO_MCP_REALM` / `INDOORO_MCP_CLIENT_ID` | `indooro` / `indooro-admin-web` |
| `INDOORO_MCP_CLIENT_SECRET`, `INDOORO_MCP_USERNAME`, `INDOORO_MCP_PASSWORD` | required |

Tools: `list_stores`, `check_store_readiness`, `search_store_products`, `analyze_store_layout`,
`check_beacon_configuration`, `find_unroutable_products`. All read only.

## Smoke check against the local stack

```bash
python3 -I smoke/smoke.py
```

It needs `KC_ADMIN_WEB_CLIENT_SECRET`, `KC_DEMO_ADMIN_PASSWORD` and `KC_DEMO_STORE_PASSWORD` in the environment.
Setup step: the seed gives `indooro-store` no access assignment. The script creates a `store-manager` assignment
for `DEMO-MITTE` through `POST /api/admin/access-assignments` if no active one exists. It changes nothing else.
