## Context

Verified state (code at the base of this branch):

- `at.htl.model.Product`: `id` (Integer), `name`, `price` (Double), `layoutCode`, `storeId`, `storeCode`, all `@JsonProperty`; no key field. Document id `OpenSearchService.documentId(storeCode, id)` = `<storeCode>:<id>`.
- `resources/opensearch/products-index.json` has explicit properties `id` (integer), `name` (text with subfields), `price`, `layoutCode`, `storeId`, `storeCode` (keyword) and no `dynamic` setting. A new field written without a mapping would be mapped dynamically as `text` with a `keyword` subfield, so a `term` query on `productKey` would not match reliably. The mapping therefore has to be added explicitly.
- `OpenSearchService.reindexProducts()` creates the next versioned index from `ProductIndexDefinition.createIndexRequest` and copies documents; `OpenSearchStartup.prepare()` ensures indices at start-up (disabled in `%test` via `indooro.opensearch.startup-prepare.enabled`).
- `ProductBulkService.write(products, parameterStore)` stamps the store, rejects duplicate document ids within a request (400), and reports one row per product (`saved`, `failed`, `unknown`); `validateProduct` is static and requires id, name, price. `AdminProductResource.upsertProduct` calls `openSearchService.indexProduct`.
- `at.htl.admin.readiness.StoreProductSource.loadStoreProducts` reads a store's products with `search_after` on `id` (page 500, at most 20 pages).
- Recipe mappings store `product_id` (Integer) in `ingredient_product_mappings` (`IngredientProductMappingEntity`); `RecipeService` resolves them with `openSearchService.getProductsByIds`.
- EP-15 (`openspec/changes/add-catalog-import-sessions`, not merged at planning time) defines identity decision 3 (id, then exact name plus layout code), the diff classes NEW, CHANGED, UNCHANGED, MISSING, REJECTED, the shared store writer lock and `LayoutCodeChecker`. This change extends decision 3 and the row validation of decision 4 and touches no other part of EP-15.

## Goals / Non-Goals

**Goals:**
- A re-import of a file with keys never duplicates a product, never changes an existing `id`, and moves the product to the shelf named in the file.
- Keys that do not fit an integer (GTIN-13) are supported.
- Existing catalogues (no keys) keep working unchanged; keys are adopted gradually by re-imports.

**Non-Goals:**
- Replacing `id` as document id or as reference in recipe mappings and upsell data.
- Merging existing duplicates; GS1 company-prefix semantics; scanning; image and brand data.
- Deciding whether the pilot retailer delivers GTINs or internal article numbers (open question); both are supported.

## Decisions

### 1. Key format (`ProductKeys.normalize(String raw) -> Result`)

Input is trimmed and Unicode NFC normalised. Empty or null means "no key" (valid, field absent).
- Digits only, length 8, 12, 13 or 14: treated as GTIN. The GS1 check digit (mod 10, weights 3 and 1 from the right, excluding the check digit) must be correct, otherwise `KEY_CHECKDIGIT`. Canonical form: left-padded with zeros to 14 digits, so UPC-A (12), EAN-13 and GTIN-14 spellings of the same item are equal. Display form in the UI: the original digits without the padding (EAN-13 shown as 13 digits).
- Anything else: retailer article number, 1 to 40 characters matching `^[A-Za-z0-9][A-Za-z0-9._/-]{0,39}$`, canonical form upper case; longer: `KEY_TOO_LONG`; other characters: `KEY_INVALID`. Digits-only keys of other lengths (for example 6 or 9 digits) are retailer keys and keep their leading zeros (stored as string).
- Alternative rejected: store GTIN-13 and retailer keys in separate fields. Not needed for identity, doubles every code path; the canonical-form rule keeps one field.
- Alternative rejected: numeric `long` key. Loses leading zeros and cannot hold alphanumeric article numbers.

### 2. Data shape

`Product.productKey` (String, `@JsonProperty("productKey")`, null when absent, omitted in JSON when null via the existing mapper behaviour; test in task 2). OpenSearch mapping `"productKey": {"type": "keyword"}`. Canonical form is what is stored and queried. Public product reads expose the field (it is retailer-public data, no personal data).

### 3. Mapping rollout without reindex

`OpenSearchStartup.prepare()` calls a new idempotent `OpenSearchService.ensureProductKeyMapping()` for the active product index: `GET mapping`; when `productKey` is absent `PUT mapping {properties:{productKey:{type:keyword}}}` (adding a field is allowed on a live index); when present with another type the method fails the preparation with a clear log (not ready, retry) instead of writing. New indices from `products-index.json` already contain the field. Risk: documents written before the mapping update by an old replica during a rolling deploy do not carry the field; harmless because no old code writes it.

### 4. Uniqueness per store

A product key is owned by at most one product per store. OpenSearch has no unique constraint, so:
- `ProductKeyIndex.findOwners(storeCode, Collection<String> keys) -> Map<String, Integer>` queries `terms productKey` filtered by `storeCode` (size bounded by the number of keys, at most 500 per call). More than one owner for a key (damage from a race) is reported as `KEY_CONFLICT` for every row naming it and logged.
- Single upsert (`AdminProductResource.upsertProduct`): normalise; look up the owner; owner exists with a different id: 409 `KEY_CONFLICT: Schlüssel ist bereits Produkt <id> zugeordnet`. Same id: normal overwrite.
- Bulk (`ProductBulkService.write`): rows with invalid key or conflict become `failed` rows with the German reason; the others are written as before. Two rows in one request with the same key and different ids: both `failed` (`KEY_DUPLICATE_IN_FILE` wording for the request).
- Import session apply (EP-15): the diff already resolved owners; apply re-checks the owner under the store writer lock of EP-15 before each batch (the lock removes the race for session writes; ordinary writers are blocked by the same lock).
- Residual race: two ordinary single upserts at the same moment with the same new key can both pass the check. Accepted; the next import reports `KEY_CONFLICT` for both. Documented.

### 5. Identity rule (extends EP-15 decision 3)

Per incoming row, after validation of the other fields. `K` = canonical key or none, `I` = row id or none, `owner(K)` = product of the store holding K.
1. `K` invalid: REJECTED `KEY_INVALID`/`KEY_CHECKDIGIT`/`KEY_TOO_LONG`. `K` twice in the file (any rows): every occurrence REJECTED `KEY_DUPLICATE_IN_FILE`.
2. `K` present and `owner(K)` exists:
   - `I` absent or `I == owner.id`: the product is `owner`; classify NEW-never, UNCHANGED or CHANGED against the stored document (compare name NFC-trimmed, price in cents, layout code, key).
   - `I != owner.id`: REJECTED `KEY_ID_MISMATCH` (text names both ids). A row never renumbers a product.
3. `K` present and no owner:
   - `I` present and a product with id `I` exists: if it has no key, the key is attached (CHANGED, field `productKey`); if it has another key, REJECTED `KEY_ID_MISMATCH`.
   - `I` present and no such product: NEW with id `I`.
   - `I` absent: candidates are products of the store without any key and with exactly equal name (NFC, trimmed) and layout code; exactly one: adopted (CHANGED, key attached); more than one: REJECTED `ID_AMBIGUOUS` (EP-15 code); none: NEW with the next free id (EP-15 numbering).
4. `K` absent: EP-15 decision 3 unchanged. A row without key matching a keyed product by id or by name and layout code keeps that product's key (an absent key in the file does not clear it).
5. MISSING (EP-15): products whose id or key appears in any row of the file, valid or rejected, are not missing.
Moving a product to another shelf is therefore CHANGED with `changedFields` containing `layoutCode`; the product keeps its `id`, so references to it survive. The UI shows "Regal geändert".
- Alternative rejected: key as document id. Would orphan recipe mappings and every integer-id reference on first adoption.
- Alternative rejected: silent renumbering on `KEY_ID_MISMATCH`. Hides data errors in the file.

### 6. Diff and API additions

Row DTO of EP-15 gets `productKey` (nullable) and `changedFields` (list of `name`, `price`, `layoutCode`, `productKey`, computed for CHANGED rows only). Reason codes added to the EP-15 list. No new endpoint; `summary` gets `adopted` (count of products that received a key) and `moved` (count of CHANGED rows with `layoutCode`).

### 7. Admin UI

`catalogSheet.ts`: `SHEET_COLUMNS` gets `produktschluessel` with aliases `produktschluessel`, `ean`, `gtin`, `artikelnummer`, `artikel-nr`; optional column. `reviewSheet` normalises the key with a TypeScript port of `ProductKeys` (shared test vectors `admin-ui/src/productKeys.test.ts` and the Java test use the same table in `openspec`-independent fixture `backend/indooro_server/src/test/resources/product-key-vectors.json`, copied once into the UI test as a literal list). Local review shows `KEY_*` errors per row; the authoritative check stays on the server. When a file has the key column, the UI no longer assigns automatic ids to keyed rows (the server does, EP-15). `ProductsPage.tsx` gets a "Schlüssel" column.

### 8. Error cases

Invalid key shape, wrong check digit, duplicate in file, id mismatch, owner conflict, ambiguous adoption: all per row, never aborting the request, except single upsert (409/400). OpenSearch transport failure during owner lookup: the whole session create answers 503 (nothing written); in bulk the batch answers 503 as today.

## Risks / Trade-offs

- Adoption by name plus layout code can attach a key to the wrong product when two products share both. Mitigation: more than one candidate is rejected; the adoption count is shown before apply and the apply needs the EP-15 confirmation for CHANGED rows.
- Real retailer keys may collide across brands or be reused by the retailer for a different item over time. Not solvable here; `KEY_CONFLICT` and the diff make it visible.
- The residual race of two simultaneous single upserts (decision 4).
- Mapping type clash if someone created `productKey` dynamically earlier: handled by failing preparation loudly (decision 3); fix is a reindex with the current index definition.

## Migration Plan

No data migration. Deploy backend (mapping is added at start-up), then UI. Existing catalogues have no keys; the first keyed re-import adopts them. Rollback: redeploy the previous image; the extra field and mapping are ignored by old code (old `Product` deserialisation: verify in task 2 that unknown properties do not fail; Jackson `FAIL_ON_UNKNOWN_PROPERTIES` default in Quarkus is false).

## Test Strategy

- Default Linux suite (no OpenSearch): `ProductKeysTest` with the vector table (valid EAN-8/12/13/14, bad check digits, padding equality, leading zeros in retailer keys, case, length, characters); identity-rule table test against a stub catalogue reader and the in-memory session store of EP-15; `ProductBulkService` key checks; `AdminProductResourceTest` 409; `Product` JSON round trip; UI unit tests for the sheet column and the key port.
- OpenSearch service container (CI, skip locally if unreachable, fail when `CI=true`, like `StoreIsolationOpenSearchIntegrationTest`): `ProductKeyOpenSearchTest`: mapping update on an index without the field, term lookup per store, two stores with the same key do not clash, re-import of a keyed file keeps ids and moves the shelf.
- `npm run contract:check` (repository root) after the OpenAPI change.

## Definition of Done

- A file whose rows carry EAN-13 keys is imported twice: second run is 0 NEW, 0 CHANGED, all UNCHANGED; changing the shelf of one row yields one CHANGED with `layoutCode` and the same `id`.
- A catalogue without keys re-imported with keys adopts them (by id, or by unique name plus layout code) without creating products.
- A recipe mapping to a product id still resolves after the re-import that moved the product.
- Two stores can use the same key; one store cannot.
- `openspec validate add-catalog-stable-product-key --strict` green.

## Open Questions

- (Mensch: Team-Entscheid) Does the pilot retailer deliver GTIN/EAN per product, or only an internal article number? Both work; the answer decides which column the first real file uses. Real data and its provenance are not available (open tasks 3.6 and 5.2 of `prepare-pilot-store-operations`).
- (Mensch: Team-Entscheid) Must a retailer key that is digits-only with 8, 12, 13 or 14 digits but a wrong check digit be accepted as a retailer key instead of rejected? Proposed: rejected, because it is far more often a typo than an article number.
- Should the key be required for newly created products once a store has adopted keys for most of its catalogue? Not decided; optional for now.
