## 1. Guard

- [x] 1.1 Call `LegacyDocumentGuard.requireNoLegacyDocuments` in `AdminProductResource.bulkImport` after request validation.
- [x] 1.2 Call it in `CatalogImportSessionResource.apply` before the service starts the worker.

## 2. Tests

- [x] 2.1 Bulk: 409 with the migration text and no write or audit entry; refusal not stored for an idempotency key; 500 when the count fails (`AdminProductBulkTest`).
- [x] 2.2 Apply: 409 and no `service.apply` call; 500 when the count fails; preview not blocked (`CatalogImportSessionResourceTest`).

## 3. Documentation

- [x] 3.1 Update the status notes of the three requirements and KI-09; regenerate `docs/agents/generated/spec-status.md`.
