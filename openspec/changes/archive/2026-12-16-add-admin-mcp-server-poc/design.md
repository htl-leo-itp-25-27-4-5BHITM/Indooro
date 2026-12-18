## Context

Checked on 2026-12-16 at commit e6b3f0ab.

- Backend: Quarkus 3.6.0, Java 17. Business rules live in services behind JAX-RS resources. `@RolesAllowed` guards the resources and `AdminAccessService` enforces store and region scope. OIDC runs as `hybrid`, so the API accepts bearer tokens.
- `quarkus-mcp-server` releases and their Quarkus version (from the parent POMs on Maven Central): 1.0.0 with 3.20.0, 1.13.2 with 3.33.3, 2.1.1 with 3.40.1.2. The current 3.0 line is a pre-release. None matches Quarkus 3.6.

## Goals / Non-Goals

**Goals:** reuse existing rules without copying them; keep every existing permission check effective; show one complete, useful task with a real MCP client; leave the live backend untouched.

**Non-Goals:** production operation, remote access, autonomous changes to live store data.

## Decisions

### D1 Separate adapter, not an extension inside the backend

| Option | For | Against |
|---|---|---|
| In the backend | direct service calls, one deployment | needs a Quarkus upgrade across many minor versions on the live system; adds an attack surface to the process that serves shoppers |
| Separate Quarkus adapter over REST (chosen) | no backend change; every call passes the same role, scope, validation and audit path as the admin panel; can be switched off alone | one more process; tools are limited to what REST offers |
| Adapter in TypeScript or Python | fast to write | another stack for the team; no gain here |

Revisit when the backend has been upgraded for other reasons.

### D2 Versions

Start with `quarkus-mcp-server` 1.13.2 on Quarkus 3.33.3, the pairing its parent POM declares. Pin both exactly. If the build shows an incompatibility, use 2.1.1 with its declared Quarkus version and record it here.

### D3 stdio now, HTTP with OAuth later

The proof of concept uses stdio: the client starts the process, no port is open, and credentials come from the environment of that process. Tool classes stay independent of the transport.

Target for remote use is streamable HTTP with OAuth: the adapter is a protected resource with its own audience in Keycloak, users sign in through the authorization code flow with PKCE, and the adapter gets a backend token by token exchange. Forwarding a token that was issued for another audience is not acceptable there. The live Keycloak is 24 and the local one 26, so token exchange must be tested on the version in use before that stage.

### D4 Identity

The adapter signs in as one named staff user of the local realm and renews the token itself. Rights are exactly the rights of that user; the adapter has no service account with wider access. The direct-grant login is accepted only for the local realm. Secrets come from the environment, are never logged and never appear in tool results.

The adapter refuses to start when the backend or Keycloak address is not a loopback address.

### D5 Tools return answers, not raw dumps

Each tool returns a compact structured result plus a short text. Lists are capped and state when they were cut. Findings keep the codes of the backend (`PRODUCT_NO_SHELF`, `LOW_BEACON_COVERAGE`), so an answer can be checked in the admin panel. The adapter joins and filters; it does not recompute readiness, coverage or routability.

| Tool | REST source | Use |
|---|---|---|
| `list_stores` | `GET /api/stores` | find a store by name, code or town |
| `check_store_readiness` | `GET /api/stores/{id}/readiness` | verdict, blockers, warnings, next steps |
| `search_store_products` | `GET /api/admin/products?storeId=` | products with shelf position |
| `analyze_store_layout` | `GET /api/stores/{id}/layout/current` | size, shelves with codes, entrances, beacons |
| `check_beacon_configuration` | `GET /api/stores/{id}/beacons`, layout, readiness findings | registered, placed, missing on either side |
| `find_unroutable_products` | readiness findings, products, layout | affected products with the existing shelf codes as candidates |
| `prepare_product_import` (gated) | `POST /api/stores/{id}/catalog/import-sessions` | validated plan that a person reviews and applies |

A candidate shelf is a fact about the layout, not a recommendation that the product stands there. The tool description says so.

### D6 Write gate

`prepare_product_import` is registered only with `INDOORO_MCP_ALLOW_PREPARE=true`. It stores an import session but changes no product. Applying stays in the admin panel, where the existing confirmation and audit apply.

### D7 Text from the database is data

Product names and notes can contain text that looks like an instruction. Results are structured, free text is length-limited, and the tool set contains no action whose misuse would change live data.

## Risks / Trade-offs

- REST shapes can drift. Contract tests use recorded responses from the local stack, and one smoke test runs against the real stack.
- The model can still draw a wrong conclusion. Results carry codes and ids for checking.
- The readiness call scans the catalogue and is slow for large stores. No tool runs it for several stores at once.

## Rollout stages

1. This proof of concept: local, stdio, read tools and gated preparation.
2. After a team decision: HTTP with OAuth in a test environment, per-user rights, rate limit, audit field for the MCP channel.
3. Only with evidence from stage 2: further tools, each in its own change.

## Open Questions

- Does the team want the remote stage at all, and who operates it?
- Which store roles may use AI clients on real store data?

## Hardening decisions (sprint 3, review findings)

- **Prepare limit.** `CatalogImportService` keeps 3 open sessions per store and discards the oldest on creation. One adapter start therefore prepares at most `INDOORO_MCP_PREPARE_LIMIT` sessions (default 1, max 3); more is a tool error. The tool description, Javadoc and README state the eviction. The tool also checks the gate itself (fail closed), besides `PrepareGate`.
- **Database text.** Every string copied into a result is length-limited; codes must match `[0-9A-Za-z/_.:-]{1,40}` (identity keys 48, they hold UUID, major, minor) or become `[invalid-code]`. City and names are free text and only cut. This limits size; it is not a prompt-injection defence, and the docs say so.
- **Backend errors.** `detail` from the backend is not passed on. 400/403/404 get fixed texts plus the backend error `code` if it is a plain code. Answers above 8 MiB are refused.
- **Loopback.** Besides the host allowlist, the host is resolved and every address must be loopback.
- **Demo.** The example config has the gate off; the demo does not pre-approve `prepare_product_import`.
