## ADDED Requirements

### Requirement: Product documents may record availability and a temporary relocation
A product document SHALL support the optional fields `availability` (`UNAVAILABLE` or `RELOCATED`; absent means available and in place), `availabilityReason` (`OUT_OF_STOCK` or `DISCONTINUED`, only with `UNAVAILABLE`), `relocatedLayoutCode` (only with `RELOCATED`) and `availabilityUpdatedAt` (set by the server). The home `layoutCode` SHALL NOT be changed by recording availability, and the product id SHALL stay unchanged.

#### Scenario: Product without availability fields
- **GIVEN** an existing product document without any availability field
- **WHEN** it is read, searched or shown in the app
- **THEN** it is treated as available and in place and its behaviour is unchanged

#### Scenario: Unavailable product keeps its identity
- **GIVEN** product 12 with `layoutCode` `310/1/1/1`
- **WHEN** it is marked `UNAVAILABLE` with reason `OUT_OF_STOCK`
- **THEN** id, name, price and `layoutCode` of the document are unchanged and the four availability fields are set

#### Scenario: Available product has no new response keys
- **GIVEN** a product without availability fields
- **WHEN** it is returned by a public read, search or the admin list
- **THEN** the JSON contains none of `availability`, `availabilityReason`, `relocatedLayoutCode`, `availabilityUpdatedAt`, not even as `null`

#### Scenario: Unknown stored status is treated as available
- **GIVEN** a document whose `availability` holds a value that is not `UNAVAILABLE` or `RELOCATED`
- **WHEN** a public read returns it
- **THEN** it is handled as available and in place

### Requirement: Public product reads show relocated products at their current place
Public product reads (`GET /api/products`, `/api/products/search`, `/api/products/{id}` and `/api/products/by-ids`) SHALL return a `RELOCATED` product with `layoutCode` set to its `relocatedLayoutCode` and `availability` `RELOCATED`. An `UNAVAILABLE` product SHALL be returned with its home `layoutCode`, `availability` and `availabilityReason`. A `RELOCATED` product without a usable target SHALL be returned as available at its home shelf. Admin reads SHALL return the stored fields unchanged.

#### Scenario: Relocated product in a public read
- **GIVEN** product 12 with home `layoutCode` `310/1/1/1`, `availability` `RELOCATED` and `relocatedLayoutCode` `520/2/3/1`
- **WHEN** a client calls `GET /api/products/12?storeCode=S1`
- **THEN** the response has `layoutCode` `520/2/3/1` and `availability` `RELOCATED`

#### Scenario: Relocated product in the admin read
- **GIVEN** the same product
- **WHEN** an admin calls `GET /api/admin/products/12?storeCode=S1`
- **THEN** the response has `layoutCode` `310/1/1/1` and `relocatedLayoutCode` `520/2/3/1`

#### Scenario: Unavailable product is still found
- **GIVEN** product 12 is `UNAVAILABLE` with reason `DISCONTINUED`
- **WHEN** a client searches for its name
- **THEN** the product is in the result with `availability` `UNAVAILABLE` and `availabilityReason` `DISCONTINUED`

#### Scenario: Damaged relocation
- **GIVEN** a document with `availability` `RELOCATED` and no `relocatedLayoutCode`
- **WHEN** a public read returns it
- **THEN** it is returned at its home `layoutCode` as available

### Requirement: Public product reads can fetch several products by id
The system SHALL provide `GET /api/products/by-ids` with the query parameter `ids` (comma separated product ids, at most 100) and the same store parameters and fail-closed store scope as the other public product reads. Missing products SHALL be absent from the result, the products SHALL be returned in the shopper view, and more than 100 ids or a non-numeric id SHALL be answered with HTTP 400.

#### Scenario: Refresh the places of a list
- **GIVEN** a store with products 1, 2 and 3 where product 2 is `RELOCATED`
- **WHEN** a client calls `GET /api/products/by-ids?ids=1,2,3,99&storeCode=S1`
- **THEN** the response lists products 1, 2 and 3, product 2 with its temporary `layoutCode`, and no entry for 99

#### Scenario: Too many ids
- **WHEN** a client sends 101 ids
- **THEN** the response is HTTP 400 and nothing is read

#### Scenario: No store named
- **GIVEN** no default store is configured
- **WHEN** a client calls the endpoint without a store parameter
- **THEN** only legacy documents without `storeCode` can be returned, never products of a store

### Requirement: Admin product list can filter by availability
The paged admin product list SHALL accept an optional `availability` filter with the values `AVAILABLE`, `UNAVAILABLE` and `RELOCATED`; `AVAILABLE` SHALL select products without an availability value. The filter SHALL be refused with HTTP 400 for the un-paged list form and for any other value.

#### Scenario: Filter unavailable products
- **GIVEN** a store with 3 `UNAVAILABLE`, 1 `RELOCATED` and 20 other products
- **WHEN** an admin requests page 0 with `availability=UNAVAILABLE`
- **THEN** the page total is 3

#### Scenario: Filter available products
- **GIVEN** the same store
- **WHEN** an admin requests `availability=AVAILABLE`
- **THEN** the page total is 20

#### Scenario: Invalid value
- **WHEN** an admin requests `availability=SOLD`
- **THEN** the response is HTTP 400
