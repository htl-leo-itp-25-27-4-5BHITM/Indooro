## MODIFIED Requirements

### Requirement: Shared HTTP contract is documented as OpenAPI
The project SHALL maintain `openspec/specs/shared-api/openapi.yaml` as an OpenAPI 3.1 document that lists every HTTP route implemented under `backend/indooro_server/src/main/java/at/htl/resource`, with parameters, request bodies, response schemas, error responses, and an access class per operation. A change that adds, removes, or alters a route or a DTO field SHALL update the document in the same change. `openapi.yaml` is hand-written and the authoritative file; `api/openapi/indooro-mobile.yaml`, `admin-ui/src/api/generated/schema.d.ts` and the `types/api.d.ts` files under `backend/indooro_server/src/main/resources/META-INF/resources/` are generated from it and SHALL NOT be edited by hand.

The build SHALL compare every operation’s `x-indooro-access` with the effective resource annotation. A method-level annotation SHALL take precedence over a class-level default.

#### Scenario: A DTO field is added
- **GIVEN** a change adds `openingHours` to `MobileStoreSummary`
- **WHEN** the change is implemented
- **THEN** `openapi.yaml` lists `openingHours` in the `MobileStoreSummary` schema

#### Scenario: The contract is reviewed
- **GIVEN** a reviewer wants to know which routes the iOS client may call anonymously
- **WHEN** the reviewer reads `openapi.yaml`
- **THEN** every operation carries the extension `x-indooro-access` as `public` for `@PermitAll`, `authenticated` for `@Authenticated`, or `role:` followed by the pipe-separated role names from `@RolesAllowed`

#### Scenario: An operation documents a different access class
- **GIVEN** a resource method inherits or overrides its class-level access annotation
- **WHEN** the contract job compares the operation with the effective annotation
- **THEN** the job fails if the documented access class is missing or differs

### Requirement: Client types are generated from the contract
The filtered iOS contract `api/openapi/indooro-mobile.yaml` SHALL be generated from the reviewed contract by `scripts/export-mobile-openapi.mjs` (operations whose `x-indooro-consumers` include `ios`; 20 at version `2026.12.18.1`) and SHALL be the input for the Swift wire types generated with `swift-openapi-generator`, and the Admin UI SHALL type-check its API usage against TypeScript declarations generated from the reviewed contract. Generated files SHALL be reproducible and checked in CI.

#### Scenario: The contract changes a schema
- **GIVEN** a change adds `openingHours` to `MobileStoreSummary`
- **WHEN** the generators run
- **THEN** the Swift type and the TypeScript declaration contain `openingHours` and the CI up-to-date check passes only if the regenerated files are committed

#### Scenario: Admin code reads a missing field
- **GIVEN** `app.js` reads `layout.active` from `LayoutVersionSummary`
- **WHEN** `npm run admin:typecheck` runs
- **THEN** the type check reports that `active` does not exist
