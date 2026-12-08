## Context

Facts verified in the code base:

- iOS list model (`IndooroModels/ShoppingModels.swift`): `ShoppingList` (`id: UUID`, `name`, `items`, `createdAt`, `updatedAt`, `isArchived`) and `ShoppingListItem` (`id: UUID`, `productID: Int?`, `name`, `price: Double?`, `layoutCode: String?`, `quantity` (at least 1), `note`, `sortOrder: Int?`, `status` open/done/missing/skipped, `addedAt`, `updatedAt`, recipe metadata, `addedFromUpsell`). Items are created on the device with a client UUID. Persistence is `lists.json` plus a backup; the app already has an explicit status model and `sortOrder` rewriting on reorder.
- Backend mobile API: `/api/mobile/*` and `/api/v1/mobile/*` are public (`quarkus.http.auth.permission.public-static.paths` in `application.properties`); `ApiVersionFilter` maps `/api/v1` to `/api`. Resources use `@PermitAll`, for example `MobileUpsellResource`. Errors become `ErrorLogDtos.ApiErrorResponse(status, error, method, path, timestamp[, correlationId])` through `ApiWebApplicationExceptionMapper`, which also writes `error_logs` rows (method, path, message; no body, no headers).
- Anonymous precedent: upsell events store `session_hash`, never an identity (`V11__upsell_suggestions.sql`, `UpsellEventEntity`). Retention precedent: `DataRetentionJob` (daily 03:15) with `indooro.retention.*` keys and `DataRetentionService` bulk deletes.
- Rate limiting: `MobileRateLimitFilter` limits POST paths per client key (first `X-Forwarded-For` hop) through `routeGroup(path)` and `RateLimiter.Policy`, in memory, per instance.
- Entities extend `AuditableEntity` (UUID `id` generated when null, `createdAt`, `updatedAt`). Migrations are `V1` to `V20` in `src/main/resources/db/migration`.
- `mobile-shopping-lists` states the app needs no customer identity; `project-overview` asks any server-side list change to be documented as MVP expansion.

## Goals / Non-Goals

Goals:

- Let one list be edited from several devices (own devices, or people who share the token) and converge without data loss for independent edits.
- Define identity, storage, synchronisation, conflict handling and privacy, as the existing spec demands, with the least personal data possible.
- Keep local-first: the app works without the server; the server copy is opt-in per list.
- Deterministic, testable on Linux with plain JUnit; the merge logic is a pure class.

Non-goals: accounts or login; real-time push; read-only sharing; history or undo of list edits; syncing the app's selection state (`selectedListID`, `activeTourListID`, `routeMode`), archive flag or recipe ingredient details; any iOS code.

## Decisions

### 1. Identity: capability token per list, no account

Alternatives: (a) customer accounts with Sign in with Apple or e-mail (real identity, needs account management, privacy notice, deletion process and a team decision on providers; rejected for this change); (b) device id plus pairing code (stores a device identifier, which the current specs avoid); (c) a random secret per list, shown once (chosen).

- `POST /api/mobile/shopping-lists` takes the client's list UUID and name. The server generates a 32 byte `SecureRandom` token, encodes it base64url (43 characters), stores only `SHA-256(token)` as 64 hex characters and returns the token once. Whoever holds the token can read, write, rotate and delete that list; that is how sharing works (the app shows the token as QR code or link in a later iOS change).
- All other operations require the header `X-Indooro-List-Token`. A missing header gives 401; an unknown list and a wrong token give the same 404, so the API does not reveal which list ids exist. Comparison is constant time (`MessageDigest.isEqual`). The standard `Authorization` header is not used because Quarkus OIDC would try to validate a bearer value.
- Rotation (`POST .../token`) replaces the hash and returns a new token; the old one stops working at once. This is the only revocation; there are no per-person rights.
- A lost token means a lost server copy; the local list is unaffected. This is documented behaviour, not a bug.
- Client-chosen list UUID: an existing id answers 409 (create is not an upsert), so a retry after a lost response needs a new id or a token the client already has; the response of a successful create is the only place the token appears. Item ids are unique per list (`UNIQUE (list_id, item_id)`), never globally, so a client cannot collide with or probe another list.

### 2. Data model (migration `V<next>__shopping_list_sync.sql`)

`shopping_lists`: `id UUID PK` (client UUID), `token_hash VARCHAR(64) NOT NULL`, `name VARCHAR(80) NOT NULL`, `revision BIGINT NOT NULL DEFAULT 0`, `name_revision BIGINT NOT NULL DEFAULT 0`, `tombstone_floor BIGINT NOT NULL DEFAULT 0`, `last_access_at TIMESTAMPTZ NOT NULL`, `created_at`, `updated_at`.

`shopping_list_items`: `id UUID PK` (server generated, `AuditableEntity`), `list_id UUID NOT NULL REFERENCES shopping_lists(id) ON DELETE CASCADE`, `item_id UUID NOT NULL`, `product_id INTEGER`, `name VARCHAR(180) NOT NULL`, `price NUMERIC(10,2)`, `layout_code VARCHAR(60)`, `quantity INTEGER NOT NULL CHECK (quantity BETWEEN 1 AND 999)`, `note VARCHAR(200)`, `sort_order INTEGER`, `status VARCHAR(10) NOT NULL CHECK (status IN ('open','done','missing','skipped'))`, `source_recipe_id UUID`, `source_recipe_name VARCHAR(150)`, `added_from_upsell BOOLEAN NOT NULL DEFAULT FALSE`, `deleted BOOLEAN NOT NULL DEFAULT FALSE`, `revision BIGINT NOT NULL`, `rev_quantity`, `rev_note`, `rev_sort_order`, `rev_status` (all `BIGINT NOT NULL`), `created_at`, `updated_at`, `UNIQUE (list_id, item_id)`, index `(list_id, revision)`.

Immutable after creation: `product_id`, `name`, `price`, `layout_code`, recipe fields, `added_from_upsell` (a different product is a different item). Mutable: `quantity`, `note`, `sort_order`, `status`. The server does not validate `layoutCode` or `productId` against the catalogue (the list may be made at home, before a store is chosen, and store-scoped catalogues differ); it only checks length and format limits. Shelf resolution stays on the client (`mobile-shopping-lists`, "Shopping stops resolve by layout code").

### 3. Revisions and the push algorithm

The list `revision` is a counter that the server increments once per push that changes anything. A push runs in one transaction that first locks the list row (`PESSIMISTIC_WRITE`), which fixes the order of concurrent pushes: arrival order is lock order. This is the whole concurrency story; there are no client clocks in the rule (device clocks are not trusted).

Request body of `POST /api/mobile/shopping-lists/{listId}/changes`:

```
{ "baseRevision": 12,                 // revision of the last state the client applied (0: none)
  "name": "Wochenende",               // optional; present means rename
  "upserts": [ { "id": "<uuid>", "productId": 4711, "name": "Milch", "price": 1.19, "layoutCode": "520/1",
                 "quantity": 2, "note": null, "sortOrder": 3, "status": "open",
                 "sourceRecipeId": null, "sourceRecipeName": null, "addedFromUpsell": false,
                 "changed": ["quantity", "note"] } ],     // only for existing items; ignored for new ones
  "deletes": ["<uuid>"] }
```

`MergePlanner.apply(listState, request, newRevision)` is a pure function and decides, per element:

1. New item id (no row): insert with all fields, `revision = rev_* = newRevision`.
2. Existing, not deleted: for each field named in `changed` (only `quantity`, `note`, `sortOrder`, `status`; any other name is a 400): if the pushed value equals the stored value nothing happens; otherwise, if the stored `rev_<field> > baseRevision` a conflict `FIELD_OVERRIDDEN` (item id, field, `serverValue` before, `appliedValue`) is recorded; the value is stored and `rev_<field> = newRevision`. Fields not named in `changed` are untouched, so two devices editing different fields of one item both keep their edits.
3. Existing and deleted (tombstone): the upsert is dropped and a conflict `ITEM_DELETED` is recorded. Delete wins; an item is never resurrected by an old edit. A user who wants it back adds it again with a new item id.
4. `deletes`: an existing live item becomes a tombstone (`deleted = true`, `note = NULL`, `name = ''` so no content stays; `revision = newRevision`); if any `rev_<field> > baseRevision` a conflict `EDITED_BY_OTHER_DELETED` is recorded. Deleting an unknown or already deleted id is a no-op.
5. `name`: if equal to the stored name nothing happens; otherwise, a conflict `NAME_OVERRIDDEN` when `name_revision > baseRevision`; the name is stored and `name_revision = newRevision`.
6. If no element changed anything, the list revision is not incremented and the response carries the current revision: a retried push after a lost response is idempotent.

Same-field concurrent edits: the later push wins and the earlier value is reported to the later pusher only (`serverValue`). The earlier pusher learns on its next pull. This is deliberately simple; the alternative of rejecting with 409 and forcing a manual merge makes a shopping list worse in a supermarket with weak reception.

`sortOrder`: last writer wins per item; the server never renumbers. Ties are broken by item id when displaying. A reorder on the device rewrites `sortOrder` of many items (per `mobile-shopping-lists`), so a reorder produces many `changed: ["sortOrder"]` entries in one push; two concurrent reorders interleave per item. This can look odd but loses nothing; accepted, see open question 3.

Status needs no special rule beyond the field rule. Quantity is not merged arithmetically (two devices adding "+1" give 2, not 3); accepted for the same reason.

Response of a push and of `GET`: `{ "revision": 14, "name": "...", "snapshot": false, "items": [ ...items with revision > since..., tombstones as {id, deleted: true, revision} ], "conflicts": [...] }`; item objects carry the full item fields (without the internal field revisions).

### 4. Pull

`GET /api/mobile/shopping-lists/{listId}?since=N` (default 0). `since = 0` or `since < tombstone_floor` returns a full snapshot (`snapshot: true`, live items only, no tombstones); otherwise a delta (`snapshot: false`) with every item whose `revision > since`, including tombstones. `since > revision` is 400. The response always carries `revision` and `name`. `last_access_at` is set to now when it is older than 24 hours (one cheap UPDATE a day, so a list that is only read is not purged). Clients poll when the app becomes active and after every local change; there is no push channel (non-goal).

### 5. Limits

At most 200 live items per list (a push that would exceed it is rejected as a whole with 422 `LIST_TOO_LARGE`), at most 400 rows including tombstones, at most 100 operations (`upserts` plus `deletes`) per push, list name 1 to 80 characters after trimming, item name 1 to 180, note at most 200, quantity 1 to 999, `price` 0 to 100000, `layoutCode` at most 60, recipe name at most 150. A global cap `indooro.shopping-lists.max-lists` (default 50000) answers create with 503 when reached, so anonymous creation cannot fill the database. Limits are validation annotations plus service checks; there is no body-size filter in this change.

Rate limits (POST only, existing filter mechanism, per client key, in memory, per instance): group `shopping-list-create` for `POST /api/mobile/shopping-lists` (default 10 per 3600 s), group `shopping-list-sync` for `POST /api/mobile/shopping-lists/{id}/changes` and `.../token` (default 120 per 600 s). `GET` and `DELETE` are not limited by the existing filter (it only handles POST); the token has 256 bits, so guessing is not a practical attack. Config keys `indooro.ratelimit.shopping-list-create.*` and `indooro.ratelimit.shopping-list-sync.*`.

### 6. Privacy and data inventory

Stored: list id (client UUID), name, items (as above), a token hash, timestamps, revisions. Not stored: IP address, user agent, device id, account, location, store, position. The token never appears in a path or query; request bodies are not logged. `error_logs` (existing mapper) stores method, path and message for failed requests, so the list UUID can appear there for up to the existing retention of 30 days (`indooro.error-logs.retention-days`); the token cannot. Free text (name, note) is user content and may contain personal data: the privacy notice (legal wording, team task) must say so; the server treats it as opaque text and never analyses it, uses it for upsell or search, or exports it.

Retention (new keys, `DataRetentionJob`): `indooro.retention.shopping-list-idle-days` (default 90): a list whose `updated_at` and `last_access_at` are both older is deleted with its items. `indooro.retention.shopping-list-tombstone-days` (default 30): tombstones older than that are deleted and the list's `tombstone_floor` is raised to the highest purged revision, so a client that was offline longer gets a full snapshot instead of silently missing deletions. The owner can delete a list at once (`DELETE`, 204, cascade).

Everyone who holds the token can read the content; the app must say so when it shows a token. Whether the server copy is acceptable at all is team decision `TD-13`.

### 7. Contract and error model

New tag `mobile-shopping-lists` in `openspec/specs/shared-api/openapi.yaml`; `x-indooro-access: public`, `x-indooro-consumers: [api-tests]` until the iOS client ships (then `ios`, which adds the operations to the generated mobile contract). Error bodies are the existing `ApiErrorResponse` with a German message; the statuses are the contract (400 validation, 401 token missing, 404 unknown list or wrong token, 409 list id exists, 422 `LIST_TOO_LARGE`, 429 rate limit, 503 capacity). EP-50 (`unify-api-error-model`) is merged: the answers carry `code` from `ApiErrorCode`. This change appends one code, `LIST_TOO_LARGE`, to `ApiErrorCode.java` and to the `code` enum of `ApiErrorResponse` (append-only; `scripts/contract/error-envelope.test.mjs` pins both lists, so update it too). The other statuses use existing codes: `VALIDATION_FAILED`/`BAD_REQUEST` (400), `NOT_FOUND` (404), `RATE_LIMITED` (429), `SERVICE_UNAVAILABLE` (503). Adding an enum value triggers the oasdiff fan-out described in `accept-readiness-enum-additions-in-contract-ledger`; follow its ledger rule. This change does not add a second format.

## Risks / Trade-offs

- Token in the app's QR code or link leaks sharing rights: mitigated by rotation; not by read-only rights (non-goal).
- Per-field last writer wins can drop an edit silently for the earlier writer; the `conflicts` array and the pull make it visible, the iOS change decides how loudly.
- Anonymous creation can be abused for storage: rate limit per client key (in memory, per instance, bypassable with many addresses), global list cap, per-list caps, idle purge. A real quota needs identity, which is out of scope.
- Free text may contain personal data: documented, retention limited, no analysis; legal review is a team task.
- Polling instead of push costs battery and traffic: a delta with `since` is small; push is a later idea.
- Pessimistic row lock per list serialises pushes of one list; lists are tiny and contention is low.
- The list UUID may sit in `error_logs`, which can be read by admins: it identifies no person without the token.

## Migration

Additive: two new tables, no change to existing tables or endpoints. Flyway number is the next free one at merge time (TD-7). Rollback: drop both tables; nothing else depends on them. The feature is on by default as an API but unused until a client calls it; a config switch `indooro.shopping-lists.enabled` (default `true`) lets operations answer 404 for all list routes while the team decides TD-13 in production.

## Test Strategy

Pure unit tests for `ShoppingListMergePlanner` (each rule of decision 3 with a table of cases, idempotence, permutation test: two non-conflicting pushes in either order give the same final state), `ListTokens` (length, uniqueness, hash, constant-time compare), limits. Quarkus resource tests (`@QuarkusTest`, as `MobileUpsellResourceTest`) for create, read, delta, snapshot after tombstone purge, push with conflicts, rotate, delete, 401/404 behaviour, rate limit with a tight profile like `MobileRateLimitResourceTest`, retention service tests with fixed `Instant`s, migration test through Flyway on dev services. Contract tests: `npm run contract:check`.

## Open Questions (for the team)

1. TD-13: is a server copy of customer list content acceptable in this product at all, and who writes the privacy notice? If no, the change stays unimplemented.
2. Capability token or accounts (Sign in with Apple) as identity? The design chooses the token; accounts would replace decision 1 and add recovery.
3. Per-field last writer wins for `sortOrder` (see decision 3) or one `order` value per list? The latter is simpler to reason about but loses concurrent reorder detail.
4. Idle period of 90 days and tombstone period of 30 days, list and item limits, rate numbers: provisional values, to be confirmed.
5. Should the generated mobile contract include the operations before the iOS client exists (consumer `ios`)? Proposed: no, only when the client change is planned.
