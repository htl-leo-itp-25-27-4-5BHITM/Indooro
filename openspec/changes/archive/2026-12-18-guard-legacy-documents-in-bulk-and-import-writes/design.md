## Context

The guard counts documents without `storeCode` (`OpenSearchService.countLegacyProducts`) and throws a `WebApplicationException`: 409 with the migration hint, or 500 when the count fails. The single-product writes call it in the resource right after the store scope check.

## Decisions

1. **Guard in the resource, not in the services.** `AdminProductResource.bulkImport` and `CatalogImportSessionResource.apply` call it like the single upsert does. `CatalogImportService` and `ProductBulkService` stay free of the guard: they have many constructors in tests and are also used by the deprecated legacy endpoint, which may legitimately write documents without a store.
2. **Bulk: after request validation, before the idempotency lookup.** A malformed body is still 400. A refused request is not stored, so the same `Idempotency-Key` writes once the legacy documents are gone. Test: `legacyRefusalIsNotStoredAsIdempotentReplay`.
3. **Apply: before `service.apply`.** The apply answers 202 and writes in a background worker, so a check inside the worker could not return 409. A replay of an APPLIED or APPLYING session is also refused while legacy documents exist; this can only happen when legacy documents appear after an apply and is harmless (nothing is written either way).
4. **Rollback and preview stay open.** Preview and rollback of a finished apply do not create new documents next to legacy ones in a way the guard is meant to stop; blocking rollback would also trap a wrong import. Not changed here.
5. **Not covered:** the deprecated admin-only `POST /api/products/bulk` still writes without the guard (items may name their own store, and items without a store are legacy writes by design). It stays listed in KI-09.

## Risks

- A store with legacy documents cannot bulk-import or apply imports until the catalogue migration ran (`docs/pilot-readiness/operations/CATALOG_MIGRATION.md`). This is the intended behaviour and equals the single-product writes. The local stack has 0 legacy documents.
