## Why

Every layout save and every "restore as draft" (EP-20) adds a full `layout_json` row to `layout_versions`. Nothing ever removes one. Evidence:

- `backend/indooro_server/src/main/resources/db/migration/V1__admin_platform_foundation.sql`: `layout_versions` (jsonb, unique `(store_id, version_no)`, partial unique index `uk_store_active_layout`). No purge exists for the table.
- `StoreLayoutAdminService.saveLayoutVersion` and `restoreLayoutVersion` only `persist` new rows; `restoreLayoutVersion` always copies into a new DRAFT.
- The registry step named `legacy-layout-versions` (`RetentionPolicy.steps()`, property `indooro.retention.legacy-layout-versions`, default 50) is **not** about this table. It calls `LayoutService.pruneLegacyVersions`, which deletes search-index documents with `recordType = version` (bulk delete). Its registry `target` says `layout_versions`, which is misleading. `docs/privacy/DATA_INVENTORY.md` (row `layout_versions`) says: "Tabellenzeilen: keine (Verlauf gehört zu EP-20)".
- Open questions already recorded: question 3 of `openspec/changes/add-layout-save-concurrency-and-history/design.md` ("how many versions per store are kept, and who may delete?") and question 3 of `openspec/changes/add-layout-publish-workflow/design.md`. PR 374 "Found, not fixed": "No retention for layout_versions (restore adds rows)".
- `created_by_label` holds a user name, so the table is personal data (inventory row `layout_versions`); an unbounded history conflicts with the purpose of EP-47.

## What Changes

- New opt-in retention step `layout-versions` in the EP-47 registry and daily job: per store, delete layout versions that are not protected and lie outside the newest N by `version_no`. Property `indooro.retention.layout-versions-per-store`, **default 0 = off** (N is a policy number, see design decision 2 and team decision TD-21).
- Protected, never deleted: the ACTIVE version, the newest N versions of the store (this covers a fresh restore copy and the editable draft), and every version referenced by a row of `layout_publications` (foreign key `layout_id`; this is also the record of what was live).
- Each store is purged in its own short transaction under the existing store lock (`StoreAdminService.lockStore`), so a purge cannot overlap a save, restore or publish of the same store. A lock timeout skips the store for that night.
- Correct the registry entry of the existing step: `legacy-layout-versions` gets target "Layout-Index (OpenSearch)" so the two steps are not confused. Name and property do not change.
- Update `docs/privacy/DATA_INVENTORY.md` (row `layout_versions`) and (through MODIFIED requirements in this change) the EP-47 requirement texts that say eight steps (nine now).
- No deletion endpoint, no editor change, no new database column.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `store-layout-management`: ADDED requirement for the bounded version history.
- `data-retention` (capability of EP-47, change `add-privacy-and-retention-controls`, not yet archived): ADDED requirement for the new step and its configuration, and MODIFIED requirements "Retention policy registry" and "Admin retention endpoint" (eight steps become nine; full text copied from EP-47's delta). EP-47's own files are not edited; EP-47 must be archived before this change.

## Impact

- Backend files: `admin/service/RetentionPolicy.java`, `admin/service/DataRetentionJob.java`, new `admin/service/LayoutVersionRetention.java` (orchestration) and `admin/service/LayoutVersionPurger.java` (one store, own transaction), `src/main/resources/application.properties`. Tests: `RetentionPolicyTest`, `DataRetentionJobTest`, `RetentionResourceTest`, new `LayoutVersionPurgerPostgresTest`, new `LayoutVersionRetentionTest`.
- Docs: `docs/privacy/DATA_INVENTORY.md`; this change's own `specs/data-retention/spec.md` (count and id list).
- API and contract ledger: no change. `GET /api/admin/retention` returns steps as free strings (`id`, `kind`, `property`); `kind` `COUNT` exists. `openapi.yaml` and generated types stay untouched (one-change-at-a-time rule for `contract` is not triggered).
- Migrations: none. The purge uses existing columns only. If the team later wants a structured "restored from" column (EP-20 question 4), that migration takes the next free Flyway number at merge time; it is not part of this change.
- Dependencies by EP id: EP-20 (restore, merged), EP-52 (`layout_publications`, merged), EP-47 (registry and job, merged). No soft dependency.
- Shared files that can conflict: `RetentionPolicy.java`, `DataRetentionJob.java`, `RetentionPolicyTest.java`, `DataRetentionJobTest.java`, `RetentionResourceTest.java`, `DATA_INVENTORY.md` (other EP-47 follow-ups, for example a catalogue or analytics step). Lane `backend-platform`; it does not touch `StoreLayoutAdminService` (lane `layout`).
- Cloud class 1 (Linux, PostgreSQL service container as in CI).
- NOT in the change: a deletion endpoint or UI, retention of `layout_publications` rows (EP-52 question 3), retention of the `legacy` OpenSearch versions (EP-47), a per-store setting, deleting audit rows that mention a purged version, choosing the real value of N.
