## Context

`layout_versions` is append-only today (EP-20 audit remark, `restoreLayoutVersion` copies into a new DRAFT). `StoreLayoutAdminService.saveLayoutVersion` takes `lockStore` (pessimistic write on the store row) before it numbers and persists; `activateLayoutVersion` and `restoreLayoutVersion` do the same. `LayoutVersionRepository.nextVersionNo` is `max(version_no) + 1`. `layout_publications.layout_id` has a foreign key to `layout_versions(id)` (V25); `previous_layout_id` has none. `audit_logs.entity_id` has no foreign key. EP-47 gave the backend one registry (`RetentionPolicy.steps()`), one daily job (`DataRetentionJob.purge`, cron 03:15) with isolated steps, an in-memory run log and a read-only endpoint `GET /api/admin/retention`. Opt-in steps have value 0 = off (`audit-actors`, `disabled-access`).

## Goals / Non-Goals

**Goals:** bound the number of layout version rows per store with a configurable count; never delete what is live, what was published, or what a user just saved; do it through the EP-47 job and registry; stay safe against concurrent saves.

**Non-Goals:** a deletion endpoint or UI (EP-20 says none), purging `layout_publications`, a structured restore link, a per-store or per-role setting, deciding the real N, changing the legacy OpenSearch step.

## Decisions

### 1. What is kept

For every store, with `keep` = configured N, a row is deleted only if all hold:
1. `status <> 'ACTIVE'`.
2. It is not among the newest `keep` rows of the store by `version_no` (`row_number() over (partition by store_id order by version_no desc) > keep`).
3. No `layout_publications` row has `layout_id` = its id.

Alternatives: (a) keep by age (days) like the other steps: rejected, a store that is edited rarely would lose all history while a busy store keeps too much; the question in EP-20 is phrased as a count per store. (b) Also keep "restored" rows: a restore creates a **new** DRAFT row with the highest `version_no`, so it is protected by rule 2 already. The restore **source** cannot be recognised: EP-20 chose no column, only the note text "Wiederhergestellt aus Version n". Parsing free text is rejected as fragile; open question 3 covers a column. (c) Delete publication rows together with versions: rejected, `layout_publications` is the publish history (EP-52), and its own retention is open question 3 of that change. A consequence: every version that was ever published stays. Growth of that set is bounded by the number of publishes (small rows of one store, user-triggered), which is what the history is for.

Numbering stays safe: the row with the highest `version_no` is always kept (rule 2, `keep >= 1`), so `max(version_no) + 1` never reuses a number, and `uk_layout_version_store_no` is never hit again.

### 2. The number N (policy number)

The value of N is a policy decision of the team and has **no source** in the repository: no measurement of table size or of the number of saves per store exists. Therefore the step ships **off** (`0`), like the two opt-in steps of EP-47, and the property accepts `0` or any integer >= 1. The existing default 50 of `indooro.retention.legacy-layout-versions` is a different store (search index) and is not used as evidence. Team decision TD-21 asks for N, with input the planner can offer but not assert: the row size is the size of `layout_json`; the team can measure with the query in task 6.2 on the pilot database. Guess markers: none are written into the code; the example value 50 in the docs is labelled "example, not a recommendation".

Validation: `RetentionPolicy.validate()` requires `>= 0` (same call as the opt-in steps). Values below 0 stop the start with the property name.

### 3. Where it runs and how it is isolated

`DataRetentionJob.purge` gets one more `runStep("layout-versions", ...)` guarded by `layoutVersionsPerStore > 0`, placed after `legacy-layout-versions`. The step calls `LayoutVersionRetention.purgeAll(keep)` (no transaction of its own):
1. Native query: ids of stores with more than `keep` rows in `layout_versions` (`select store_id from layout_versions group by store_id having count(*) > :keep`).
2. For each id: `LayoutVersionPurger.purgeStore(storeId, keep)` annotated `@Transactional(Transactional.TxType.REQUIRES_NEW)`. It calls `StoreAdminService.lockStore(storeId)` (same package, package-private; the lock and its 409 on timeout are the existing ones), then one native `delete`:

```sql
delete from layout_versions
 where id in (select id from (
         select id, status,
                row_number() over (partition by store_id order by version_no desc) as rn
           from layout_versions where store_id = :storeId) ranked
        where ranked.rn > :keep and ranked.status <> 'ACTIVE')
   and id not in (select layout_id from layout_publications where store_id = :storeId)
```

3. A `WebApplicationException` (409 lock timeout) or `PersistenceException` for one store is logged, counted as skipped and does not stop the other stores. The step result is the sum of deleted rows; if at least one store was skipped the step is recorded `FAILED` (it throws `IllegalStateException` after the loop, with the number of skipped stores), so the admin endpoint shows it and the next night retries. Idempotent: a second run deletes nothing.

Alternative: one global delete statement. Rejected: no per-store lock, a save could race the delete (the foreign key from a new publication row to a just-deleted version would fail the user's request).

### 4. Registry and endpoint

`RetentionPolicy.steps()` gets `RetentionStep("layout-versions", "Layout-Versionen je Filiale", "layout_versions", RetentionKind.COUNT, layoutVersionsPerStore, P_LAYOUT_VERSIONS, layoutVersionsPerStore > 0)` after `legacy-layout-versions`. The legacy step's `target` changes from `layout_versions` to `Layout-Index (OpenSearch)`. `RetentionPolicy` is built by an all-ints constructor used by tests (`defaults()`), which gets one more argument. Step order matters in the response; the new step is the seventh, the list has nine entries.

### 5. Observable behaviour for users

A purged version is gone: a bookmarked editor URL with its `layoutId` answers `404 Layout-Version nicht gefunden.` (existing `findByStoreAndId` behaviour). Comparison and restore from a purged row are impossible. This is the intended effect and is stated in the operations text (task 6.1). Audit entries (`entity_id` = purged layout id) stay; they keep the summary and the response JSON, which includes the layout. Whether that is acceptable for personal data is part of TD-15 (EP-47), not decided here.

## Data shapes

Configuration: `indooro.retention.layout-versions-per-store` (int, default 0). Registry entry: `{id: "layout-versions", label: "Layout-Versionen je Filiale", target: "layout_versions", kind: "COUNT", value: N, property: "indooro.retention.layout-versions-per-store", enabled: N > 0}`. No database change.

## Error cases

- Property < 0: start fails, message names the property.
- Lock timeout for a store: skipped, logged, step `FAILED`, retried next night.
- Store with only protected rows: nothing deleted, no error.
- N larger than the row count: store not selected, nothing happens.

## Risks / Trade-offs

- Wrong N loses history the team wants. Mitigation: default off, validated, documented, count not days, newest N plus live plus published are always kept.
- Window function and subquery on a table with large jsonb rows: the ranking subquery selects only `id`, `status`, `version_no`-ordered columns, not `layout_json`; per store a few hundred rows at most is expected but not measured (no source). Task 6.2 gives the team a query to measure.
- Published versions are never purged (decision 1c). Accepted, listed in open questions.
- Other stores' bookkeeping: `StoreAdminService.lockStore` is package-private; the new classes live in `at.htl.admin.service`. If EP-48/EP-49 move it, the compile error shows it at once.

## Migration

None. Deployment: the property is absent, so the step is off. To switch on, set the value in the environment of the backend and restart; the first nightly run deletes at most the surplus rows of each store.

## Open questions for the team

1. TD-21: the value of N (and whether `1` should be refused). No default is decided here.
2. Should versions that were ever published be purgeable after some age (needs a decision on `layout_publications` retention, EP-52 question 3)?
3. A structured `restored_from_version_no` column (EP-20 question 4) would let the purge protect restore sources. Wanted?
4. Do the audit entries of a purged version (which carry the layout JSON in `after_json`) need the same limit? Part of TD-15.
5. May a store manager see the number of kept versions in the history panel? Not built here.
