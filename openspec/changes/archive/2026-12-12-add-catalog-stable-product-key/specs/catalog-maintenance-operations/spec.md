## ADDED Requirements

### Requirement: Re-import matches products by stable key
The catalogue import SHALL match an incoming row to an existing product of the store by `productKey` first, then by product id, and only for products without any key by exact name and layout code. A matched product SHALL keep its product id; the import SHALL update name, price and layout code from the row and SHALL attach the key to a matched product that had none. A row SHALL NOT change the id of an existing product. An absent key in a row SHALL NOT clear a stored key. A product whose key or id appears in the file SHALL NOT be classified as missing.

#### Scenario: Re-import with unchanged file
- **GIVEN** a store whose products carry keys and a file with the same keys, names, prices and layout codes
- **WHEN** the import preview is computed
- **THEN** every row is UNCHANGED and no product would be created

#### Scenario: Product moved to another shelf
- **GIVEN** product 17 with key `04006381333931` at layout code `310/1/1/1`
- **WHEN** the file names the same key with layout code `310/2/1/1`
- **THEN** the row is CHANGED with `changedFields` containing `layoutCode`, apply keeps id 17, and a recipe mapping to product 17 still resolves

#### Scenario: Key adopted by an existing product
- **GIVEN** product 5 without key, name `Milch 1l`, layout code `120/1/1/1`, and no other keyless product with that name and code
- **WHEN** the file contains a row without id, key `04006381333931`, the same name and layout code
- **THEN** the row is CHANGED with `changedFields` containing `productKey`, no new product is created, and the product keeps id 5

#### Scenario: Ambiguous adoption
- **GIVEN** two keyless products with the same name and layout code
- **WHEN** a keyed row without id matches both
- **THEN** the row is REJECTED with reason `ID_AMBIGUOUS` and nothing is attached

#### Scenario: Id and key disagree
- **GIVEN** product 17 holds key K
- **WHEN** a row names id 18 and key K
- **THEN** the row is REJECTED with reason `KEY_ID_MISMATCH` and product 17 is not renumbered

#### Scenario: Same key twice in the file
- **GIVEN** a file in which two rows carry the same canonical key
- **WHEN** the preview is computed
- **THEN** both rows are REJECTED with reason `KEY_DUPLICATE_IN_FILE`

#### Scenario: Row without key keeps the stored key
- **GIVEN** product 17 holds key K and the file row matches it by id without a key column
- **WHEN** the import is applied
- **THEN** product 17 still holds key K

#### Scenario: Keyed product is not removed as missing
- **GIVEN** product 17 holds key K and the file contains K on a row that is rejected for another reason
- **WHEN** missing products are computed
- **THEN** product 17 is not listed as missing

### Requirement: Product write endpoints check the product key
`POST /api/admin/products`, `POST /api/admin/products/bulk` and the import session apply SHALL normalise `productKey`, SHALL refuse invalid keys with reason `KEY_INVALID`, `KEY_CHECKDIGIT` or `KEY_TOO_LONG`, and SHALL refuse a key already owned by another product of the same store with reason `KEY_CONFLICT`, naming the owning product id. In a bulk request other rows SHALL still be written. Products without a key SHALL be written as before.

#### Scenario: Bulk with one conflicting row
- **GIVEN** product 1 of store A holds key K
- **WHEN** a bulk request of 3 products includes product 2 with key K
- **THEN** the response has 2 `saved` rows and 1 `failed` row with a German reason that names product 1

#### Scenario: Invalid key in single upsert
- **GIVEN** an admin with access to the store
- **WHEN** they save a product with a 13-digit key with a wrong check digit
- **THEN** the response is 400 and nothing is stored

### Requirement: Product key mapping is added without reindex
At start-up the backend SHALL ensure that the active product index maps `productKey` as `keyword`, adding the mapping to an existing index when it is missing, and SHALL NOT start accepting product writes with keys when the field exists with a different type.

#### Scenario: Existing index without the field
- **GIVEN** a product index created before this change
- **WHEN** the backend starts
- **THEN** the mapping contains `productKey` as `keyword` and existing documents are unchanged

#### Scenario: Mapping clash
- **GIVEN** an index where `productKey` is mapped as `text`
- **WHEN** the backend prepares the index
- **THEN** preparation reports not ready with a message that names the field and no product is written
