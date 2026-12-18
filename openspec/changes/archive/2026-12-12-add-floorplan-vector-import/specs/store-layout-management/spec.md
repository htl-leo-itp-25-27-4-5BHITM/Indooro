## ADDED Requirements

### Requirement: Imported layouts are saved only as drafts
`POST /api/stores/{storeId}/layout/versions` SHALL accept the optional field `importSource` (`kind` one of `SVG` or `RASTER_TRACE`, with `PDF` allowed only once the optional later stage is implemented; `fileName` at most 150 characters; `sha256` 64 hexadecimal characters; `proposalCount` and `acceptedCount` non-negative integers). When `importSource` is present the server SHALL reject `activate` null or true with HTTP 400, SHALL store the version as DRAFT, SHALL NOT archive or change the active version, and SHALL write an audit entry that states the import source. A malformed `importSource` SHALL be answered with HTTP 400 and nothing SHALL be stored. Requests without `importSource` SHALL behave as before.

#### Scenario: Activation attempt with import source
- **GIVEN** a store without an active layout
- **WHEN** a client saves a layout with `importSource` and `activate` omitted
- **THEN** the response is HTTP 400 and no version is created

#### Scenario: Draft with import source
- **GIVEN** a store with an active version 3
- **WHEN** a client saves with `importSource` and `activate=false`
- **THEN** version 4 is created as DRAFT, version 3 stays ACTIVE and the audit log names file name and SHA-256

#### Scenario: Legacy client
- **WHEN** a client saves without `importSource` and with `activate` omitted for a store without active layout
- **THEN** the version is activated as before
