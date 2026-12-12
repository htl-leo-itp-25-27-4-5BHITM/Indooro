## Context

Verified state:

- `LayoutVersionEntity` (`layout_versions`): `versionNo`, `layoutName`, `layoutJson`, `status` (DRAFT, ACTIVE, ARCHIVED), `changeNote`, `createdByRole`, `createdByLabel`, `activatedAt`; `AuditableEntity` gives `id`, `createdAt`, `updatedAt`. Unique `(store_id, version_no)`, partial unique index for one ACTIVE row per store.
- `StoreLayoutAdminService.saveLayoutVersion`: effective activation when `activate == true` or (`activate == null` and no ACTIVE row); then four validators, archive of the previous ACTIVE row with `flush()`, new ACTIVE row; audit `LAYOUT`/`ACTIVATE` or `CREATE`.
- `activateLayoutVersion(storeId, layoutId)`: `requireStoreAccess`, `lockStore`, find version, four validators, archive the other ACTIVE row, set status ACTIVE and `activatedAt = now()` (also when it was already ACTIVE), audit `ACTIVATE`. The resource method has no request body.
- `MobileStoreService.getCurrentLayoutWithEtag` reads `findActiveByStoreId` only; ETag `LayoutEtag.ofActiveLayout(activeLayout.id, activeLayout.activatedAt)`.
- Errors: 409 is thrown as `WebApplicationException(message, Response.Status.CONFLICT)`; `ApiErrorResponse` has `error` text and no code field, so EP-16 puts the code in the message prefix (`LAYOUT_BASE_CONFLICT: …`). This change follows that convention.
- Editor: `EditorRoute.tsx` saves drafts with `activate: false`, publishes with `POST …/activate {}`, labels an ARCHIVED version "Version wieder aktivieren". `LayoutEditor.tsx` owns the confirm dialog (`publishPrompt`) and belongs to lane `editor`; this change does not edit it.

## Goals / Non-Goals

**Goals:** a durable, append-only answer to "who published which version, replacing which, when, why, and was it a rollback"; a precondition so a stale editor cannot silently replace a newer publish; no ETag churn from a no-op activation.

**Non-Goals:** a new status value, a separate "published" table for layout content, an approval step, role split, scheduled publish, save-time concurrency (EP-16), history of drafts (EP-20), retention.

## Decisions

### 1. Keep ACTIVE as "published"; do not add a status

Alternative: add `PUBLISHED` and keep ACTIVE as "chosen for the store". Rejected: mobile, readiness (`StoreReadinessService`), `StoreAdminService`, the partial index and the ETag all key on ACTIVE; a second status doubles every read path for no behaviour gain. Boundary stated in Why.

### 2. Separate append-only table instead of columns on `layout_versions`

`layout_publications(id, created_at, updated_at, store_id, layout_id, version_no, previous_layout_id, previous_version_no, kind, note, published_by_role, published_by_label, published_at)`; `store_id` and `layout_id` are foreign keys without cascade (as `layout_versions.store_id` in `V1__admin_platform_foundation.sql`), `previous_layout_id` is a plain nullable UUID without FK (the history must stay readable if a version were ever removed), `kind` `VARCHAR(20)` with check in (`PUBLISH`, `ROLLBACK`), `note` `TEXT` null, index on `(store_id, published_at DESC)`. Version numbers are copied so the list needs no join.

Alternatives: (a) columns `activated_by`, `activation_note` on `layout_versions`: rejected, a version is activated many times (rollback), one column pair keeps only the last; (b) derive the history from `audit_log` rows `LAYOUT/ACTIVATE`: rejected, the audit table is a free-form JSON log with no store filter or index and its `after` payload is the full layout. The audit entry is still written (decision 5).

### 3. Optional body on activate, precondition by id

`LayoutPublishRequest(@Size(max = 500) String note, UUID expectedActiveLayoutId)`, whole body optional. Algorithm in `activateLayoutVersion(storeId, layoutId, request)` (still `@Transactional`):

1. `requireStoreAccess`, `lockStore` (unchanged order). Reject a note over 500 characters with `BadRequestException` (service tests bypass bean validation).
2. Find the target (404 as today). Find the current ACTIVE row.
3. If the target is already ACTIVE: return it (`StoreLayoutResponse` as before, reachability included per EP-12 when present) and stop: no write, no audit, no row. The precondition is not evaluated, the outcome is already what the caller wants.
4. If `expectedActiveLayoutId != null` and it differs from the current ACTIVE id (including: no ACTIVE row at all), answer 409 `PUBLISH_BASE_CONFLICT: Seit dem Laden wurde Version N veröffentlicht (von X). Bitte neu laden.` (N and X from the current ACTIVE row and its latest publication row when present). Nothing written. Absent field: no check (legacy clients).
5. Validators (unchanged), archive the old ACTIVE row with `flush()`, set status ACTIVE and `activatedAt`.
6. Insert the publication row: `kind = ROLLBACK` when the target's status before the call was ARCHIVED, else `PUBLISH`; `previous_*` from the replaced ACTIVE row (null when none); actor from `auditLogService.currentActor()`; `note` trimmed or null.
7. `auditLogService.log("LAYOUT", id, "ACTIVATE", "Layout-Version veröffentlicht" or "Layout-Version zurückgerollt", null, response)`; when EP-48 (`add-admin-audit-log`) is merged, use its `AuditScope.of(store)` overload like the other call sites in this service.

`saveLayoutVersion` with an effective activation inserts the same row (`PUBLISH`, `note` = trimmed `changeNote`, previous from the archived row) in the same transaction; its body and validation are otherwise untouched.

Why a precondition on id and not on `activatedAt`: ids are stable and already what EP-16 compares. Why the no-op check comes before the precondition: a double click or a retry after a timeout must not turn into a 409.

### 4. Listing

`GET /api/stores/{storeId}/layout/publications?limit=50`: `requireStoreAccess`, `requireStore`, order `published_at DESC, id DESC`, `limit` clamped to 1..200, answer `LayoutPublicationResponse(publicationId, layoutId, versionNo, previousLayoutId, previousVersionNo, kind, note, publishedByRole, publishedByLabel, publishedAt)`. No paging token (YAGNI; open question 3).

### 5. Audit action name stays

Renaming `ACTIVATE` to `PUBLISH`/`ROLLBACK` would change the audit log for every reader and filter; the publication table now carries the distinction. Summary texts differ.

### 6. Admin UI

Only `EditorRoute.tsx` plus a pure helper `admin-ui/src/editor/publications.ts` (`publicationLabel(kind)`, `describePublication(item)`, German texts, unit tested). A single-line text input "Notiz zur Veröffentlichung (optional, höchstens 500 Zeichen)" with a visible label sits above the editor and is read when the existing `publish` closure runs; the closure posts `{ note, expectedActiveLayoutId }` where the id is `context.currentLayout.layoutId` captured at load (null for the DEFAULT layout, then omitted). After success the publication list reloads. 409 text: "Inzwischen wurde eine andere Version veröffentlicht. Bitte Seite neu laden; ungespeicherte Änderungen bleiben im Editor erhalten." The error is shown through the existing message path of `LayoutEditor` (a thrown `Error` from `onPublish`). The panel "Veröffentlichungen" (a `section` like `.version-history`, loading and retry like `versionError`) lists rows: `{date de-AT} · v{n} · Veröffentlicht|Zurückgerollt · {label} · ersetzt v{m}` and the note on a second line. The existing "Version wieder aktivieren" stays the rollback control.

## Data shapes

Request: `{ "note": "optional", "expectedActiveLayoutId": "uuid or omitted" }` or empty body. Response of activate: `StoreLayoutResponse` as today. List item as in decision 4.
Error cases: 400 note too long; 400 validators as today; 403 scope or role; 404 unknown version; 409 `PUBLISH_BASE_CONFLICT` or the existing lock-timeout text.

## Risks / Trade-offs

- A body on an endpoint that had none: JAX-RS accepts an absent body as null; the resource parameter is not `@NotNull`. Old clients and `api-tests` calls without body keep working (test task 1.5).
- The no-op rule changes observable behaviour: a client that re-activated to "touch" the ETag no longer can. Searched: no code in `admin-ui/src` or `api-tests` does this (task 0.2 re-checks).
- Two publish rows for one logical action when save-with-activate and activate are both used: they are two real activations, two rows.
- No backfill: the first row of a store is the first publish after deployment; the panel shows an empty state text for older history.
- Table growth: one small row per publish; no retention (open question 3).

## Migration

Additive table only, plain Flyway script with a header comment like `V20__store_released.sql`. Number: next free at merge time (TD-7). Rollback of the deployment: the table is ignored by older code.

## Open questions for the team

1. Should publishing be restricted to `admin` and `region-manager`, with `store-manager` limited to drafts? Today every role with store access publishes to customers. Changes the onboarding workflow (AD-11 territory), so it is not decided here and not implemented.
2. Is a required note (instead of optional) wanted for rollbacks?
3. Retention and paging of publication rows and versions: needed before a store has thousands of publishes?
