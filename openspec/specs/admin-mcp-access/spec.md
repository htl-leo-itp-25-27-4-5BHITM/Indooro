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
The adapter SHALL offer `prepare_product_import` only when it is enabled by configuration. The tool SHALL create a validated import session and SHALL NOT apply it.

#### Scenario: Default configuration
- **WHEN** a client lists the tools of an adapter with default configuration
- **THEN** `prepare_product_import` is not listed

#### Scenario: Preparation is enabled
- **GIVEN** preparation is enabled and the user may import
- **WHEN** a client prepares a correction for one product
- **THEN** the result names the session and planned actions, and the stored product is unchanged

### Requirement: The proof of concept stays local
The adapter SHALL refuse to start when the configured backend or identity provider is not on a loopback address, and SHALL NOT offer tools for SQL, files, shell commands, publishing, releasing, archiving or deleting.

#### Scenario: Remote backend is configured
- **GIVEN** the backend address names a remote host
- **WHEN** the adapter starts
- **THEN** it exits with an error that names the rejected setting and contains no secret

