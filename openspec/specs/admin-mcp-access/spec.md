# admin-mcp-access Specification

## Purpose
Local proof of concept that lets an AI client use selected admin functions through the Model Context Protocol: a separate adapter (`mcp/indooro-mcp`) over the admin REST API, stdio transport, loopback only, with the rights of one signed-in staff user. Read tools plus one gated preparation that never applies data. Not for production use.
## Requirements
### Requirement: MCP tools act with the rights of one staff user
The MCP adapter SHALL call the protected REST API with the token of one signed-in staff user and SHALL NOT widen the role or the store and region scope of that user.

#### Scenario: Store manager asks for a foreign store
- **GIVEN** the adapter is signed in as a `store-manager` of store A
- **WHEN** a client calls `check_store_readiness` for store B
- **THEN** the tool returns an access error and no data of store B

### Requirement: MCP tools reuse backend results
Tools SHALL take readiness, coverage, reachability and import validation results from the backend and SHALL keep the backend finding codes. They SHALL NOT compute their own verdicts for these rules.

#### Scenario: Readiness matches the admin panel
- **GIVEN** a store with blocking findings
- **WHEN** a client calls `check_store_readiness`
- **THEN** status, counts and finding codes equal the report of `GET /api/stores/{storeId}/readiness`

### Requirement: Unroutable products are explained
`find_unroutable_products` SHALL list each product whose layout code matches no shelf of the active layout, with its code and the existing shelf codes that share its leading segment.

#### Scenario: Product points to a missing shelf
- **GIVEN** a product with a `PRODUCT_NO_SHELF` finding
- **WHEN** a client calls `find_unroutable_products`
- **THEN** the result contains the product id, name, layout code and candidate shelf codes, or states that no candidate exists

### Requirement: Import preparation is gated and never applies
The adapter SHALL list write tools only up to the configured write level (`INDOORO_MCP_WRITE_LEVEL`: `off` by default, `edit`, `full`); a tool above the level SHALL NOT be listed and SHALL refuse a direct call. `prepare_product_import` SHALL be listed at level `edit` or `full`, and, for compatibility, at level `off` when `INDOORO_MCP_ALLOW_PREPARE=true`. `prepare_product_import` SHALL create a validated import session and SHALL NOT apply it. Applying a session, and every tool of level `full`, SHALL be two-step: a call without a confirm token SHALL change nothing and SHALL return a preview and a one-time token bound to the tool name and arguments, valid for 10 minutes; only a call with a valid token SHALL execute.

#### Scenario: Default configuration
- **WHEN** a client lists the tools of an adapter with default configuration
- **THEN** no write tool is listed, `prepare_product_import` included

#### Scenario: Preparation is enabled
- **GIVEN** `INDOORO_MCP_ALLOW_PREPARE=true`, level `off`, and the user may import
- **WHEN** a client lists the tools and prepares a correction for one product
- **THEN** `prepare_product_import` is the only write tool listed, the result names the session and planned actions, and the stored product is unchanged

#### Scenario: Level edit hides destructive tools
- **GIVEN** level `edit`
- **WHEN** a client lists the tools
- **THEN** `create_store`, `upsert_product` and `apply_product_import` are listed, `release_store`, `archive_store` and `delete_product` are not

#### Scenario: Destructive call without token changes nothing
- **GIVEN** level `full`
- **WHEN** a client calls `archive_store` without `confirm_token`
- **THEN** the result is a preview with the current state of the store and a token, and the store is unchanged

#### Scenario: Token is bound, single use and expires
- **GIVEN** a token from a preview of `delete_product` for product 7
- **WHEN** the token is used for product 8, used a second time, or used after 10 minutes
- **THEN** the call is refused with a plain error code and nothing is deleted

### Requirement: The proof of concept stays local
The adapter SHALL refuse to start when the configured backend or identity provider is not on a loopback address. It SHALL NOT offer tools for SQL, files, shell commands, access assignments, roles, regions, search index administration, retention or logs. Tools that publish, release, withdraw, archive, restore, activate or delete SHALL be listed only at level `full`. Every write SHALL be logged to stderr as one line with tool, target ids and result, and SHALL NOT log tokens or passwords. The rights of the signed-in user SHALL NOT be widened.

#### Scenario: Remote backend is configured
- **GIVEN** the backend address names a remote host
- **WHEN** the adapter starts
- **THEN** it exits with an error that names the rejected setting and contains no secret

#### Scenario: Full level lists release and archive
- **GIVEN** level `full`
- **WHEN** a client lists the tools
- **THEN** `release_store`, `archive_store` and `delete_product` are listed, and no tool for SQL, files, shell, access assignments, roles, regions, search index, retention or logs exists

#### Scenario: Invalid level
- **GIVEN** `INDOORO_MCP_WRITE_LEVEL=everything`
- **WHEN** the adapter starts
- **THEN** it exits with an error that names the variable

