# indooro-mcp

Local proof of concept: MCP (stdio) access to read functions of the Indooro admin API, with the rights of one
signed-in staff user. Loopback addresses only. Design: `openspec/changes/archive/2026-12-16-add-admin-mcp-server-poc/design.md`.

## Start

Needs JDK 17 or newer (CI and local builds use 21), Maven and the running local stack (backend `127.0.0.1:8080`,
Keycloak `127.0.0.1:8180`).

```bash
mvn -B package          # once
mcp/indooro-mcp/run.sh  # the one start command
```

`run.sh` reads `KC_ADMIN_WEB_CLIENT_SECRET` and `KC_DEMO_ADMIN_PASSWORD` from the repository's local `.env` (or the file
in `INDOORO_ENV_FILE`) into the adapter's environment. It prints no values and runs as `indooro-admin` unless
`INDOORO_MCP_USERNAME` is set. It builds the jar if missing.

| Variable | Default |
|---|---|
| `INDOORO_MCP_BACKEND_URL` | `http://127.0.0.1:8080` |
| `INDOORO_MCP_KEYCLOAK_URL` | `http://127.0.0.1:8180` (use the host the backend trusts as issuer) |
| `INDOORO_MCP_REALM` / `INDOORO_MCP_CLIENT_ID` | `indooro` / `indooro-admin-web` |
| `INDOORO_MCP_CLIENT_SECRET`, `INDOORO_MCP_USERNAME`, `INDOORO_MCP_PASSWORD` | required |

Gate: `INDOORO_MCP_ALLOW_PREPARE=true` (default off) lists the seventh tool `prepare_product_import`. The example
config sets it to `"false"`; to use the tool, change that value to `"true"` in your copy (or export the variable
before `run.sh`). The tool also refuses to run itself when the gate is off.

`INDOORO_MCP_PREPARE_LIMIT` (default 1, maximum 3): how many import sessions one adapter start may prepare. Reason:
the backend (`CatalogImportService`, `MAX_OPEN_SESSIONS = 3`) keeps at most 3 open import sessions per store and
**discards the oldest open one when a new one is created**. Every prepared session can therefore evict a session that
a person has not reviewed yet. When the limit is reached the tool returns an error; a person reviews or discards the
session in the admin panel, then the adapter is restarted. When applying a session, do not tick "remove missing
products": the session only names the corrected products.

Backend and Keycloak addresses must be `localhost`, `127.0.0.1` or `[::1]`, and the name must also resolve to
loopback addresses only.

Tools: `list_stores`, `check_store_readiness`, `search_store_products`, `analyze_store_layout`,
`check_beacon_configuration`, `find_unroutable_products`. All read only. Gated: `prepare_product_import(store,
corrections[{productId, layoutCode}])` takes name and price of each product from the backend, creates an import
session and returns its id, the per-row plan (action, reason code) and `applied: false`. It never applies.

## Smoke check against the local stack

```bash
python3 -I smoke/smoke.py
```

It needs `KC_ADMIN_WEB_CLIENT_SECRET`, `KC_DEMO_ADMIN_PASSWORD` and `KC_DEMO_STORE_PASSWORD` in the environment.
Setup step: the seed gives `indooro-store` no access assignment. The script creates a `store-manager` assignment
for `DEMO-MITTE` through `POST /api/admin/access-assignments` if no active one exists. It changes nothing else.

## Demo in 5 minutes (Claude Code)

1. Stack is running; `mvn -B package` done (about 1 minute once).
2. Copy `claude-mcp.example.json`, replace the absolute path of `run.sh`. It contains no secret. The gate is off in
   the example. For the preparation step set `INDOORO_MCP_ALLOW_PREPARE` to `"true"` in your copy.
3. Ask, in German. Only read tools are pre-approved; `prepare_product_import` is deliberately not in
   `--allowedTools`, so the client asks the person before it runs:

```bash
claude -p --mcp-config my-mcp.json --strict-mcp-config \
  --allowedTools "mcp__indooro__find_unroutable_products,mcp__indooro__analyze_store_layout,mcp__indooro__check_store_readiness" \
  "Welche Produkte im Demo Markt Mitte sind nicht navigierbar, und warum? Bereite eine Korrektur vor."
```

   In non-interactive `-p` mode there is nobody to ask, so the call is denied; run the same request interactively
   (`claude --mcp-config my-mcp.json --strict-mcp-config`) to approve the preparation step by hand.

4. Expected: the model calls `find_unroutable_products` and `analyze_store_layout`, names the two products of the
   demo seed (`PRODUCT_NO_SHELF`, ids 9100011 and 9100012) and explains the missing shelf codes. Compare with the
   readiness page of the store in the admin panel (same finding codes). It prepares a session only for a shelf it
   can justify, and may refuse: the demo layout has no matching shelf, which is a correct answer.
5. A prepared session shows up under the store's catalog import in the admin panel. A person applies or discards it
   there. Products stay unchanged until then.

## Limits

- Local proof of concept: stdio, loopback addresses only, one user per start, no deployment.
- Rights are those of the configured user; a `store-manager` gets 403 for foreign stores.
- Lists are capped (stores 50, products 50, findings 50, unroutable 25) and say when cut. Readiness scans the catalogue; it is slow for large stores.
- Shelf candidates are facts about the layout, not a statement where a product stands. The model can still conclude wrongly; answers carry codes and ids to check.
- Product names, labels, messages and codes are database text and may look like instructions. Results are structured, free text is cut to a fixed length and codes that do not match `[0-9A-Za-z/_.:-]{1,40}` are replaced by `[invalid-code]`. **Truncation is not a prompt-injection mitigation**: a short text can still be an instruction. The real protection is that no tool can apply data, delete or change live products, and that the one write (`prepare_product_import`) is gated, limited and approved by the person.
- Error texts from the backend are not passed on (only status and a plain error code); answers larger than 8 MiB are refused.
- No accuracy claim about positioning. Not wired into the apps.

## Sprint planning vs. experiment

| Planning (committed, in the OpenSpec change) | Experiment (not promised) |
|---|---|
| Local stdio adapter, six read tools, gated import preparation, smoke and CI tests | Whether a model's answers help real staff; how good its proposed corrections are |
| Rights stay in the backend; the adapter adds no new permission | Remote or shared use, other clients, more tools (apply, layout edits) |
| Demo with a German request and a recorded tool list | Anything beyond one store and one user |

Applying, remote access and write tools are explicitly out of scope until the proof of concept is judged.
