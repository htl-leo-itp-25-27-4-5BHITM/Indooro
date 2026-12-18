## MODIFIED Requirements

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
