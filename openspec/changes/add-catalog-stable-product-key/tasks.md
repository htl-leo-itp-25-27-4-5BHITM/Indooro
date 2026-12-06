## 0. Preconditions

- [x] 0.1 `add-catalog-import-sessions` (EP-15) is merged: `ls backend/indooro_server/src/main/java/at/htl/admin/catalogimport` lists the session service and `grep -rn "ID_AMBIGUOUS" backend/indooro_server/src/main/java` finds the reason code. If not, stop: this change extends its identity rule.
- [x] 0.2 No other change edits `openspec/specs/shared-api/openapi.yaml` or the generated types in parallel (`lane_notes`: one contract change at a time, whatever the lane), and no layout-lane change is needed.
- [x] 0.3 Read EP-15's merged identity and diff code (`catalogimport` package) and adjust task 3.x names to the real classes. Verify `OpenSearchStartup.prepare()` and `ProductBulkService.write` signatures as described in `design.md` context.

## 1. Key normaliser (tests first)

- [x] 1.1 Create `backend/indooro_server/src/test/resources/product-key-vectors.json` (list of `{input, ok, canonical|reason}`: `4006381333931` ok to `04006381333931`; `04006381333931` same; `4006381333932` `KEY_CHECKDIGIT`; EAN-8 `96385074`; UPC-A `036000291452`; `001234` retailer key kept; `ab-12/3` to `AB-12/3`; 41 characters `KEY_TOO_LONG`; `a b` `KEY_INVALID`; blank means no key) and `backend/indooro_server/src/test/java/at/htl/service/ProductKeysTest.java` driven by it.
- [x] 1.2 Create `backend/indooro_server/src/main/java/at/htl/service/ProductKeys.java` (pure, no CDI): `normalize(String) -> Result(canonical, reasonCode, germanText)`.
- [x] 1.3 Verify: `cd backend/indooro_server && ./mvnw -q test -Dtest=ProductKeysTest`.

## 2. Model, mapping, lookup

- [x] 2.1 Test first: new `at.htl.model.ProductTest` JSON round trip with and without `productKey` (null omitted or null accepted; old JSON without the field deserialises).
- [x] 2.2 Add `productKey` to `model/Product.java`; add `"productKey": {"type": "keyword"}` to `resources/opensearch/products-index.json`; extend `ProductIndexDefinitionTest` to assert the mapping.
- [x] 2.3 Test first: `OpenSearchProductKeyMappingTest` (mock client) for `ensureProductKeyMapping`: absent, present keyword, present text.
- [x] 2.4 Implement `OpenSearchService.ensureProductKeyMapping()` and call it from `OpenSearchStartup.prepare()`; a type clash returns not ready with a log line naming the field.
- [x] 2.5 Create `service/ProductKeyIndex.java` (`findOwners(storeCode, keys)`, `terms` on `productKey` filtered by `storeCode`, at most 500 keys per call), unit test with a stubbed client.
- [x] 2.6 Verify: `./mvnw -q test -Dtest='ProductTest,ProductIndexDefinitionTest,OpenSearchProductKeyMappingTest,ProductKeyIndexTest'`.

## 3. Write paths

- [x] 3.1 Tests first in `AdminProductBulkTest` and `AdminProductResourceTest`: invalid key, wrong check digit, conflict with another product (bulk row `failed` and others `saved`; single upsert 409), same key in two stores allowed, same key twice in one request both failed, product without key unchanged.
- [x] 3.2 Implement key normalisation and the owner check in `ProductBulkService.write` and `AdminProductResource.upsertProduct` (German texts naming the owning id). The legacy `POST /api/products` and `POST /api/products/bulk` paths (`ProductResource`) reject invalid keys but skips the store conflict check (no store).
- [x] 3.3 Verify: `./mvnw -q test -Dtest='AdminProductBulkTest,AdminProductResourceTest,ProductBulkServiceTest'` (`ProductBulkServiceTest` is a new class).

## 4. Import session identity and diff

- [x] 4.1 Tests first in the EP-15 diff test class: one test per branch of `design.md` decision 5 (owner same id, owner other id, no owner with id, no owner without id adopt, ambiguous, key twice in file, absent key keeps stored key, keyed product not missing, `changedFields` for moved shelf, `summary.adopted` and `summary.moved`).
- [x] 4.2 Implement the key step in the EP-15 identity code before the id/name step; add reason codes `KEY_INVALID`, `KEY_CHECKDIGIT`, `KEY_TOO_LONG`, `KEY_ID_MISMATCH`, `KEY_DUPLICATE_IN_FILE`, `KEY_CONFLICT` with German texts; add `productKey` and `changedFields` to the row DTO and `adopted`/`moved` to the summary.
- [x] 4.3 Apply: re-check key owners under the store writer lock before each batch; extend `CatalogHash` (EP-15 task 2.1 hashes `id|name|priceCents|layoutCode`) and the per-row post-apply hash with `productKey` so base_hash, STALE detection and rollback cover the key; rollback restores the previous document including key (add a test).
- [x] 4.4 Verify: `./mvnw -q test -Dtest='CatalogImport*'`.

## 5. OpenSearch integration test (class 1 with service container)

- [x] 5.1 `ProductKeyOpenSearchTest` (skips locally if OpenSearch is unreachable, fails when `CI=true`): mapping update on an index created without the field, per-store term lookup, same key in two stores, keyed re-import keeps ids and moves the shelf, recipe mapping resolves afterwards (stub the mapping lookup by id).
- [x] 5.2 Verify: `./mvnw -q verify -Dtest=ProductKeyOpenSearchTest` (with the OpenSearch container started as the CI backend job does).

## 6. Contract

- [x] 6.1 Add `productKey: { type: [string, "null"] }` with description to `Product` in `openspec/specs/shared-api/openapi.yaml` and to the import row schemas EP-15 added; regenerate types.
- [x] 6.2 Verify: `npm run contract:check` (repository root).

## 7. Admin UI

- [x] 7.1 Tests first: `admin-ui/src/catalogSheet.test.ts` (column `produktschluessel` and aliases `ean`, `gtin`, `artikelnummer`; optional; per-row `KEY_*` errors; no automatic id for keyed rows), new `admin-ui/src/productKeys.test.ts` (same vectors as task 1.1 as a literal list).
- [x] 7.2 Create `admin-ui/src/productKeys.ts` (port of `ProductKeys`); change `catalogSheet.ts` and `ProductCsvImport.tsx`; show key, "Schlüssel übernommen" and "Regal geändert" in `CatalogImportSessionPanel.tsx`; add column "Schlüssel" in `ProductsPage.tsx`.
- [x] 7.3 Verify: `cd admin-ui && npm test && npm run typecheck && npm run lint` (scripts in `admin-ui/package.json`).

## 8. Docs

- [x] 8.1 Add a section "Produktschlüssel" to the re-import runbook written by EP-15 (key formats, adoption, what happens on `KEY_ID_MISMATCH`, how to fix a mapping clash by reindex), and the new column to `scripts/pilot-data/README.md` if it documents the CSV columns.
- [ ] 8.2 `(Mensch: Team-Entscheid)` Answer the open questions in `design.md` (retailer key type, check-digit strictness) before the first real retailer file is imported.

## 9. Final verification

- [x] 9.1 `cd backend/indooro_server && ./mvnw -q verify` and `cd admin-ui && npm test` green.
- [x] 9.2 `npx -y @fission-ai/openspec@1.3.1 validate add-catalog-stable-product-key --strict` green.
- [ ] 9.3 Update `docs/engineering/backlog.yaml` status of EP-21 and the queue row in the PR that merges this change.
