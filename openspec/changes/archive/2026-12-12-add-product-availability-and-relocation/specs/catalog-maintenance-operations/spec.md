## ADDED Requirements

### Requirement: Store staff can record availability and relocation of products in bulk
The system SHALL provide `POST /api/admin/products/availability` for a store named by `storeId` or `storeCode`, accepting 1 to 500 items that each address one product by `id` or by `productKey` (exactly one) and set `availability` to `AVAILABLE`, `UNAVAILABLE` (with `reason` `OUT_OF_STOCK` or `DISCONTINUED`) or `RELOCATED` (with `relocatedLayoutCode`). The caller SHALL have access to the store. The request SHALL change only the availability fields and `availabilityUpdatedAt` of the addressed products. `AVAILABLE` SHALL remove all four availability fields. The response SHALL contain one row per item in request order with status `saved`, `failed` (with a German reason and a reason code) or `unknown`.

#### Scenario: Mark a product out of stock
- **GIVEN** product 12 exists in store S1
- **WHEN** an authorised admin sends `[{"id":12,"availability":"UNAVAILABLE","reason":"OUT_OF_STOCK"}]` for `storeCode=S1`
- **THEN** row 1 is `saved`, product 12 has `availability` `UNAVAILABLE` and its name, price and `layoutCode` are unchanged

#### Scenario: Address by product key
- **GIVEN** product 12 has `productKey` `04006381333931`
- **WHEN** an item names `"productKey":"4006381333931"` with `UNAVAILABLE`
- **THEN** product 12 is changed

#### Scenario: Return a product to normal
- **GIVEN** product 12 is `RELOCATED` to `520/2/3/1`
- **WHEN** an item sets `AVAILABLE`
- **THEN** none of the four availability fields remains on the document and shoppers see the home shelf

#### Scenario: One bad row does not stop the others
- **GIVEN** a request with three items of which the second names an unknown id
- **WHEN** it is processed
- **THEN** rows 1 and 3 are `saved` and row 2 is `failed` with reason code `PRODUCT_NOT_FOUND`

#### Scenario: Request limits
- **WHEN** a request has 0 or 501 items, or names no store
- **THEN** the response is HTTP 400 and nothing is written

#### Scenario: No access to the store
- **WHEN** a caller without access to the store sends the request
- **THEN** the response is HTTP 403 and nothing is written

### Requirement: Availability items are validated per row
Each item SHALL be rejected as a `failed` row when: it names both or neither of `id` and `productKey` (`ADDRESS_INVALID`) or an invalid key (`KEY_INVALID`, `KEY_CHECKDIGIT`, `KEY_TOO_LONG`); the product does not exist in the store (`PRODUCT_NOT_FOUND`); the status is unknown (`AVAILABILITY_INVALID`); `UNAVAILABLE` has no valid reason (`REASON_REQUIRED`) or another status carries a reason (`REASON_NOT_ALLOWED`); `RELOCATED` has no target (`TARGET_REQUIRED`) or another status carries one (`TARGET_NOT_ALLOWED`); the target is not a valid layout code of the store, checked against the active layout when one exists (`TARGET_INVALID`); the target equals the home `layoutCode` (`TARGET_SAME_AS_HOME`); or the same product is addressed twice in the request (`DUPLICATE_ROW`, all occurrences).

#### Scenario: Reason missing
- **WHEN** an item sets `UNAVAILABLE` without `reason`
- **THEN** the row is `failed` with `REASON_REQUIRED` and the product is unchanged

#### Scenario: Target is not a shelf of the active layout
- **GIVEN** the store has an active layout without shelf `999/9/9/9`
- **WHEN** an item relocates a product to `999/9/9/9`
- **THEN** the row is `failed` with `TARGET_INVALID`

#### Scenario: Target without active layout
- **GIVEN** the store has no active layout
- **WHEN** an item relocates a product to `520/2/3/1`
- **THEN** the format is checked, the row is `saved`, and the response message states that the shelf was not checked

#### Scenario: Same product twice
- **WHEN** two items address product 12 by `id` and by its `productKey`
- **THEN** both rows are `failed` with `DUPLICATE_ROW` and product 12 is unchanged

#### Scenario: Relocation to the home shelf
- **GIVEN** product 12 has `layoutCode` `310/1/1/1`
- **WHEN** an item relocates it to `310/1/1/1`
- **THEN** the row is `failed` with `TARGET_SAME_AS_HOME`

### Requirement: Availability changes are audited and tolerate transport failure
Each saved availability change SHALL write an audit entry with the previous and the new availability fields. When OpenSearch cannot be reached the response SHALL be HTTP 503, the rows SHALL be `unknown`, and a retry of the same request SHALL be safe because the operation sets state.

#### Scenario: Audit entry
- **WHEN** product 12 is marked `UNAVAILABLE`
- **THEN** an audit entry of type `PRODUCT` with action `AVAILABILITY` exists for product 12 with before and after values

#### Scenario: OpenSearch down
- **GIVEN** OpenSearch is unreachable
- **WHEN** a request is sent
- **THEN** the response is HTTP 503 and every row is `unknown`

### Requirement: Whole-document product writes keep availability
Every write that replaces a whole product document (single upsert, bulk import, import session apply and rollback, legacy product endpoints) SHALL keep the stored availability fields of that product and SHALL ignore availability fields in the request body. A product without stored availability SHALL stay without it.

#### Scenario: Spreadsheet re-import
- **GIVEN** product 12 is `UNAVAILABLE`
- **WHEN** a bulk import changes the price of product 12 and the row carries no availability
- **THEN** the price is updated and product 12 is still `UNAVAILABLE`

#### Scenario: Request body tries to set availability
- **WHEN** an upsert body for product 12 contains `"availability":"UNAVAILABLE"` and product 12 is available
- **THEN** the stored document stays available

#### Scenario: Rollback after an availability change
- **GIVEN** an applied import session changed the price of product 12 and product 12 was then marked `UNAVAILABLE`
- **WHEN** the session is rolled back
- **THEN** the price is restored, product 12 is still `UNAVAILABLE`, and the row is not skipped for having been edited

#### Scenario: Shelf change by import keeps the relocation
- **GIVEN** product 12 is `RELOCATED` to `520/2/3/1`
- **WHEN** an import moves its home `layoutCode` to `310/2/1/1`
- **THEN** the home shelf is updated and the product is still `RELOCATED` to `520/2/3/1`

### Requirement: The index mapping contains the availability fields
The product index definition and the start-up preparation SHALL define `availability`, `availabilityReason` and `relocatedLayoutCode` as `keyword` and `availabilityUpdatedAt` as `date`, and SHALL add missing fields to an existing index without a reindex. A field that exists with another type SHALL make the preparation fail with a log message naming the field.

#### Scenario: Existing index without the fields
- **GIVEN** an active product index created before this change
- **WHEN** the backend starts
- **THEN** the four fields are added and a term query on `availability` matches stored documents

#### Scenario: Type clash
- **GIVEN** `availability` exists with type `text`
- **WHEN** the backend prepares the index
- **THEN** preparation reports not ready and the log names `availability`
